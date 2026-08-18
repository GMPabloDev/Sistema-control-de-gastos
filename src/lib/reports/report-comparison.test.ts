import { describe, expect, test } from 'bun:test';
import type { Currency } from '$lib/accounts/types';
import { buildFinancialReportComparison } from './report-comparison';
import type { FinancialReport, FinancialSummary } from './types';

const periods = {
	current: { startDate: '2026-08-01', endDate: '2026-08-18' },
	previous: { startDate: '2026-07-14', endDate: '2026-07-31' }
};

describe('buildFinancialReportComparison', () => {
	test('calculates positive and negative differences with a signed net value', () => {
		const comparison = buildFinancialReportComparison(
			report(summary('PEN', '150.00', '40.00', '-25.00')),
			report(summary('PEN', '100.00', '50.00', '-40.00')),
			periods
		);
		const metrics = comparison.currencies[0].metrics;

		expect(metrics.income).toEqual({
			current: '150.00',
			previous: '100.00',
			difference: '50.00',
			percentage: '50.0',
			direction: 'up'
		});
		expect(metrics.expense).toEqual({
			current: '40.00',
			previous: '50.00',
			difference: '-10.00',
			percentage: '-20.0',
			direction: 'down'
		});
		expect(metrics.net).toEqual({
			current: '-25.00',
			previous: '-40.00',
			difference: '15.00',
			percentage: '37.5',
			direction: 'up'
		});
	});

	test('returns no percentage when the previous amount is zero', () => {
		const comparison = buildFinancialReportComparison(
			report(summary('PEN', '25.00', '0.00', '25.00')),
			report(summary('PEN', '0.00', '0.00', '0.00')),
			periods
		);

		expect(comparison.currencies[0].metrics.income).toEqual({
			current: '25.00',
			previous: '0.00',
			difference: '25.00',
			percentage: null,
			direction: 'up'
		});
	});

	test('marks an unchanged amount as same and reports zero percent', () => {
		const comparison = buildFinancialReportComparison(
			report(summary('PEN', '50.00', '50.00', '0.00')),
			report(summary('PEN', '50.00', '50.00', '0.00')),
			periods
		);

		expect(comparison.currencies[0].metrics.expense).toEqual({
			current: '50.00',
			previous: '50.00',
			difference: '0.00',
			percentage: '0.0',
			direction: 'same'
		});
	});

	test('rounds signed percentages to one decimal without floating point', () => {
		const comparison = buildFinancialReportComparison(
			report(summary('PEN', '0.01', '0.00', '0.01')),
			report(summary('PEN', '0.03', '0.00', '0.03')),
			periods
		);

		expect(comparison.currencies[0].metrics.income).toEqual({
			current: '0.01',
			previous: '0.03',
			difference: '-0.02',
			percentage: '-66.7',
			direction: 'down'
		});
	});

	test('unites currencies that have activity in only one period', () => {
		const comparison = buildFinancialReportComparison(
			report(summary('PEN', '10.00', '4.00', '6.00')),
			report(summary('USD', '10.00', '4.00', '6.00')),
			periods
		);

		expect(comparison.currencies.map((currency) => currency.currency)).toEqual(['PEN', 'USD']);
		expect(comparison.currencies[0].metrics.income).toEqual({
			current: '10.00',
			previous: '0.00',
			difference: '10.00',
			percentage: null,
			direction: 'up'
		});
		expect(comparison.currencies[1].metrics.income).toEqual({
			current: '0.00',
			previous: '10.00',
			difference: '-10.00',
			percentage: '-100.0',
			direction: 'down'
		});
	});
});

function report(summaryValue: FinancialSummary): FinancialReport {
	return { summaries: [summaryValue], categories: [], monthly: [] };
}

function summary(
	currency: Currency,
	income: string,
	expense: string,
	net: string
): FinancialSummary {
	return { currency, income, expense, net };
}
