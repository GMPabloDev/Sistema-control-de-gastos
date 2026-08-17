import { supabase } from '$lib/supabase/client';
import { accountTypes, currencies, type Account, type AccountInput, type AccountServiceResult } from './types';

const accountSelect = 'id, user_id, name, type, currency, opening_balance, is_archived, created_at';

export async function listAccounts(): Promise<AccountServiceResult<Account[]>> {
	const { data, error } = await supabase
		.from('accounts')
		.select(accountSelect)
		.order('is_archived', { ascending: true })
		.order('name', { ascending: true });

	if (error) {
		return { data: null, error: 'No se pudieron cargar las cuentas. Intentá nuevamente.' };
	}

	return { data: (data ?? []) as Account[], error: null };
}

export async function createAccount(input: AccountInput): Promise<AccountServiceResult<Account>> {
	const validationError = validateAccountInput(input);
	if (validationError) return { data: null, error: validationError };

	const { data: userData, error: userError } = await supabase.auth.getUser();
	if (userError || !userData.user) {
		return { data: null, error: 'No hay una sesión válida para crear la cuenta.' };
	}

	const name = input.name.trim();
	const openingBalance = normalizeOpeningBalance(input.openingBalance);
	const { data, error } = await supabase
		.from('accounts')
		.insert({
			user_id: userData.user.id,
			name,
			type: input.type,
			currency: input.currency,
			opening_balance: openingBalance
		})
		.select(accountSelect)
		.single();

	if (error) {
		return { data: null, error: 'No se pudo crear la cuenta. Intentá nuevamente.' };
	}

	return { data: data as Account, error: null };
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
