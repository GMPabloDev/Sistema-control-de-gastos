import type { Currency } from '$lib/accounts/types';
import type { BudgetProgress } from '$lib/budgets/types';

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

export type DecimalAmount = string;

export type ComparisonPeriods = {
	current: ReportPeriod;
	previous: ReportPeriod;
};

export type ComparisonDirection = 'up' | 'down' | 'same' | 'unavailable';

export type MetricComparison = {
	current: DecimalAmount;
	previous: DecimalAmount;
	difference: DecimalAmount;
	percentage: string | null;
	direction: ComparisonDirection;
};

export type CurrencyComparison = {
	currency: Currency;
	metrics: Record<ReportMetric, MetricComparison>;
};

export type FinancialReportComparison = {
	periods: ComparisonPeriods;
	currencies: CurrencyComparison[];
};

export type FinancialReportRow = {
	section: ReportSection;
	currency: Currency;
	metric: ReportMetric;
	category_id: number | null;
	category_name: string | null;
	month_start: string | null;
	amount: DecimalAmount;
};

export type FinancialSummary = {
	currency: Currency;
	income: DecimalAmount;
	expense: DecimalAmount;
	net: DecimalAmount;
};

export type CategoryBreakdown = {
	currency: Currency;
	metric: CategoryReportMetric;
	categoryId: number;
	categoryName: string;
	amount: DecimalAmount;
};

export type MonthlyTrendPoint = {
	currency: Currency;
	monthStart: string;
	income: DecimalAmount;
	expense: DecimalAmount;
	net: DecimalAmount;
};

export type FinancialReport = {
	summaries: FinancialSummary[];
	categories: CategoryBreakdown[];
	monthly: MonthlyTrendPoint[];
};

export type CategoryBarItem = {
	categoryId: number;
	categoryName: string;
	metric: CategoryReportMetric;
	amount: DecimalAmount;
	share: string;
	rank: number;
};

export type TrendChartModel = {
	currency: Currency;
	points: MonthlyTrendPoint[];
	series: {
		metric: ReportMetric;
		label: string;
	}[];
};

export type ReportViewState = {
	selectedCurrency: Currency | null;
	showTrendData: boolean;
};

export type ReportServiceResult<T> = {
	data: T | null;
	error: string | null;
};

export type BudgetProgressServiceResult = ReportServiceResult<BudgetProgress[]>;
