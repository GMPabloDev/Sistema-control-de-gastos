import { currencies, type Currency } from '$lib/accounts/types';
import {
	reportMetrics,
	type DecimalAmount,
	type FinancialReport,
	type FinancialReportComparison,
	type MetricComparison,
	type ComparisonPeriods,
	type ReportMetric
} from './types';

const decimalAmountPattern = /^-?\d+\.\d{2}$/;
const centsPerUnit = 100n;

export function buildFinancialReportComparison(
	current: FinancialReport,
	previous: FinancialReport,
	periods: ComparisonPeriods
): FinancialReportComparison {
	const currenciesWithActivity = currencies.filter(
		(currency) => hasCurrency(current, currency) || hasCurrency(previous, currency)
	);

	return {
		periods,
		currencies: currenciesWithActivity.map((currency) => ({
			currency,
			metrics: buildCurrencyMetrics(current, previous, currency)
		}))
	};
}

function buildCurrencyMetrics(
	current: FinancialReport,
	previous: FinancialReport,
	currency: Currency
): Record<ReportMetric, MetricComparison> {
	const currentSummary = current.summaries.find((summary) => summary.currency === currency);
	const previousSummary = previous.summaries.find((summary) => summary.currency === currency);
	const metrics = {} as Record<ReportMetric, MetricComparison>;

	for (const metric of reportMetrics) {
		metrics[metric] = compareAmounts(
			currentSummary?.[metric] ?? '0.00',
			previousSummary?.[metric] ?? '0.00'
		);
	}

	return metrics;
}

function compareAmounts(current: DecimalAmount, previous: DecimalAmount): MetricComparison {
	const currentCents = parseAmount(current);
	const previousCents = parseAmount(previous);
	const differenceCents = currentCents - previousCents;

	return {
		current: formatAmount(currentCents),
		previous: formatAmount(previousCents),
		difference: formatAmount(differenceCents),
		percentage: previousCents === 0n ? null : formatPercentage(differenceCents, previousCents),
		direction:
			differenceCents > 0n ? 'up' : differenceCents < 0n ? 'down' : 'same'
	};
}

function parseAmount(value: DecimalAmount): bigint {
	if (!decimalAmountPattern.test(value)) {
		throw new Error(`Invalid decimal amount: ${value}`);
	}

	const isNegative = value.startsWith('-');
	const normalized = isNegative ? value.slice(1) : value;
	const [whole, decimals] = normalized.split('.');
	const cents = BigInt(whole) * centsPerUnit + BigInt(decimals);
	return isNegative ? -cents : cents;
}

function formatAmount(cents: bigint): DecimalAmount {
	const isNegative = cents < 0n;
	const absoluteCents = isNegative ? -cents : cents;
	const whole = absoluteCents / centsPerUnit;
	const decimals = String(absoluteCents % centsPerUnit).padStart(2, '0');
	return `${isNegative ? '-' : ''}${whole}.${decimals}`;
}

function formatPercentage(differenceCents: bigint, previousCents: bigint): string {
	const denominator = previousCents < 0n ? -previousCents : previousCents;
	const percentageTenths = roundRatio(differenceCents * 1000n, denominator);
	const isNegative = percentageTenths < 0n;
	const absoluteTenths = isNegative ? -percentageTenths : percentageTenths;
	const whole = absoluteTenths / 10n;
	const decimal = absoluteTenths % 10n;
	return `${isNegative ? '-' : ''}${whole}.${decimal}`;
}

function roundRatio(numerator: bigint, denominator: bigint): bigint {
	const isNegative = numerator < 0n;
	const absoluteNumerator = isNegative ? -numerator : numerator;
	let quotient = absoluteNumerator / denominator;
	const remainder = absoluteNumerator % denominator;

	if (remainder * 2n >= denominator) quotient += 1n;
	return isNegative ? -quotient : quotient;
}

function hasCurrency(report: FinancialReport, currency: Currency): boolean {
	return report.summaries.some((summary) => summary.currency === currency);
}
