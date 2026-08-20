export const categoryTypes = ['income', 'expense'] as const;
export type CategoryType = (typeof categoryTypes)[number];

export type Category = {
	id: number;
	user_id: string;
	name: string;
	type: CategoryType;
	is_archived: boolean;
	created_at: string;
	movement_count: number;
	budget_count: number;
	subscription_count: number;
	active_subscription_count: number;
};

export type CategoryInput = {
	name: string;
	type: CategoryType;
};

export type CategoryServiceResult<T> = {
	data: T | null;
	error: string | null;
};
