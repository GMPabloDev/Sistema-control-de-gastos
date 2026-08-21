<script lang="ts">
	import type { Currency } from '$lib/accounts/types';
	import type { MetricComparison, ReportMetric } from '$lib/reports/types';

	type Props = {
		comparison: MetricComparison;
		currency: Currency;
		label: string;
		metric: ReportMetric;
	};

	let { comparison, currency, label, metric }: Props = $props();

	const directionLabels = {
		up: 'Subió',
		down: 'Bajó',
		same: 'Sin cambio',
		unavailable: 'Sin comparación'
	} as const;

	const directionSymbols = {
		up: '+',
		down: '-',
		same: '=',
		unavailable: '?'
	} as const;

	function formatAmount(value: string, signed = false) {
		const negative = value.startsWith('-');
		const normalized = negative ? value.slice(1) : value;
		const [whole, decimals = ''] = normalized.split('.');
		const isZero = /^0+$/.test(whole) && /^0*$/.test(decimals);
		const sign = negative ? '-' : signed && !isZero ? '+' : '';
		return `${currency} ${sign}${whole}.${decimals.padEnd(2, '0')}`;
	}

	function formatPercentage() {
		if (comparison.percentage === null || comparison.direction === 'unavailable') {
			return 'Sin referencia';
		}

		const sign = comparison.percentage.startsWith('-') || comparison.percentage === '0.0' ? '' : '+';
		return `${sign}${comparison.percentage}%`;
	}
</script>

<article class={`report-comparison-card report-comparison-card--${metric}`}>
	<header class="report-comparison-card__header">
		<div>
			<p>{label}</p>
			<span>{currency}</span>
		</div>
		<strong>{formatAmount(comparison.current)}</strong>
	</header>

	<dl class="report-comparison-card__details">
		<div>
			<dt>Período anterior</dt>
			<dd>{formatAmount(comparison.previous)}</dd>
		</div>
		<div>
			<dt>Cambio</dt>
			<dd class={`report-comparison-change report-comparison-change--${comparison.direction}`}>
				<span aria-hidden="true">{directionSymbols[comparison.direction]}</span>
				<span>{directionLabels[comparison.direction]}</span>
				<span>{formatAmount(comparison.difference, true)}</span>
				<span>{formatPercentage()}</span>
			</dd>
		</div>
	</dl>
</article>

<style>
	.report-comparison-card {
		display: grid;
		gap: var(--space-4);
		padding: var(--space-4);
		border: 1px solid var(--color-border);
		border-radius: var(--radius-md);
		background: var(--color-surface);
	}

	.report-comparison-card--income {
		border-color: var(--color-income-border);
		background: var(--color-income-surface);
	}

	.report-comparison-card--expense {
		border-color: var(--color-expense-border);
		background: var(--color-expense-surface);
	}

	.report-comparison-card__header {
		display: flex;
		align-items: start;
		justify-content: space-between;
		gap: var(--space-3);
	}

	.report-comparison-card__header p,
	.report-comparison-card__header span,
	.report-comparison-card__details dt,
	.report-comparison-card__details dd {
		margin: 0;
	}

	.report-comparison-card__header p {
		color: var(--color-text-muted);
		font-size: 0.85rem;
		font-weight: 700;
	}

	.report-comparison-card__header span {
		display: block;
		margin-top: var(--space-1);
		color: var(--color-text-muted);
		font-size: 0.75rem;
	}

	.report-comparison-card__header strong {
		color: var(--color-text);
		font-size: 1.25rem;
		font-variant-numeric: tabular-nums;
		text-align: right;
	}

	.report-comparison-card--income .report-comparison-card__header strong {
		color: var(--color-income);
	}

	.report-comparison-card--expense .report-comparison-card__header strong {
		color: var(--color-expense);
	}

	.report-comparison-card__details {
		display: grid;
		gap: var(--space-2);
		margin: 0;
	}

	.report-comparison-card__details > div {
		display: flex;
		align-items: baseline;
		justify-content: space-between;
		gap: var(--space-3);
	}

	.report-comparison-card__details dt {
		color: var(--color-text-muted);
		font-size: 0.8rem;
	}

	.report-comparison-card__details dd {
		color: var(--color-text);
		font-size: 0.85rem;
		font-variant-numeric: tabular-nums;
		text-align: right;
	}

	.report-comparison-change {
		display: flex;
		flex-wrap: wrap;
		justify-content: end;
		gap: 0 var(--space-2);
		font-weight: 700;
	}

	.report-comparison-change--up,
	.report-comparison-change--down,
	.report-comparison-change--same,
	.report-comparison-change--unavailable {
		color: var(--color-text-muted);
	}
</style>
