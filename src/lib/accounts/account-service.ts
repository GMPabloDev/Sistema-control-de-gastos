import { supabase } from '$lib/supabase/client';
import { accountTypes, currencies, type Account, type AccountInput, type AccountServiceResult } from './types';

const accountSelect =
	'id, user_id, name, type, currency, opening_balance, current_balance, movement_count, transfer_count, payment_channel_count, subscription_count, active_subscription_count, is_archived, created_at';
const accountWriteSelect = 'id';

export async function listAccounts(): Promise<AccountServiceResult<Account[]>> {
	const { data, error } = await supabase
		.from('account_balances')
		.select(accountSelect)
		.order('is_archived', { ascending: true })
		.order('name', { ascending: true });

	if (error) {
		return { data: null, error: 'No se pudieron cargar las cuentas. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeAccount), error: null };
}

export async function createAccount(input: AccountInput): Promise<AccountServiceResult<Account>> {
	const validationError = validateAccountInput(input);
	if (validationError) return { data: null, error: validationError };

	const { data: userData, error: userError } = await supabase.auth.getUser();
	if (userError || !userData.user) {
		return { data: null, error: 'No hay una sesión válida para crear la cuenta.' };
	}

	const { data, error } = await supabase
		.from('accounts')
		.insert({
			user_id: userData.user.id,
			name: input.name.trim(),
			type: input.type,
			currency: input.currency,
			opening_balance: normalizeOpeningBalance(input.openingBalance)
		})
		.select(accountWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translateAccountMutationError(error, 'crear') };
	}

	return getAccountById(data.id, 'crear');
}

export async function updateAccount(
	accountId: number,
	input: AccountInput
): Promise<AccountServiceResult<Account>> {
	const validationError = validateAccountInput(input);
	if (validationError) return { data: null, error: validationError };

	const { data, error } = await supabase
		.from('accounts')
		.update({
			name: input.name.trim(),
			type: input.type,
			currency: input.currency,
			opening_balance: normalizeOpeningBalance(input.openingBalance)
		})
		.eq('id', accountId)
		.select(accountWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translateAccountMutationError(error, 'actualizar') };
	}

	return getAccountById(data.id, 'actualizar');
}

export async function setAccountArchived(
	accountId: number,
	isArchived: boolean
): Promise<AccountServiceResult<Account>> {
	const { data, error } = await supabase
		.from('accounts')
		.update({ is_archived: isArchived })
		.eq('id', accountId)
		.select(accountWriteSelect)
		.single();

	if (error) {
		const action = isArchived ? 'archivar' : 'reactivar';
		return { data: null, error: translateAccountMutationError(error, action) };
	}

	return getAccountById(data.id, isArchived ? 'archivar' : 'reactivar');
}

export async function deleteAccount(accountId: number): Promise<AccountServiceResult<null>> {
	const { data, error } = await supabase
		.from('accounts')
		.delete()
		.eq('id', accountId)
		.select('id')
		.single();

	if (error || !data) {
		if (isAccountWithPaymentChannelsError(error)) {
			return { data: null, error: 'No se puede eliminar una cuenta que tiene canales de pago vinculados.' };
		}
		if (isAccountWithMovementsError(error)) {
			return { data: null, error: 'No se puede eliminar una cuenta que tiene historial financiero.' };
		}

		return { data: null, error: 'No se pudo eliminar la cuenta. Intentá nuevamente.' };
	}

	return { data: null, error: null };
}

type AccountRow = Omit<
	Account,
	'opening_balance' | 'current_balance' | 'movement_count' | 'transfer_count' | 'payment_channel_count' | 'subscription_count' | 'active_subscription_count'
> & {
	opening_balance: string | number;
	current_balance: string | number;
	movement_count: number | string;
	transfer_count: number | string;
	payment_channel_count: number | string;
	subscription_count: number | string;
	active_subscription_count: number | string;
};

function normalizeAccount(row: AccountRow): Account {
	return {
		...row,
		opening_balance: String(row.opening_balance),
		current_balance: String(row.current_balance),
		movement_count: Number(row.movement_count),
		transfer_count: Number(row.transfer_count),
		payment_channel_count: Number(row.payment_channel_count),
		subscription_count: Number(row.subscription_count),
		active_subscription_count: Number(row.active_subscription_count)
	};
}

async function getAccountById(
	accountId: number,
	action: string
): Promise<AccountServiceResult<Account>> {
	const { data, error } = await supabase
		.from('account_balances')
		.select(accountSelect)
		.eq('id', accountId)
		.single();

	if (error || !data) {
		return { data: null, error: `No se pudo ${action} la cuenta. Intentá nuevamente.` };
	}

	return { data: normalizeAccount(data), error: null };
}

function isDuplicateAccountError(error: { code?: string; message?: string } | null) {
	return error?.code === '23505' && error.message?.includes('accounts_user_name_currency_unique_idx');
}

function isAccountWithMovementsError(error: { code?: string; message?: string } | null) {
	return (
		error?.message?.includes('ACCOUNT_HAS_MOVEMENTS') ||
		error?.message?.includes('ACCOUNT_HAS_FINANCIAL_HISTORY') ||
		error?.message?.includes('movements_account_user_fkey')
	);
}

function isAccountWithActiveSubscriptionsError(error: { code?: string; message?: string } | null) {
	return error?.message?.includes('ACCOUNT_HAS_ACTIVE_SUBSCRIPTIONS');
}

function isAccountWithPaymentChannelsError(error: { code?: string; message?: string } | null) {
	return error?.message?.includes('ACCOUNT_HAS_PAYMENT_CHANNELS');
}

function translateAccountMutationError(
	error: { code?: string; message?: string },
	action: string
): string {
	if (isDuplicateAccountError(error)) {
		return action === 'actualizar'
			? 'Ya existe otra cuenta con ese nombre y moneda.'
			: 'Ya existe una cuenta con ese nombre y moneda.';
	}

	if (isAccountWithPaymentChannelsError(error)) {
		return action === 'eliminar'
			? 'No se puede eliminar una cuenta que tiene canales de pago vinculados.'
			: 'No se puede cambiar una cuenta a efectivo mientras tiene canales de pago vinculados.';
	}

	if (isAccountWithActiveSubscriptionsError(error)) {
		return 'No se puede archivar una cuenta que tiene suscripciones activas.';
	}

	if (isAccountWithMovementsError(error)) {
		return action === 'eliminar'
			? 'No se puede eliminar una cuenta que tiene historial financiero.'
			: 'No se puede cambiar la moneda ni el saldo inicial de una cuenta con historial financiero.';
	}

	return `No se pudo ${action} la cuenta. Intentá nuevamente.`;
}

function validateAccountInput(input: AccountInput): string | null {
	if (!input.name.trim()) return 'Ingresá un nombre para la cuenta.';
	if (!accountTypes.includes(input.type)) return 'Seleccioná un tipo de cuenta válido.';
	if (!currencies.includes(input.currency)) return 'Seleccioná una moneda válida.';
	if (!isValidOpeningBalance(input.openingBalance)) {
		return 'El saldo inicial debe ser un número no negativo con hasta dos decimales.';
	}

	return null;
}

function isValidOpeningBalance(value: string): boolean {
	return /^\d{1,12}([.,]\d{1,2})?$/.test(value.trim());
}

function normalizeOpeningBalance(value: string): string {
	const normalized = value.trim().replace(',', '.');
	return normalized.includes('.') ? normalized : `${normalized}.00`;
}
