<script lang="ts">
	import type { TrendChartModel } from '$lib/reports/types';

	type Props = {
		description?: string;
		id: string;
		model: TrendChartModel;
		title: string;
	};

	type ChartPoint = {
		monthStart: string;
		x: number;
	};

	type ChartSeries = {
		metric: TrendChartModel['series'][number]['metric'];
		points: string;
	};

	type ChartData = {
		labels: ChartPoint[];
		max: number;
		min: number;
		series: ChartSeries[];
		zeroY: number;
	};

	let { description = 'Evolución mensual de ingresos, gastos y resultado neto.', id, model, title }: Props = $props();
	let chartData = $derived(buildChartData(model));

	const metricLabels = {
		income: 'Ingresos',
		expense: 'Gastos',
		net: 'Resultado neto'
	} as const;

	function buildChartData(chartModel: TrendChartModel): ChartData {
		const values = chartModel.points.flatMap((point) =>
			chartModel.series.map((series) => toChartValue(point[series.metric]))
		);
		const min = Math.min(0, ...values);
		const max = Math.max(0, ...values);
		const range = max - min || 1;
		const labels = chartModel.points.map((point, index) => ({
			monthStart: point.monthStart,
			x: getX(index, chartModel.points.length)
		}));

		return {
			labels,
			max,
			min,
			series: chartModel.series.map((series) => ({
				metric: series.metric,
				points: chartModel.points
					.map((point, index) => {
						const y = getY(toChartValue(point[series.metric]), min, range);
						return `${getX(index, chartModel.points.length)},${y}`;
					})
					.join(' ')
			})),
			zeroY: getY(0, min, range)
		};
	}

	function toChartValue(value: string) {
		const numeric = Number(value);
		return Number.isFinite(numeric) ? numeric : 0;
	}

	function getX(index: number, pointCount: number) {
		return pointCount <= 1 ? 50 : 8 + (index * 84) / (pointCount - 1);
	}

	function getY(value: number, min: number, range: number) {
		return 48 - ((value - min) / range) * 40;
	}

	function formatMonth(value: string) {
		return new Intl.DateTimeFormat('es-PE', {
			month: 'short',
			year: 'numeric',
			timeZone: 'UTC'
		}).format(new Date(`${value}T00:00:00Z`));
	}
</script>

<figure class="report-trend-chart" aria-labelledby={`${id}-title`}>
	<figcaption>
		<h3 id={`${id}-title`}>{title}</h3>
		<p id={`${id}-description`}>{description}</p>
	</figcaption>

	<div class="report-trend-chart__legend" aria-label="Series del gráfico">
		{#each model.series as series}
			<span class={`report-trend-chart__legend-item report-trend-chart__legend-item--${series.metric}`}>
				<span aria-hidden="true"></span>
				{series.label || metricLabels[series.metric]}
			</span>
		{/each}
	</div>

	{#if model.points.length === 0}
		<p class="report-trend-chart__empty">Sin datos mensuales en este período.</p>
	{:else}
		<svg
			class="report-trend-chart__svg"
			viewBox="0 0 100 56"
			role="img"
			aria-labelledby={`${id}-title ${id}-description`}
			preserveAspectRatio="none"
		>
			<line class="report-trend-chart__axis" x1="8" x2="92" y1={chartData.zeroY} y2={chartData.zeroY} />
			{#each chartData.series as series}
				<polyline
					class={`report-trend-chart__line report-trend-chart__line--${series.metric}`}
					points={series.points}
					fill="none"
					vector-effect="non-scaling-stroke"
				/>
			{/each}
			{#each chartData.labels as label, index}
				{#if index === 0 || index === chartData.labels.length - 1 || index === Math.floor(chartData.labels.length / 2)}
					<text class="report-trend-chart__label" x={label.x} y="55" text-anchor={index === 0 ? 'start' : index === chartData.labels.length - 1 ? 'end' : 'middle'}>
						{formatMonth(label.monthStart)}
					</text>
				{/if}
			{/each}
		</svg>
		<p class="report-trend-chart__range" aria-hidden="true">
			Escala: {chartData.min.toFixed(2)} a {chartData.max.toFixed(2)}
		</p>
	{/if}
</figure>

<style>
	.report-trend-chart {
		display: grid;
		gap: var(--space-4);
		margin: 0;
	}

	.report-trend-chart figcaption h3,
	.report-trend-chart figcaption p,
	.report-trend-chart__empty,
	.report-trend-chart__range {
		margin: 0;
	}

	.report-trend-chart figcaption h3 {
		color: var(--color-text);
		font-size: 1rem;
	}

	.report-trend-chart figcaption p,
	.report-trend-chart__empty,
	.report-trend-chart__range {
		margin-top: var(--space-1);
		color: var(--color-text-muted);
		font-size: 0.85rem;
		line-height: 1.45;
	}

	.report-trend-chart__legend {
		display: flex;
		flex-wrap: wrap;
		gap: var(--space-3) var(--space-4);
		color: var(--color-text-muted);
		font-size: 0.8rem;
		font-weight: 700;
	}

	.report-trend-chart__legend-item {
		display: inline-flex;
		align-items: center;
		gap: var(--space-2);
	}

	.report-trend-chart__legend-item > span {
		display: block;
		height: 0.7rem;
		width: 1.5rem;
		border-top: 3px solid currentColor;
	}

	.report-trend-chart__legend-item--income {
		color: var(--color-income);
	}

	.report-trend-chart__legend-item--expense {
		color: var(--color-expense);
	}

	.report-trend-chart__legend-item--net {
		color: var(--color-accent-strong);
	}

	.report-trend-chart__svg {
		display: block;
		width: 100%;
		min-height: 14rem;
		overflow: visible;
		border: 1px solid var(--color-border);
		border-radius: var(--radius-md);
		background: var(--color-surface-raised);
	}

	.report-trend-chart__axis {
		stroke: var(--color-border);
		stroke-dasharray: 1 2;
		stroke-width: 0.5;
	}

	.report-trend-chart__line {
		stroke-linecap: round;
		stroke-linejoin: round;
		stroke-width: 1.8;
	}

	.report-trend-chart__line--income {
		stroke: var(--color-income);
	}

	.report-trend-chart__line--expense {
		stroke: var(--color-expense);
	}

	.report-trend-chart__line--net {
		stroke: var(--color-accent-strong);
		stroke-dasharray: 4 2;
	}

	.report-trend-chart__label {
		fill: var(--color-text-muted);
		font-size: 3px;
	}

	.report-trend-chart__range {
		font-variant-numeric: tabular-nums;
	}
</style>
