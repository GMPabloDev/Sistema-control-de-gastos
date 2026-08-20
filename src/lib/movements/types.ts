export const movementTypes = ['income', 'expense'] as const;
export type MovementType = (typeof movementTypes)[number];

export type Movement = {
	id: number;
	user_id: string;
	account_id: number;
	type: MovementType;
	category_id: number;
	payment_channel_id: number | null;
	subscription_period_id: number | null;
	amount: string;
	occurred_on: string;
	description: string | null;
	created_at: string;
};

export type MovementInput = {
	accountId: number;
	type: MovementType;
	categoryId: number;
	paymentChannelId: number | null;
	amount: string;
	occurredOn: string;
	description: string;
};

export type MovementServiceResult<T> = {
	data: T | null;
	error: string | null;
};
