import { supabase } from '$lib/supabase/client';
import { movementTypes, type Movement, type MovementInput, type MovementServiceResult } from './types';

const movementSelect =
	'id, user_id, account_id, type, category_id, payment_channel_id, subscription_period_id, amount, occurred_on, description, created_at';

export async function listMovements(): Promise<MovementServiceResult<Movement[]>> {
	const { data, error } = await supabase
		.from('movements')
		.select(movementSelect)
		.order('occurred_on', { ascending: false })
		.order('id', { ascending: false });

	if (error) {
		return { data: null, error: 'No se pudieron cargar los movimientos. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeMovement), error: null };
}

export async function createMovement(
	input: MovementInput
): Promise<MovementServiceResult<Movement>> {
	const normalizedInput = normalizeMovementInput(input);
	if ('error' in normalizedInput) return { data: null, error: normalizedInput.error };

	const { data: userData, error: userError } = await supabase.auth.getUser();
	if (userError || !userData.user) {
		return { data: null, error: 'No hay una sesión válida para crear el movimiento.' };
	}

	const { data, error } = await supabase
		.from('movements')
		.insert({
			user_id: userData.user.id,
			account_id: normalizedInput.account_id,
			type: normalizedInput.type,
			category_id: normalizedInput.category_id,
			payment_channel_id: normalizedInput.payment_channel_id,
			amount: normalizedInput.amount,
			occurred_on: normalizedInput.occurred_on,
			description: normalizedInput.description
		})
		.select(movementSelect)
		.single();

	if (error) {
		return { data: null, error: translateMovementError(error, 'crear') };
	}

	return { data: normalizeMovement(data), error: null };
}

export async function updateMovement(
	movementId: number,
	input: MovementInput
): Promise<MovementServiceResult<Movement>> {
	const normalizedInput = normalizeMovementInput(input);
	if ('error' in normalizedInput) return { data: null, error: normalizedInput.error };

	const sessionError = await getSessionError('actualizar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('movements')
		.update({
			account_id: normalizedInput.account_id,
			type: normalizedInput.type,
			category_id: normalizedInput.category_id,
			payment_channel_id: normalizedInput.payment_channel_id,
			amount: normalizedInput.amount,
			occurred_on: normalizedInput.occurred_on,
			description: normalizedInput.description
		})
		.eq('id', movementId)
		.select(movementSelect)
		.single();

	if (error) {
		return { data: null, error: translateMovementError(error, 'actualizar') };
	}

	return { data: normalizeMovement(data), error: null };
}

export async function deleteMovement(movementId: number): Promise<MovementServiceResult<null>> {
	const sessionError = await getSessionError('eliminar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('movements')
		.delete()
		.eq('id', movementId)
		.select('id')
		.single();

	if (error || !data) {
		return {
			data: null,
			error: error ? translateMovementError(error, 'eliminar') : 'No se pudo eliminar el movimiento. Intentá nuevamente.'
		};
	}

	return { data: null, error: null };
}

type MovementRow = Omit<
	Movement,
	'id' | 'account_id' | 'category_id' | 'payment_channel_id' | 'subscription_period_id' | 'amount'
> & {
	id: number | string;
	account_id: number | string;
	category_id: number | string;
	payment_channel_id: number | string | null;
	subscription_period_id: number | string | null;
	amount: string | number;
};

type NormalizedMovementInput = {
	account_id: number;
	type: MovementInput['type'];
	category_id: number;
	payment_channel_id: number | null;
	amount: string;
	occurred_on: string;
	description: string | null;
};

function normalizeMovement(row: MovementRow): Movement {
	return {
		...row,
		id: Number(row.id),
		account_id: Number(row.account_id),
		category_id: Number(row.category_id),
		payment_channel_id: row.payment_channel_id === null ? null : Number(row.payment_channel_id),
		subscription_period_id:
			row.subscription_period_id === null ? null : Number(row.subscription_period_id),
		amount: String(row.amount)
	};
}

function normalizeMovementInput(
	input: MovementInput
): NormalizedMovementInput | { error: string } {
	if (!Number.isInteger(input.accountId) || input.accountId <= 0) {
		return { error: 'Seleccioná una cuenta válida.' };
	}

	if (!movementTypes.includes(input.type)) {
		return { error: 'Seleccioná un tipo de movimiento válido.' };
	}

	if (!Number.isInteger(input.categoryId) || input.categoryId <= 0) {
		return { error: 'Seleccioná una categoría válida.' };
	}

	if (input.paymentChannelId !== null && (!Number.isInteger(input.paymentChannelId) || input.paymentChannelId <= 0)) {
		return { error: 'Seleccioná un canal de pago válido.' };
	}

	if (!isValidAmount(input.amount)) {
		return { error: 'El importe debe ser mayor que cero y tener hasta dos decimales.' };
	}

	if (!isValidOccurredOn(input.occurredOn)) {
		return { error: 'La fecha debe ser válida y no puede ser futura.' };
	}

	const description = input.description.trim();

	return {
		account_id: input.accountId,
		type: input.type,
		category_id: input.categoryId,
		payment_channel_id: input.paymentChannelId,
		amount: normalizeAmount(input.amount),
		occurred_on: input.occurredOn,
		description: description || null
	};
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

function isValidOccurredOn(value: string): boolean {
	if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;

	const parsed = new Date(`${value}T00:00:00Z`);
	return !Number.isNaN(parsed.valueOf()) && parsed.toISOString().slice(0, 10) === value && value <= getTodayIso();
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
	return error || !data.user ? `No hay una sesión válida para ${action} el movimiento.` : null;
}

function translateMovementError(error: { code?: string; message?: string }, action: string): string {
	const message = error.message ?? '';

	if (message.includes('MOVEMENT_DATE_IN_FUTURE')) {
		return 'La fecha no puede ser futura.';
	}
	if (message.includes('MOVEMENT_ACCOUNT_ARCHIVED')) {
		return 'No podés usar una cuenta archivada.';
	}
	if (message.includes('ACCOUNT_BALANCE_NEGATIVE')) {
		return 'El movimiento dejaría el saldo en negativo.';
	}
	if (message.includes('MOVEMENT_ACCOUNT_NOT_FOUND') || message.includes('movements_account_user_fkey')) {
		return 'Seleccioná una cuenta válida.';
	}
	if (message.includes('MOVEMENT_CATEGORY_ARCHIVED')) {
		return 'No podés usar una categoría archivada para este movimiento.';
	}
	if (message.includes('MOVEMENT_CATEGORY_NOT_FOUND') || message.includes('movements_category_user_type_fkey')) {
		return 'Seleccioná una categoría válida para el tipo de movimiento.';
	}
	if (message.includes('MOVEMENT_PAYMENT_CHANNEL_ARCHIVED')) {
		return 'No podés usar un canal de pago archivado para este movimiento.';
	}
	if (message.includes('MOVEMENT_PAYMENT_CHANNEL_NOT_FOUND') || message.includes('movements_payment_channel_user_account_fkey')) {
		return 'Seleccioná un canal de pago válido para la cuenta seleccionada.';
	}

	return `No se pudo ${action} el movimiento. Intentá nuevamente.`;
}
