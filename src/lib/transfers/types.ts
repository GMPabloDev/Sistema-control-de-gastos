export type Transfer = {
	id: number;
	user_id: string;
	source_account_id: number;
	destination_account_id: number;
	amount: string;
	occurred_on: string;
	description: string | null;
	created_at: string;
};

export type TransferInput = {
	sourceAccountId: number;
	destinationAccountId: number;
	amount: string;
	occurredOn: string;
	description: string;
};

export type TransferServiceResult<T> = {
	data: T | null;
	error: string | null;
};
