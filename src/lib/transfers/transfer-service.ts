import { supabase } from '$lib/supabase/client';
import type { Transfer, TransferInput, TransferServiceResult } from './types';

const transferSelect =
	'id, user_id, source_account_id, destination_account_id, amount, occurred_on, description, created_at';

export async function listTransfers(): Promise<TransferServiceResult<Transfer[]>> {
	const { data, error } = await supabase
		.from('transfers')
		.select(transferSelect)
		.order('occurred_on', { ascending: false })
		.order('id', { ascending: false });

	if (error) {
		return { data: null, error: 'No se pudieron cargar las transferencias. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeTransfer), error: null };
}

export async function createTransfer(
	input: TransferInput
): Promise<TransferServiceResult<Transfer>> {
	const normalizedInput = normalizeTransferInput(input);
	if ('error' in normalizedInput) return { data: null, error: normalizedInput.error };

	const { data: userData, error: userError } = await supabase.auth.getUser();
	if (userError || !userData.user) {
		return { data: null, error: 'No hay una sesión válida para crear la transferencia.' };
	}

	const { data, error } = await supabase
		.from('transfers')
		.insert({
			user_id: userData.user.id,
			source_account_id: normalizedInput.source_account_id,
			destination_account_id: normalizedInput.destination_account_id,
			amount: normalizedInput.amount,
			occurred_on: normalizedInput.occurred_on,
			description: normalizedInput.description
		})
		.select(transferSelect)
		.single();

	if (error) {
		return { data: null, error: translateTransferError(error, 'crear') };
	}

	return { data: normalizeTransfer(data), error: null };
}

export async function updateTransfer(
	transferId: number,
	input: TransferInput
): Promise<TransferServiceResult<Transfer>> {
	const normalizedInput = normalizeTransferInput(input);
	if ('error' in normalizedInput) return { data: null, error: normalizedInput.error };

	const sessionError = await getSessionError('actualizar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('transfers')
		.update({
			source_account_id: normalizedInput.source_account_id,
			destination_account_id: normalizedInput.destination_account_id,
			amount: normalizedInput.amount,
			occurred_on: normalizedInput.occurred_on,
			description: normalizedInput.description
		})
		.eq('id', transferId)
		.select(transferSelect)
		.single();

	if (error) {
		return { data: null, error: translateTransferError(error, 'actualizar') };
	}

	return { data: normalizeTransfer(data), error: null };
}

export async function deleteTransfer(transferId: number): Promise<TransferServiceResult<null>> {
	const sessionError = await getSessionError('eliminar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('transfers')
		.delete()
		.eq('id', transferId)
		.select('id')
		.single();

	if (error || !data) {
		return {
			data: null,
			error: error
				? translateTransferError(error, 'eliminar')
				: 'No se pudo eliminar la transferencia. Intentá nuevamente.'
		};
	}

	return { data: null, error: null };
}

type TransferRow = Omit<Transfer, 'id' | 'source_account_id' | 'destination_account_id' | 'amount'> & {
	id: number | string;
	source_account_id: number | string;
	destination_account_id: number | string;
	amount: string | number;
};

type NormalizedTransferInput = {
	source_account_id: number;
	destination_account_id: number;
	amount: string;
	occurred_on: string;
	description: string | null;
};

function normalizeTransfer(row: TransferRow): Transfer {
	return {
		...row,
		id: Number(row.id),
		source_account_id: Number(row.source_account_id),
		destination_account_id: Number(row.destination_account_id),
		amount: String(row.amount)
	};
}

function normalizeTransferInput(
	input: TransferInput
): NormalizedTransferInput | { error: string } {
	if (!Number.isInteger(input.sourceAccountId) || input.sourceAccountId <= 0) {
		return { error: 'Seleccioná una cuenta de origen válida.' };
	}

	if (!Number.isInteger(input.destinationAccountId) || input.destinationAccountId <= 0) {
		return { error: 'Seleccioná una cuenta de destino válida.' };
	}

	if (input.sourceAccountId === input.destinationAccountId) {
		return { error: 'La cuenta de origen y destino deben ser distintas.' };
	}

	if (!isValidAmount(input.amount)) {
		return { error: 'El importe debe ser mayor que cero y tener hasta dos decimales.' };
	}

	if (!isValidOccurredOn(input.occurredOn)) {
		return { error: 'La fecha debe ser válida y no puede ser futura.' };
	}

	const description = input.description.trim();

	return {
		source_account_id: input.sourceAccountId,
		destination_account_id: input.destinationAccountId,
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
	return error || !data.user ? `No hay una sesión válida para ${action} la transferencia.` : null;
}

function translateTransferError(error: { code?: string; message?: string }, action: string): string {
	const message = error.message ?? '';

	if (message.includes('TRANSFER_DATE_IN_FUTURE')) {
		return 'La fecha no puede ser futura.';
	}
	if (message.includes('TRANSFER_SOURCE_ACCOUNT_ARCHIVED')) {
		return 'No podés usar una cuenta de origen archivada.';
	}
	if (message.includes('TRANSFER_DESTINATION_ACCOUNT_ARCHIVED')) {
		return 'No podés usar una cuenta de destino archivada.';
	}
	if (message.includes('TRANSFER_CURRENCY_MISMATCH')) {
		return 'Las cuentas deben tener la misma moneda.';
	}
	if (message.includes('ACCOUNT_BALANCE_NEGATIVE')) {
		return 'La transferencia dejaría el saldo en negativo.';
	}
	if (
		message.includes('TRANSFER_ACCOUNT_NOT_FOUND') ||
		(message.includes('transfers_') && message.includes('_account_user_fkey'))
	) {
		return 'Seleccioná cuentas válidas.';
	}
	if (message.includes('transfers_accounts_different_check')) {
		return 'La cuenta de origen y destino deben ser distintas.';
	}

	return `No se pudo ${action} la transferencia. Intentá nuevamente.`;
}
