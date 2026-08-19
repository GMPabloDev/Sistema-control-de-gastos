import type { Currency } from '$lib/accounts/types';

export const budgetStatuses = ['available', 'exhausted', 'exceeded', 'incomplete'] as const;
export type BudgetStatus = (typeof budgetStatuses)[number];

export type DecimalAmount = string;

export type BudgetPeriod = {
	startDate: string;
	endDate: string;
};

export type CategoryBudget = {
	id: number;
	user_id: string;
	category_id: number;
	category_type: 'expense';
	currency: Currency;
	month_start: string;
	amount: DecimalAmount;
	created_at: string;
};

export type CategoryBudgetInput = {
	categoryId: number;
	currency: Currency;
	monthStart: string;
	amount: string;
};

export type BudgetProgressRow = {
	category_id: number | string;
	category_name: string;
	currency: Currency;
	budget_amount: DecimalAmount;
	spent_amount: DecimalAmount;
	budgeted_months: number | string;
	period_months: number | string;
	coverage_complete: boolean;
};

export type BudgetProgress = {
	categoryId: number;
	categoryName: string;
	currency: Currency;
	budgetAmount: DecimalAmount;
	spentAmount: DecimalAmount;
	budgetedMonths: number;
	periodMonths: number;
	coverageComplete: boolean;
	remainingAmount: DecimalAmount | null;
	excessAmount: DecimalAmount | null;
	percentage: string | null;
	status: BudgetStatus;
};

export type BudgetServiceResult<T> = {
	data: T | null;
	error: string | null;
};
