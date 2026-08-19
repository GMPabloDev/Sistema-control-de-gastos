import type { BudgetProgress, BudgetProgressRow, DecimalAmount } from './types';

const decimalAmountPattern = /^-?\d+\.\d{2}$/;
const centsPerUnit = 100n;

export function buildBudgetProgress(row: BudgetProgressRow): BudgetProgress {
	const budgetCents = parseAmount(row.budget_amount);
	const spentCents = parseAmount(row.spent_amount);

	if (!row.coverage_complete) {
		return {
			categoryId: Number(row.category_id),
			categoryName: row.category_name,
			currency: row.currency,
			budgetAmount: formatAmount(budgetCents),
			spentAmount: formatAmount(spentCents),
			budgetedMonths: Number(row.budgeted_months),
			periodMonths: Number(row.period_months),
			coverageComplete: false,
			remainingAmount: null,
			excessAmount: null,
			percentage: null,
			status: 'incomplete'
		};
	}

	const differenceCents = budgetCents - spentCents;
	const excessCents = spentCents - budgetCents;

	return {
		categoryId: Number(row.category_id),
		categoryName: row.category_name,
		currency: row.currency,
		budgetAmount: formatAmount(budgetCents),
		spentAmount: formatAmount(spentCents),
		budgetedMonths: Number(row.budgeted_months),
		periodMonths: Number(row.period_months),
		coverageComplete: true,
		remainingAmount: formatAmount(differenceCents > 0n ? differenceCents : 0n),
		excessAmount: formatAmount(excessCents > 0n ? excessCents : 0n),
		percentage: formatPercentage(spentCents, budgetCents),
		status: spentCents < budgetCents ? 'available' : spentCents === budgetCents ? 'exhausted' : 'exceeded'
	};
}

export function buildBudgetProgressList(rows: BudgetProgressRow[]): BudgetProgress[] {
	return rows.map(buildBudgetProgress);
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

function formatPercentage(valueCents: bigint, budgetCents: bigint): string {
	const percentageTenths = roundRatio(valueCents * 1000n, budgetCents);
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
