export const paymentChannelTypes = ['debit_card', 'yape', 'plin', 'other'] as const;
export type PaymentChannelType = (typeof paymentChannelTypes)[number];

export type PaymentChannel = {
	id: number;
	user_id: string;
	account_id: number;
	name: string;
	type: PaymentChannelType;
	is_archived: boolean;
	created_at: string;
	movement_count: number;
	subscription_count: number;
	active_subscription_count: number;
};

export type PaymentChannelInput = {
	accountId: number;
	name: string;
	type: PaymentChannelType;
};

export type PaymentChannelServiceResult<T> = {
	data: T | null;
	error: string | null;
};
