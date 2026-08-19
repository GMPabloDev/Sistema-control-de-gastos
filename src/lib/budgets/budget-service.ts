import { currencies, type Currency } from '$lib/accounts/types';
import { supabase } from '$lib/supabase/client';
import { buildBudgetProgressList } from './budget-progress';
import type {
	BudgetPeriod,
	BudgetProgress,
	BudgetProgressRow,
	BudgetServiceResult,
	CategoryBudget,
	CategoryBudgetInput
} from './types';

const budgetSelect =
	'id, user_id, category_id, category_type, currency, month_start, amount, created_at';
const decimalAmountPattern = /^\d{1,12}([.,]\d{1,2})?$/;
const isoDatePattern = /^\d{4}-\d{2}-\d{2}$/;

export async function listBudgets(monthStart: string): Promise<BudgetServiceResult<CategoryBudget[]>> {
	const monthError = validateMonthStart(monthStart);
	if (monthError) return { data: null, error: monthError };

	const sessionError = await getSessionError('cargar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('category_budgets')
		.select(budgetSelect)
		.eq('month_start', monthStart)
		.order('currency', { ascending: true })
		.order('category_id', { ascending: true });

	if (error) return { data: null, error: 'No se pudieron cargar los presupuestos. Intentá nuevamente.' };

	return { data: (data ?? []).map(normalizeBudget), error: null };
}

export async function createBudget(
	input: CategoryBudgetInput
): Promise<BudgetServiceResult<CategoryBudget>> {
	const normalizedInput = normalizeBudgetInput(input);
	if ('error' in normalizedInput) return { data: null, error: normalizedInput.error };

	const sessionError = await getSessionError('crear');
	if (sessionError) return { data: null, error: sessionError };

	const { data: userData } = await supabase.auth.getUser();
	const { data, error } = await supabase
		.from('category_budgets')
		.insert({
			user_id: userData.user!.id,
			category_id: normalizedInput.category_id,
			category_type: 'expense',
			currency: normalizedInput.currency,
			month_start: normalizedInput.month_start,
			amount: normalizedInput.amount
		})
		.select(budgetSelect)
		.single();

	if (error) return { data: null, error: translateBudgetMutationError(error, 'crear') };

	return { data: normalizeBudget(data), error: null };
}

export async function updateBudget(
	budgetId: number,
	input: CategoryBudgetInput
): Promise<BudgetServiceResult<CategoryBudget>> {
	if (!Number.isInteger(budgetId) || budgetId <= 0) {
		return { data: null, error: 'Seleccioná un presupuesto válido.' };
	}

	const normalizedInput = normalizeBudgetInput(input);
	if ('error' in normalizedInput) return { data: null, error: normalizedInput.error };

	const sessionError = await getSessionError('actualizar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('category_budgets')
		.update({
			category_id: normalizedInput.category_id,
			category_type: 'expense',
			currency: normalizedInput.currency,
			month_start: normalizedInput.month_start,
			amount: normalizedInput.amount
		})
		.eq('id', budgetId)
		.select(budgetSelect)
		.single();

	if (error) return { data: null, error: translateBudgetMutationError(error, 'actualizar') };

	return { data: normalizeBudget(data), error: null };
}

export async function deleteBudget(budgetId: number): Promise<BudgetServiceResult<null>> {
	if (!Number.isInteger(budgetId) || budgetId <= 0) {
		return { data: null, error: 'Seleccioná un presupuesto válido.' };
	}

	const sessionError = await getSessionError('eliminar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('category_budgets')
		.delete()
		.eq('id', budgetId)
		.select('id')
		.single();

	if (error || !data) {
		return {
			data: null,
			error: error
				? translateBudgetMutationError(error, 'eliminar')
				: 'No se pudo eliminar el presupuesto. Intentá nuevamente.'
		};
	}

	return { data: null, error: null };
}

export async function getBudgetProgress(
	period: BudgetPeriod,
	proratePartialMonths: boolean
): Promise<BudgetServiceResult<BudgetProgress[]>> {
	const periodError = validateBudgetPeriod(period);
	if (periodError) return { data: null, error: periodError };

	const sessionError = await getSessionError('cargar');
	if (sessionError) return { data: null, error: sessionError };

	try {
		const { data, error } = await supabase.rpc('get_budget_progress', {
			start_date: period.startDate,
			end_date: period.endDate,
			prorate_partial_months: proratePartialMonths
		});

		if (error) return { data: null, error: translateBudgetProgressError(error) };
		if (!Array.isArray(data)) {
			return { data: null, error: 'El progreso presupuestario devolvió un formato inválido.' };
		}

		const rows: BudgetProgressRow[] = [];
		for (const row of data) {
			const normalizedRow = normalizeBudgetProgressRow(row);
			if (!normalizedRow) {
				return { data: null, error: 'El progreso presupuestario devolvió datos inválidos.' };
			}
			rows.push(normalizedRow);
		}

		return { data: buildBudgetProgressList(rows), error: null };
	} catch {
		return { data: null, error: 'No se pudo cargar el progreso presupuestario. Intentá nuevamente.' };
	}
}

type BudgetRow = Omit<CategoryBudget, 'id' | 'category_id' | 'amount'> & {
	id: number | string;
	category_id: number | string;
	amount: string | number;
};

function normalizeBudget(row: BudgetRow): CategoryBudget {
	return {
		...row,
		id: Number(row.id),
		category_id: Number(row.category_id),
		amount: normalizeStoredAmount(row.amount)
	};
}

function normalizeStoredAmount(value: string | number): string {
	const normalized = String(value).replace(',', '.');
	const [whole, decimals = ''] = normalized.split('.');
	return `${whole}.${decimals.padEnd(2, '0').slice(0, 2)}`;
}

function normalizeBudgetInput(
	input: CategoryBudgetInput
): { category_id: number; currency: Currency; month_start: string; amount: string } | { error: string } {
	if (!Number.isInteger(input.categoryId) || input.categoryId <= 0) {
		return { error: 'Seleccioná una categoría válida.' };
	}

	if (!currencies.includes(input.currency)) {
		return { error: 'Seleccioná una moneda válida.' };
	}

	const monthError = validateMonthStart(input.monthStart);
	if (monthError) return { error: monthError };

	if (input.monthStart < getCurrentMonthStart()) {
		return { error: 'Solo podés modificar presupuestos del mes actual o de meses futuros.' };
	}

	if (!isValidAmount(input.amount)) {
		return { error: 'El presupuesto debe ser mayor que cero y tener hasta dos decimales.' };
	}

	return {
		category_id: input.categoryId,
		currency: input.currency,
		month_start: input.monthStart,
		amount: normalizeAmount(input.amount)
	};
}

function validateMonthStart(value: string): string | null {
	if (!isValidIsoDate(value) || !value.endsWith('-01')) {
		return 'El mes del presupuesto no es válido.';
	}

	return null;
}

function validateBudgetPeriod(period: BudgetPeriod): string | null {
	if (!isValidIsoDate(period.startDate) || !isValidIsoDate(period.endDate)) {
		return 'Ingresá un rango de fechas válido para el presupuesto.';
	}

	if (period.startDate > period.endDate) {
		return 'La fecha inicial no puede ser posterior a la fecha final.';
	}

	return null;
}

function isValidIsoDate(value: string): boolean {
	if (!isoDatePattern.test(value)) return false;

	const parsed = new Date(`${value}T00:00:00Z`);
	return !Number.isNaN(parsed.valueOf()) && parsed.toISOString().slice(0, 10) === value;
}

function isValidAmount(value: string): boolean {
	const normalized = value.trim().replace(',', '.');
	return decimalAmountPattern.test(normalized) && !/^0+(\.0{1,2})?$/.test(normalized);
}

function normalizeAmount(value: string): string {
	const normalized = value.trim().replace(',', '.');
	const [whole, decimals = ''] = normalized.split('.');
	return `${whole}.${decimals.padEnd(2, '0')}`;
}

function getCurrentMonthStart(): string {
	const today = new Date();
	return `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-01`;
}

async function getSessionError(action: string): Promise<string | null> {
	const { data, error } = await supabase.auth.getUser();
	return error || !data.user ? `No hay una sesión válida para ${action} el presupuesto.` : null;
}

function translateBudgetMutationError(
	error: { code?: string; message?: string },
	action: string
): string {
	const message = error.message ?? '';

	if (error.code === '23505' && message.includes('category_budgets_user_category_currency_month_key')) {
		return 'Ya existe un presupuesto para esa categoría, moneda y mes.';
	}
	if (message.includes('CATEGORY_BUDGET_MONTH_CLOSED')) {
		return 'No se puede modificar un presupuesto de un mes anterior.';
	}
	if (message.includes('CATEGORY_BUDGET_CATEGORY_ARCHIVED')) {
		return 'No se puede modificar un presupuesto de una categoría archivada.';
	}
	if (
		message.includes('CATEGORY_BUDGET_CATEGORY_NOT_FOUND') ||
		message.includes('category_budgets_category_user_type_fkey')
	) {
		return 'Seleccioná una categoría de gasto válida.';
	}

	return `No se pudo ${action} el presupuesto. Intentá nuevamente.`;
}

function translateBudgetProgressError(error: { message?: string }): string {
	const message = error.message ?? '';

	if (message.includes('CATEGORY_BUDGET_PROGRESS_DATES_REQUIRED')) {
		return 'Ingresá un rango de fechas válido para el presupuesto.';
	}
	if (message.includes('CATEGORY_BUDGET_PROGRESS_RANGE_INVALID')) {
		return 'La fecha inicial no puede ser posterior a la fecha final.';
	}

	return 'No se pudo cargar el progreso presupuestario. Intentá nuevamente.';
}

type RawBudgetProgressRow = Record<string, unknown>;

function normalizeBudgetProgressRow(value: unknown): BudgetProgressRow | null {
	if (!isRecord(value)) return null;

	const categoryId = normalizePositiveInteger(value.category_id);
	const budgetedMonths = normalizePositiveInteger(value.budgeted_months);
	const periodMonths = normalizePositiveInteger(value.period_months);
	if (
		categoryId === null ||
		budgetedMonths === null ||
		periodMonths === null ||
		typeof value.category_name !== 'string' ||
		!isCurrency(value.currency) ||
		typeof value.budget_amount !== 'string' ||
		!/^\d+\.\d{2}$/.test(value.budget_amount) ||
		typeof value.spent_amount !== 'string' ||
		!/^\d+\.\d{2}$/.test(value.spent_amount) ||
		typeof value.coverage_complete !== 'boolean'
	) {
		return null;
	}

	return {
		category_id: categoryId,
		category_name: value.category_name,
		currency: value.currency,
		budget_amount: value.budget_amount,
		spent_amount: value.spent_amount,
		budgeted_months: budgetedMonths,
		period_months: periodMonths,
		coverage_complete: value.coverage_complete
	};
}

function normalizePositiveInteger(value: unknown): number | null {
	const normalized = Number(value);
	return Number.isSafeInteger(normalized) && normalized > 0 ? normalized : null;
}

function isRecord(value: unknown): value is RawBudgetProgressRow {
	return typeof value === 'object' && value !== null;
}

function isCurrency(value: unknown): value is Currency {
	return typeof value === 'string' && currencies.includes(value as Currency);
}
