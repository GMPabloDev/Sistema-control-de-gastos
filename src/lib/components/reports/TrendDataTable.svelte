<script lang="ts">
	import type { Currency } from '$lib/accounts/types';
	import type { MonthlyTrendPoint } from '$lib/reports/types';

	type Props = {
		currency: Currency;
		id: string;
		open?: boolean;
		points: MonthlyTrendPoint[];
		title?: string;
	};

	let {
		currency,
		id,
		open = $bindable(false),
		points,
		title = 'Ver datos'
	}: Props = $props();

	function formatAmount(value: string) {
		const negative = value.startsWith('-');
		const normalized = negative ? value.slice(1) : value;
		const [whole, decimals = ''] = normalized.split('.');
		return `${currency} ${negative ? '-' : ''}${whole}.${decimals.padEnd(2, '0')}`;
	}

	function formatMonth(value: string) {
		return new Intl.DateTimeFormat('es-PE', {
			month: 'long',
			year: 'numeric',
			timeZone: 'UTC'
		}).format(new Date(`${value}T00:00:00Z`));
	}
</script>

<details class="report-trend-data" {id} bind:open>
	<summary>{title}</summary>
	<div class="report-trend-data__table-wrapper">
		<table>
			<caption class="sr-only">Datos mensuales en {currency}</caption>
			<thead>
				<tr>
					<th scope="col">Mes</th>
					<th scope="col">Ingresos</th>
					<th scope="col">Gastos</th>
					<th scope="col">Resultado neto</th>
				</tr>
			</thead>
			<tbody>
				{#each points as point (point.monthStart)}
					<tr>
						<th scope="row">{formatMonth(point.monthStart)}</th>
						<td>{formatAmount(point.income)}</td>
						<td>{formatAmount(point.expense)}</td>
						<td>{formatAmount(point.net)}</td>
					</tr>
				{/each}
			</tbody>
		</table>
	</div>
</details>

<style>
	.report-trend-data {
		border-top: 1px solid var(--color-border);
	}

	.report-trend-data summary {
		display: flex;
		align-items: center;
		min-height: var(--touch-target-min);
		padding: var(--space-2) 0;
		color: var(--color-accent-strong);
		font-weight: 700;
		cursor: pointer;
	}

	.report-trend-data__table-wrapper {
		width: 100%;
		overflow-x: auto;
		padding-bottom: var(--space-3);
	}

	.report-trend-data table {
		width: 100%;
		min-width: 34rem;
		border-collapse: collapse;
		color: var(--color-text-muted);
		font-size: 0.85rem;
		font-variant-numeric: tabular-nums;
		text-align: right;
	}

	.report-trend-data th,
	.report-trend-data td {
		padding: var(--space-3) var(--space-2);
		border-bottom: 1px solid var(--color-border);
	}

	.report-trend-data th:first-child,
	.report-trend-data td:first-child {
		padding-left: 0;
		text-align: left;
	}

	.report-trend-data th:last-child,
	.report-trend-data td:last-child {
		padding-right: 0;
	}

	.report-trend-data tbody th {
		color: var(--color-text);
		font-weight: 700;
	}
</style>
