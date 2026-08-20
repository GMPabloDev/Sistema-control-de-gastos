import { supabase } from '$lib/supabase/client';
import type {
	Subscription,
	SubscriptionInput,
	SubscriptionPeriod,
	SubscriptionServiceResult,
	UpcomingSubscription
} from './types';

const subscriptionSelect =
	'id, user_id, name, account_id, category_id, category_type, payment_channel_id, amount, billing_day, first_charge_on, next_charge_on, cancelled_at, created_at';
const periodSelect =
	'id, user_id, subscription_id, period_month, due_on, status, snapshot_name, snapshot_account_id, snapshot_category_id, snapshot_category_type, snapshot_payment_channel_id, snapshot_amount, attempt_count, failure_code, last_attempted_at, generated_at, resolved_at, created_at';

export async function listSubscriptions(): Promise<SubscriptionServiceResult<Subscription[]>> {
	const { data, error } = await supabase
		.from('subscriptions')
		.select(subscriptionSelect)
		.order('cancelled_at', { ascending: true, nullsFirst: true })
		.order('next_charge_on', { ascending: true, nullsFirst: false })
		.order('name', { ascending: true });

	if (error) {
		return { data: null, error: 'No se pudieron cargar las suscripciones. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeSubscription), error: null };
}

export async function listSubscriptionPeriods(
	subscriptionId?: number
): Promise<SubscriptionServiceResult<SubscriptionPeriod[]>> {
	if (subscriptionId !== undefined && !isPositiveInteger(subscriptionId)) {
		return { data: null, error: 'Seleccioná una suscripción válida.' };
	}

	let query = supabase
		.from('subscription_periods')
		.select(periodSelect)
		.order('due_on', { ascending: false })
		.order('id', { ascending: false });

	if (subscriptionId !== undefined) query = query.eq('subscription_id', subscriptionId);

	const { data, error } = await query;
	if (error) {
		return { data: null, error: 'No se pudieron cargar los períodos de suscripción. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeSubscriptionPeriod), error: null };
}

export async function createSubscription(
	input: SubscriptionInput
): Promise<SubscriptionServiceResult<Subscription>> {
	const validationError = validateSubscriptionInput(input, true);
	if (validationError) return { data: null, error: validationError };

	const sessionError = await getSessionError('crear');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('subscriptions')
		.insert(toSubscriptionRow(input))
		.select(subscriptionSelect)
		.single();

	if (error) return { data: null, error: translateSubscriptionError(error, 'crear') };

	return { data: normalizeSubscription(data), error: null };
}

export async function updateSubscription(
	subscriptionId: number,
	input: SubscriptionInput
): Promise<SubscriptionServiceResult<Subscription>> {
	if (!isPositiveInteger(subscriptionId)) {
		return { data: null, error: 'Seleccioná una suscripción válida.' };
	}

	const validationError = validateSubscriptionInput(input, false);
	if (validationError) return { data: null, error: validationError };

	const sessionError = await getSessionError('actualizar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('subscriptions')
		.update(toSubscriptionRow(input))
		.eq('id', subscriptionId)
		.select(subscriptionSelect)
		.single();

	if (error) return { data: null, error: translateSubscriptionError(error, 'actualizar') };

	return { data: normalizeSubscription(data), error: null };
}

export async function cancelSubscription(
	subscriptionId: number
): Promise<SubscriptionServiceResult<Subscription>> {
	if (!isPositiveInteger(subscriptionId)) {
		return { data: null, error: 'Seleccioná una suscripción válida.' };
	}

	const sessionError = await getSessionError('cancelar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('subscriptions')
		.update({ cancelled_at: new Date().toISOString() })
		.eq('id', subscriptionId)
		.select(subscriptionSelect)
		.single();

	if (error) return { data: null, error: translateSubscriptionError(error, 'cancelar') };

	return { data: normalizeSubscription(data), error: null };
}

export async function deleteSubscription(
	subscriptionId: number
): Promise<SubscriptionServiceResult<null>> {
	if (!isPositiveInteger(subscriptionId)) {
		return { data: null, error: 'Seleccioná una suscripción válida.' };
	}

	const sessionError = await getSessionError('eliminar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('subscriptions')
		.delete()
		.eq('id', subscriptionId)
		.select('id')
		.single();

	if (error || !data) {
		return {
			data: null,
			error: error
				? translateSubscriptionError(error, 'eliminar')
				: 'No se pudo eliminar la suscripción. Intentá nuevamente.'
		};
	}

	return { data: null, error: null };
}

export async function getUpcomingSubscriptions(
	windowDays = 30
): Promise<SubscriptionServiceResult<UpcomingSubscription[]>> {
	if (!Number.isInteger(windowDays) || windowDays < 0 || windowDays > 366) {
		return { data: null, error: 'El período de próximos cobros no es válido.' };
	}

	const { data, error } = await supabase.rpc('get_upcoming_subscriptions', {
		window_days: windowDays
	});

	if (error) {
		return { data: null, error: 'No se pudieron cargar los próximos cobros. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeUpcomingSubscription), error: null };
}

export async function retrySubscriptionPeriod(
	periodId: number
): Promise<SubscriptionServiceResult<null>> {
	if (!isPositiveInteger(periodId)) {
		return { data: null, error: 'Seleccioná un período válido.' };
	}

	const sessionError = await getSessionError('reintentar');
	if (sessionError) return { data: null, error: sessionError };

	const { error } = await supabase.rpc('retry_subscription_period', {
		target_period_id: periodId
	});

	if (error) return { data: null, error: translateSubscriptionError(error, 'reintentar') };

	return { data: null, error: null };
}

export async function skipSubscriptionPeriod(
	periodId: number
): Promise<SubscriptionServiceResult<null>> {
	if (!isPositiveInteger(periodId)) {
		return { data: null, error: 'Seleccioná un período válido.' };
	}

	const sessionError = await getSessionError('omitir');
	if (sessionError) return { data: null, error: sessionError };

	const { error } = await supabase.rpc('skip_subscription_period', {
		target_period_id: periodId
	});

	if (error) return { data: null, error: translateSubscriptionError(error, 'omitir') };

	return { data: null, error: null };
}

type SubscriptionRow = Omit<Subscription, 'id' | 'account_id' | 'category_id' | 'payment_channel_id' | 'amount' | 'billing_day'> & {
	id: number | string;
	account_id: number | string;
	category_id: number | string;
	payment_channel_id: number | string | null;
	amount: string | number;
	billing_day: number | string;
};

type SubscriptionPeriodRow = Omit<
	SubscriptionPeriod,
	'id' | 'user_id' | 'subscription_id' | 'snapshot_account_id' | 'snapshot_category_id' | 'snapshot_payment_channel_id' | 'snapshot_amount' | 'attempt_count'
> & {
	id: number | string;
	user_id: string;
	subscription_id: number | string;
	snapshot_account_id: number | string;
	snapshot_category_id: number | string;
	snapshot_payment_channel_id: number | string | null;
	snapshot_amount: string | number;
	attempt_count: number | string;
};

type UpcomingSubscriptionRow = Omit<UpcomingSubscription, 'subscription_id' | 'period_id' | 'amount'> & {
	subscription_id: number | string;
	period_id: number | string | null;
	amount: string | number;
};

function normalizeSubscription(row: SubscriptionRow): Subscription {
	return {
		...row,
		id: Number(row.id),
		account_id: Number(row.account_id),
		category_id: Number(row.category_id),
		payment_channel_id: row.payment_channel_id === null ? null : Number(row.payment_channel_id),
		amount: String(row.amount),
		billing_day: Number(row.billing_day)
	};
}

function normalizeSubscriptionPeriod(row: SubscriptionPeriodRow): SubscriptionPeriod {
	return {
		...row,
		id: Number(row.id),
		subscription_id: Number(row.subscription_id),
		snapshot_account_id: Number(row.snapshot_account_id),
		snapshot_category_id: Number(row.snapshot_category_id),
		snapshot_payment_channel_id:
			row.snapshot_payment_channel_id === null ? null : Number(row.snapshot_payment_channel_id),
		snapshot_amount: String(row.snapshot_amount),
		attempt_count: Number(row.attempt_count)
	};
}

function normalizeUpcomingSubscription(row: UpcomingSubscriptionRow): UpcomingSubscription {
	return {
		...row,
		subscription_id: Number(row.subscription_id),
		period_id: row.period_id === null ? null : Number(row.period_id),
		amount: String(row.amount)
	};
}

function toSubscriptionRow(input: SubscriptionInput) {
	return {
		name: input.name.trim(),
		account_id: input.accountId,
		category_id: input.categoryId,
		category_type: 'expense' as const,
		payment_channel_id: input.paymentChannelId,
		amount: normalizeAmount(input.amount),
		billing_day: input.billingDay,
		first_charge_on: input.firstChargeOn
	};
}

function validateSubscriptionInput(input: SubscriptionInput, isCreate: boolean): string | null {
	const name = input.name.trim();
	if (!name) return 'Ingresá un nombre para la suscripción.';
	if (name.length > 100) return 'El nombre de la suscripción no puede superar 100 caracteres.';
	if (!isPositiveInteger(input.accountId)) return 'Seleccioná una cuenta válida.';
	if (!isPositiveInteger(input.categoryId)) return 'Seleccioná una categoría de gasto válida.';
	if (input.paymentChannelId !== null && !isPositiveInteger(input.paymentChannelId)) {
		return 'Seleccioná un canal de pago válido.';
	}
	if (!isValidAmount(input.amount)) {
		return 'El importe debe ser mayor que cero y tener hasta dos decimales.';
	}
	if (!isValidDate(input.firstChargeOn, isCreate)) {
		return 'La primera fecha de cobro debe ser válida y no puede ser pasada.';
	}
	if (!Number.isInteger(input.billingDay) || input.billingDay < 1 || input.billingDay > 31) {
		return 'Seleccioná un día de cobro válido.';
	}
	if (isCreate && input.billingDay !== Number(input.firstChargeOn.slice(8, 10))) {
		return 'El día de cobro debe coincidir con el día de la primera fecha.';
	}

	return null;
}

function isPositiveInteger(value: number): boolean {
	return Number.isInteger(value) && value > 0;
}

function isValidAmount(value: string): boolean {
	const normalized = value.trim().replace(',', '.');
	return /^\d{1,12}(\.\d{1,2})?$/.test(normalized) && !/^0+(\.0{1,2})?$/.test(normalized);
}

function normalizeAmount(value: string): string {
	const normalized = value.trim().replace(',', '.');
	const [whole, decimals = ''] = normalized.split('.');
	return `${whole}.${decimals.padEnd(2, '0')}`;
}

function isValidDate(value: string, requireNotPast: boolean): boolean {
	if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;

	const parsed = new Date(`${value}T00:00:00Z`);
	return (
		!Number.isNaN(parsed.valueOf()) &&
		parsed.toISOString().slice(0, 10) === value &&
		(!requireNotPast || value >= getTodayIso())
	);
}

function getTodayIso(): string {
	const today = new Date();
	const year = today.getFullYear();
	const month = String(today.getMonth() + 1).padStart(2, '0');
	const day = String(today.getDate()).padStart(2, '0');
	return `${year}-${month}-${day}`;
}

async function getSessionError(action: string): Promise<string | null> {
	const { data, error } = await supabase.auth.getUser();
	return error || !data.user ? `No hay una sesión válida para ${action} la suscripción.` : null;
}

function translateSubscriptionError(
	error: { code?: string; message?: string },
	action: string
): string {
	const message = error.message ?? '';

	if (message.includes('SUBSCRIPTION_NAME_INVALID')) {
		return 'Ingresá un nombre válido para la suscripción.';
	}
	if (message.includes('SUBSCRIPTION_FIRST_DATE_IN_PAST')) {
		return 'La primera fecha de cobro no puede ser pasada.';
	}
	if (message.includes('SUBSCRIPTION_BILLING_DAY_MISMATCH')) {
		return 'El día de cobro debe coincidir con la primera fecha.';
	}
	if (message.includes('SUBSCRIPTION_ACCOUNT_ARCHIVED')) {
		return 'No podés usar una cuenta archivada para la suscripción.';
	}
	if (message.includes('SUBSCRIPTION_ACCOUNT_NOT_FOUND') || message.includes('subscriptions_account_user_fkey')) {
		return 'Seleccioná una cuenta válida para la suscripción.';
	}
	if (message.includes('SUBSCRIPTION_CATEGORY_ARCHIVED')) {
		return 'No podés usar una categoría archivada para la suscripción.';
	}
	if (message.includes('SUBSCRIPTION_CATEGORY_NOT_FOUND') || message.includes('subscriptions_category_user_type_fkey')) {
		return 'Seleccioná una categoría de gasto válida para la suscripción.';
	}
	if (message.includes('SUBSCRIPTION_PAYMENT_CHANNEL_ARCHIVED')) {
		return 'No podés usar un canal de pago archivado para la suscripción.';
	}
	if (message.includes('SUBSCRIPTION_PAYMENT_CHANNEL_ACCOUNT_MISMATCH')) {
		return 'El canal de pago debe pertenecer a la cuenta seleccionada.';
	}
	if (
		message.includes('SUBSCRIPTION_PAYMENT_CHANNEL_NOT_FOUND') ||
		message.includes('subscriptions_payment_channel_user_account_fkey')
	) {
		return 'Seleccioná un canal de pago válido para la cuenta seleccionada.';
	}
	if (message.includes('SUBSCRIPTION_HAS_PERIODS')) {
		return action === 'eliminar'
			? 'No se puede eliminar una suscripción que tiene períodos registrados.'
			: 'No se puede modificar esa fecha porque la suscripción ya tiene períodos registrados.';
	}
	if (message.includes('SUBSCRIPTION_CANCELLED')) {
		return 'La suscripción ya está cancelada y no se puede modificar.';
	}
	if (message.includes('SUBSCRIPTION_PERIOD_NOT_FAILED')) {
		return 'Solo se pueden resolver períodos fallidos.';
	}
	if (message.includes('SUBSCRIPTION_PERIOD_NOT_FOUND')) {
		return 'No se encontró el período de suscripción.';
	}
	if (message.includes('ACCOUNT_BALANCE_NEGATIVE')) {
		return 'El cobro dejaría el saldo en negativo.';
	}
	if (message.includes('SUBSCRIPTION_SESSION_REQUIRED')) {
		return `No hay una sesión válida para ${action} la suscripción.`;
	}

	return `No se pudo ${action} la suscripción. Intentá nuevamente.`;
}
