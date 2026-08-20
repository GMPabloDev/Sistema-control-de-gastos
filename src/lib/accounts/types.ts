export const accountTypes = ['cash', 'bank'] as const;
export type AccountType = (typeof accountTypes)[number];

export const currencies = ['PEN', 'USD'] as const;
export type Currency = (typeof currencies)[number];

export type Account = {
	id: number;
	user_id: string;
	name: string;
	type: AccountType;
	currency: Currency;
	opening_balance: string;
	current_balance: string;
	movement_count: number;
	transfer_count: number;
	payment_channel_count: number;
	subscription_count: number;
	active_subscription_count: number;
	is_archived: boolean;
	created_at: string;
};

export type AccountInput = {
	name: string;
	type: AccountType;
	currency: Currency;
	openingBalance: string;
};

export type AccountServiceResult<T> = {
	data: T | null;
	error: string | null;
};
