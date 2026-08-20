import { supabase } from '$lib/supabase/client';
import {
	paymentChannelTypes,
	type PaymentChannel,
	type PaymentChannelInput,
	type PaymentChannelServiceResult
} from './types';

const paymentChannelSelect =
	'id, user_id, account_id, name, type, is_archived, created_at, movement_count, subscription_count, active_subscription_count';
const paymentChannelWriteSelect = 'id';

export async function listPaymentChannels(): Promise<PaymentChannelServiceResult<PaymentChannel[]>> {
	const { data, error } = await supabase
		.from('payment_channel_usage')
		.select(paymentChannelSelect)
		.order('is_archived', { ascending: true })
		.order('name', { ascending: true });

	if (error) {
		return { data: null, error: 'No se pudieron cargar los canales de pago. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizePaymentChannel), error: null };
}

export async function createPaymentChannel(
	input: PaymentChannelInput
): Promise<PaymentChannelServiceResult<PaymentChannel>> {
	const validationError = validatePaymentChannelInput(input);
	if (validationError) return { data: null, error: validationError };

	const sessionError = await getSessionError('crear');
	if (sessionError) return { data: null, error: sessionError };

	const { data: userData } = await supabase.auth.getUser();
	const { data, error } = await supabase
		.from('payment_channels')
		.insert({
			user_id: userData.user!.id,
			account_id: input.accountId,
			name: input.name.trim(),
			type: input.type
		})
		.select(paymentChannelWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translatePaymentChannelError(error, 'crear') };
	}

	return getPaymentChannelById(data.id, 'crear');
}

export async function updatePaymentChannel(
	paymentChannelId: number,
	input: PaymentChannelInput
): Promise<PaymentChannelServiceResult<PaymentChannel>> {
	const validationError = validatePaymentChannelInput(input);
	if (validationError) return { data: null, error: validationError };

	const sessionError = await getSessionError('actualizar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('payment_channels')
		.update({
			account_id: input.accountId,
			name: input.name.trim(),
			type: input.type
		})
		.eq('id', paymentChannelId)
		.select(paymentChannelWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translatePaymentChannelError(error, 'actualizar') };
	}

	return getPaymentChannelById(data.id, 'actualizar');
}

export async function setPaymentChannelArchived(
	paymentChannelId: number,
	isArchived: boolean
): Promise<PaymentChannelServiceResult<PaymentChannel>> {
	const sessionError = await getSessionError(isArchived ? 'archivar' : 'reactivar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('payment_channels')
		.update({ is_archived: isArchived })
		.eq('id', paymentChannelId)
		.select(paymentChannelWriteSelect)
		.single();

	if (error) {
		return {
			data: null,
			error: translatePaymentChannelError(error, isArchived ? 'archivar' : 'reactivar')
		};
	}

	return getPaymentChannelById(data.id, isArchived ? 'archivar' : 'reactivar');
}

export async function deletePaymentChannel(
	paymentChannelId: number
): Promise<PaymentChannelServiceResult<null>> {
	const sessionError = await getSessionError('eliminar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('payment_channels')
		.delete()
		.eq('id', paymentChannelId)
		.select('id')
		.single();

	if (error || !data) {
		return {
			data: null,
			error: error
				? translatePaymentChannelError(error, 'eliminar')
				: 'No se pudo eliminar el canal de pago. Intentá nuevamente.'
		};
	}

	return { data: null, error: null };
}

type PaymentChannelRow = Omit<
	PaymentChannel,
	'id' | 'account_id' | 'movement_count' | 'subscription_count' | 'active_subscription_count'
> & {
	id: number | string;
	account_id: number | string;
	movement_count: number | string;
	subscription_count: number | string;
	active_subscription_count: number | string;
};

function normalizePaymentChannel(row: PaymentChannelRow): PaymentChannel {
	return {
		...row,
		id: Number(row.id),
		account_id: Number(row.account_id),
		movement_count: Number(row.movement_count),
		subscription_count: Number(row.subscription_count),
		active_subscription_count: Number(row.active_subscription_count)
	};
}

async function getPaymentChannelById(
	paymentChannelId: number,
	action: string
): Promise<PaymentChannelServiceResult<PaymentChannel>> {
	const { data, error } = await supabase
		.from('payment_channel_usage')
		.select(paymentChannelSelect)
		.eq('id', paymentChannelId)
		.single();

	if (error || !data) {
		return { data: null, error: `No se pudo ${action} el canal de pago. Intentá nuevamente.` };
	}

	return { data: normalizePaymentChannel(data), error: null };
}

function validatePaymentChannelInput(input: PaymentChannelInput): string | null {
	if (!input.name.trim()) return 'Ingresá un nombre para el canal de pago.';
	if (!Number.isInteger(input.accountId) || input.accountId <= 0) {
		return 'Seleccioná una cuenta bancaria válida.';
	}
	if (!paymentChannelTypes.includes(input.type)) {
		return 'Seleccioná un tipo de canal de pago válido.';
	}

	return null;
}

async function getSessionError(action: string): Promise<string | null> {
	const { data, error } = await supabase.auth.getUser();
	return error || !data.user ? `No hay una sesión válida para ${action} el canal de pago.` : null;
}

function translatePaymentChannelError(
	error: { code?: string; message?: string },
	action: string
): string {
	const message = error.message ?? '';

	if (error.code === '23505' && message.includes('payment_channels_user_account_name_unique_idx')) {
		return action === 'actualizar'
			? 'Ya existe otro canal con ese nombre en la cuenta seleccionada.'
			: 'Ya existe un canal con ese nombre en la cuenta seleccionada.';
	}

	if (message.includes('PAYMENT_CHANNEL_ACCOUNT_NOT_BANK')) {
		return 'Los canales de pago solo pueden vincularse a cuentas bancarias.';
	}
	if (message.includes('PAYMENT_CHANNEL_ACCOUNT_ARCHIVED')) {
		return 'No podés vincular un canal de pago a una cuenta archivada.';
	}
	if (message.includes('PAYMENT_CHANNEL_ACCOUNT_NOT_FOUND')) {
		return 'Seleccioná una cuenta bancaria válida.';
	}
	if (message.includes('PAYMENT_CHANNEL_HAS_MOVEMENTS')) {
		return action === 'eliminar'
			? 'No se puede eliminar un canal que tiene movimientos.'
			: 'No se puede cambiar la cuenta de un canal que tiene movimientos.';
	}
	if (message.includes('PAYMENT_CHANNEL_HAS_ACTIVE_SUBSCRIPTIONS')) {
		return 'No se puede archivar un canal de pago que tiene suscripciones activas.';
	}
	if (message.includes('PAYMENT_CHANNEL_HAS_SUBSCRIPTIONS')) {
		return action === 'eliminar'
			? 'No se puede eliminar un canal de pago que tiene suscripciones vinculadas.'
			: 'No se puede cambiar la cuenta de un canal que tiene suscripciones vinculadas.';
	}

	return `No se pudo ${action} el canal de pago. Intentá nuevamente.`;
}
