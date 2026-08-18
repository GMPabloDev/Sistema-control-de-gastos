import type { Currency } from '$lib/accounts/types';

export const reportPresets = ['current-month', 'previous-month', 'current-year'] as const;
export type ReportPreset = (typeof reportPresets)[number];

export const reportSections = ['summary', 'category', 'monthly'] as const;
export type ReportSection = (typeof reportSections)[number];

export const reportMetrics = ['income', 'expense', 'net'] as const;
export type ReportMetric = (typeof reportMetrics)[number];
export type CategoryReportMetric = Exclude<ReportMetric, 'net'>;

export type ReportPeriod = {
	startDate: string;
	endDate: string;
};

export type FinancialReportRow = {
	section: ReportSection;
	currency: Currency;
	metric: ReportMetric;
	category_id: number | null;
	category_name: string | null;
	month_start: string | null;
	amount: string;
};

export type FinancialSummary = {
	currency: Currency;
	income: string;
	expense: string;
	net: string;
};

export type CategoryBreakdown = {
	currency: Currency;
	metric: CategoryReportMetric;
	categoryId: number;
	categoryName: string;
	amount: string;
};

export type MonthlyTrendPoint = {
	currency: Currency;
	monthStart: string;
	income: string;
	expense: string;
	net: string;
};

export type FinancialReport = {
	summaries: FinancialSummary[];
	categories: CategoryBreakdown[];
	monthly: MonthlyTrendPoint[];
};

export type ReportServiceResult<T> = {
	data: T | null;
	error: string | null;
};
