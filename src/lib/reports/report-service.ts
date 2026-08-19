import { currencies, type Currency } from '$lib/accounts/types';
import { getBudgetProgress } from '$lib/budgets/budget-service';
import { supabase } from '$lib/supabase/client';
import {
	reportMetrics,
	reportSections,
	type CategoryBreakdown,
	type CategoryReportMetric,
	type FinancialReport,
	type FinancialReportRow,
	type FinancialSummary,
	type MonthlyTrendPoint,
	type ReportMetric,
	type ReportPeriod,
	type BudgetProgressServiceResult,
	type ReportServiceResult
} from './types';
import { getPreviousEquivalentPeriod, getReportPeriod, validateReportPeriod } from './report-period';

const zeroAmount = '0.00';

export async function getFinancialReport(
	period: ReportPeriod
): Promise<ReportServiceResult<FinancialReport>> {
	const [result] = await loadFinancialReports([period]);
	return result;
}

export type FinancialReportComparisonLoad = {
	currentPeriod: ReportPeriod;
	previousPeriod: ReportPeriod;
	current: ReportServiceResult<FinancialReport>;
	previous: ReportServiceResult<FinancialReport>;
	budget: BudgetProgressServiceResult;
};

export async function getFinancialReportComparison(
	period: ReportPeriod
): Promise<FinancialReportComparisonLoad> {
	const periodError = validateReportPeriod(period);
	if (periodError) {
		const result = { data: null, error: periodError };
		return {
			currentPeriod: period,
			previousPeriod: period,
			current: result,
			previous: result,
			budget: result
		};
	}

	const previousPeriod = getPreviousEquivalentPeriod(period);
	const [financialResults, budget] = await Promise.all([
		loadFinancialReports([period, previousPeriod], true),
		getBudgetProgress(period, true)
	]);
	const [current, previous] = financialResults;
	return { currentPeriod: period, previousPeriod, current, previous, budget };
}

export type DashboardReportLoad = {
	currentPeriod: ReportPeriod;
	previousPeriod: ReportPeriod;
	trendPeriod: ReportPeriod;
	current: ReportServiceResult<FinancialReport>;
	previous: ReportServiceResult<FinancialReport>;
	trend: ReportServiceResult<FinancialReport>;
	budget: BudgetProgressServiceResult;
};

export async function getDashboardReports(referenceDate = new Date()): Promise<DashboardReportLoad> {
	const currentPeriod = getReportPeriod('current-month', referenceDate);
	const previousPeriod = getPreviousEquivalentPeriod(currentPeriod);
	const trendPeriod = getReportPeriod('current-year', referenceDate);
	const [financialResults, budget] = await Promise.all([
		loadFinancialReports([currentPeriod, previousPeriod, trendPeriod]),
		getBudgetProgress(currentPeriod, false)
	]);
	const [current, previous, trend] = financialResults;

	return { currentPeriod, previousPeriod, trendPeriod, current, previous, trend, budget };
}

async function loadFinancialReports(
	periods: readonly ReportPeriod[],
	periodsAreValid = false
): Promise<ReportServiceResult<FinancialReport>[]> {
	const requestedPeriods = uniquePeriods([...periods]);
	const validationErrors = new Map<string, string | null>();
	for (const period of requestedPeriods) {
		validationErrors.set(periodKey(period), periodsAreValid ? null : validateReportPeriod(period));
	}

	const results = periods.map<ReportServiceResult<FinancialReport>>((period) => {
		const error = validationErrors.get(periodKey(period));
		return error === undefined ? { data: null, error: 'El período del reporte no es válido.' } : { data: null, error };
	});
	const validPeriods = requestedPeriods.filter((period) => validationErrors.get(periodKey(period)) === null);

	if (validPeriods.length === 0) return results;

	const sessionError = await getSessionError();
	if (sessionError) {
		for (let index = 0; index < periods.length; index += 1) {
			if (results[index].error === null) results[index] = { data: null, error: sessionError };
		}
		return results;
	}

	const loadedReports = await Promise.all(
		validPeriods.map((period) => loadFinancialReport(period))
	);

	for (let index = 0; index < periods.length; index += 1) {
		if (results[index].error !== null) continue;
		const loadedIndex = validPeriods.findIndex((period) => samePeriod(period, periods[index]));
		results[index] = loadedReports[loadedIndex];
	}

	return results;
}

async function loadFinancialReport(period: ReportPeriod): Promise<ReportServiceResult<FinancialReport>> {
	try {
		const { data, error } = await supabase.rpc('get_financial_report', {
			start_date: period.startDate,
			end_date: period.endDate
		});

		if (error) return { data: null, error: translateReportError(error) };
		if (!Array.isArray(data)) return { data: null, error: 'El reporte devolvió un formato inválido.' };

		const rows: FinancialReportRow[] = [];
		for (const row of data) {
			const normalizedRow = normalizeReportRow(row);
			if (!normalizedRow) return { data: null, error: 'El reporte devolvió datos inválidos.' };
			rows.push(normalizedRow);
		}

		return { data: buildFinancialReport(rows), error: null };
	} catch {
		return { data: null, error: 'No se pudo cargar el reporte. Inténtalo nuevamente.' };
	}
}

function uniquePeriods(periods: ReportPeriod[]): ReportPeriod[] {
	return periods.filter(
		(period, index) => periods.findIndex((candidate) => samePeriod(candidate, period)) === index
	);
}

function samePeriod(left: ReportPeriod, right: ReportPeriod): boolean {
	return left.startDate === right.startDate && left.endDate === right.endDate;
}

function periodKey(period: ReportPeriod): string {
	return `${period.startDate}:${period.endDate}`;
}

type RawReportRow = Record<string, unknown>;

function normalizeReportRow(value: unknown): FinancialReportRow | null {
	if (!isRecord(value)) return null;

	const section = value.section;
	const currency = value.currency;
	const metric = value.metric;
	const amount = value.amount;
	if (!isReportSection(section) || !isCurrency(currency) || !isReportMetric(metric)) return null;
	if (typeof amount !== 'string' || !/^-?\d+\.\d{2}$/.test(amount)) return null;

	const categoryId = normalizeNullableInteger(value.category_id);
	const categoryName = value.category_name === null ? null : value.category_name;
	const monthStart = value.month_start === null ? null : value.month_start;
	if (categoryName !== null && typeof categoryName !== 'string') return null;
	if (monthStart !== null && (typeof monthStart !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(monthStart))) {
		return null;
	}

	if (section === 'category') {
		if (metric === 'net' || categoryId === null || categoryName === null || monthStart !== null) return null;
	} else if (section === 'summary') {
		if (categoryId !== null || categoryName !== null || monthStart !== null) return null;
	} else if (categoryId !== null || categoryName !== null || monthStart === null) {
		return null;
	}

	return {
		section,
		currency,
		metric,
		category_id: categoryId,
		category_name: categoryName,
		month_start: monthStart,
		amount
	};
}

function buildFinancialReport(rows: FinancialReportRow[]): FinancialReport {
	const summaries = new Map<Currency, FinancialSummary>();
	const categories: CategoryBreakdown[] = [];
	const monthly = new Map<string, MonthlyTrendPoint>();

	for (const row of rows) {
		if (row.section === 'summary') {
			const summary = summaries.get(row.currency) ?? {
				currency: row.currency,
				income: zeroAmount,
				expense: zeroAmount,
				net: zeroAmount
			};
			summary[row.metric] = row.amount;
			summaries.set(row.currency, summary);
			continue;
		}

		if (row.section === 'category') {
			categories.push({
				currency: row.currency,
				metric: row.metric as CategoryReportMetric,
				categoryId: row.category_id!,
				categoryName: row.category_name!,
				amount: row.amount
			});
			continue;
		}

		const monthStart = row.month_start!;
		const key = `${row.currency}:${monthStart}`;
		const point = monthly.get(key) ?? {
			currency: row.currency,
			monthStart,
			income: zeroAmount,
			expense: zeroAmount,
			net: zeroAmount
		};
		point[row.metric] = row.amount;
		monthly.set(key, point);
	}

	return {
		summaries: [...summaries.values()],
		categories,
		monthly: [...monthly.values()]
	};
}

function normalizeNullableInteger(value: unknown): number | null {
	if (value === null || value === undefined) return null;
	const normalized = Number(value);
	return Number.isSafeInteger(normalized) && normalized > 0 ? normalized : null;
}

function isRecord(value: unknown): value is RawReportRow {
	return typeof value === 'object' && value !== null;
}

function isCurrency(value: unknown): value is Currency {
	return typeof value === 'string' && currencies.includes(value as Currency);
}

function isReportSection(value: unknown): value is FinancialReportRow['section'] {
	return typeof value === 'string' && reportSections.includes(value as FinancialReportRow['section']);
}

function isReportMetric(value: unknown): value is ReportMetric {
	return typeof value === 'string' && reportMetrics.includes(value as ReportMetric);
}

async function getSessionError(): Promise<string | null> {
	const { data, error } = await supabase.auth.getUser();
	return error || !data.user ? 'No hay una sesión válida para cargar el reporte.' : null;
}

function translateReportError(error: { message?: string }): string {
	const message = error.message ?? '';

	if (message.includes('FINANCIAL_REPORT_DATES_REQUIRED')) {
		return 'Ingresa un rango de fechas válido.';
	}
	if (message.includes('FINANCIAL_REPORT_RANGE_INVALID')) {
		return 'La fecha inicial no puede ser posterior a la fecha final.';
	}
	if (message.includes('FINANCIAL_REPORT_DATE_IN_FUTURE')) {
		return 'La fecha final no puede ser futura.';
	}

	return 'No se pudo cargar el reporte. Inténtalo nuevamente.';
}
