<script lang="ts">
	import { onMount } from 'svelte';
	import {
		createCustomReportPeriod,
		getReportPeriod,
		getTodayIsoDate,
		isReportPreset
	} from '$lib/reports/report-period';
	import { getFinancialReport } from '$lib/reports/report-service';
	import {
		type CategoryBreakdown,
		type CategoryReportMetric,
		type FinancialReport,
		type FinancialSummary,
		type MonthlyTrendPoint,
		type ReportMetric,
		type ReportPeriod,
		type ReportPreset
	} from '$lib/reports/types';

	const todayIso = getTodayIsoDate();
	const summaryMetrics: { key: ReportMetric; label: string }[] = [
		{ key: 'income', label: 'Ingresos' },
		{ key: 'expense', label: 'Gastos' },
		{ key: 'net', label: 'Resultado neto' }
	];
	const categoryMetricLabels: Record<CategoryReportMetric, string> = {
		income: 'Ingresos por categoría',
		expense: 'Gastos por categoría'
	};
	const categoryMetrics: CategoryReportMetric[] = ['income', 'expense'];

	const initialPeriod = getReportPeriod('current-month');
	let selectedPreset = $state<ReportPreset | 'custom'>('current-month');
	let period = $state<ReportPeriod>(initialPeriod);
	let customStartDate = $state(initialPeriod.startDate);
	let customEndDate = $state(initialPeriod.endDate);
	let report = $state<FinancialReport | null>(null);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let periodError = $state<string | null>(null);
	let requestVersion = 0;

	let currencyReports = $derived(buildCurrencyReports(report));

	onMount(() => {
		void loadReport(period);
	});

	async function loadReport(nextPeriod: ReportPeriod) {
		const currentRequest = ++requestVersion;
		period = nextPeriod;
		loading = true;
		loadError = null;
		periodError = null;
		report = null;

		const result = await getFinancialReport(nextPeriod);
		if (currentRequest !== requestVersion) return;

		if (result.error) {
			loadError = result.error;
		} else {
			report = result.data;
		}

		loading = false;
	}

	function handlePresetChange(event: Event) {
		const value = (event.currentTarget as HTMLSelectElement).value;
		if (!isReportPreset(value)) return;

		selectedPreset = value;
		const nextPeriod = getReportPeriod(value);
		customStartDate = nextPeriod.startDate;
		customEndDate = nextPeriod.endDate;
		void loadReport(nextPeriod);
	}

	function handleCustomPeriodSubmit(event: SubmitEvent) {
		event.preventDefault();

		const result = createCustomReportPeriod(customStartDate, customEndDate);
		if (result.error || !result.data) {
			periodError = result.error ?? 'Ingresá un rango de fechas válido.';
			return;
		}

		selectedPreset = 'custom';
		void loadReport(result.data);
	}

	function buildCurrencyReports(nextReport: FinancialReport | null): CurrencyReport[] {
		if (!nextReport) return [];

		return nextReport.summaries.map((summary) => {
			const categories = nextReport.categories.filter((category) => category.currency === summary.currency);
			return {
				summary,
				categoryGroups: categoryMetrics.map((metric) => ({
					metric,
					label: categoryMetricLabels[metric],
					items: categories.filter((category) => category.metric === metric)
				})),
				monthly: nextReport.monthly.filter((point) => point.currency === summary.currency)
			};
		});
	}

	function formatAmount(value: string) {
		const normalized = value.startsWith('-') ? value.slice(1) : value;
		const [whole, decimals = ''] = normalized.split('.');
		return `${whole}.${decimals.padEnd(2, '0')}`;
	}

	function formatMetricAmount(currency: string, metric: ReportMetric, value: string) {
		const isNegative = value.startsWith('-');
		const isZero = /^-?0\.00$/.test(value);
		const sign = metric === 'net' && !isZero ? (isNegative ? '−' : '+') : '';
		return `${sign} ${currency} ${formatAmount(value)}`.trim();
	}

	function formatPeriodDate(value: string) {
		return new Intl.DateTimeFormat('es-AR', {
			day: 'numeric',
			month: 'long',
			year: 'numeric',
			timeZone: 'UTC'
		}).format(new Date(`${value}T00:00:00Z`));
	}

	function formatMonth(value: string) {
		return new Intl.DateTimeFormat('es-AR', {
			month: 'long',
			year: 'numeric',
			timeZone: 'UTC'
		}).format(new Date(`${value}T00:00:00Z`));
	}

	function isNegative(value: string) {
		return value.startsWith('-');
	}

	type CategoryGroup = {
		metric: CategoryReportMetric;
		label: string;
		items: CategoryBreakdown[];
	};

	type CurrencyReport = {
		summary: FinancialSummary;
		categoryGroups: CategoryGroup[];
		monthly: MonthlyTrendPoint[];
	};
</script>

<svelte:head>
	<title>Reportes | CashPT</title>
</svelte:head>

<main class="reports-page">
	<header class="page-heading">
		<div>
			<p class="eyebrow">Análisis financiero</p>
			<h1>Reportes</h1>
			<p class="muted-text">Consultá ingresos, gastos y resultado neto sin mezclar monedas ni transferencias.</p>
		</div>
	</header>

	<section class="report-panel report-filters" aria-labelledby="report-filters-title">
		<div class="section-heading">
			<h2 id="report-filters-title">Período</h2>
			<p class="muted-text">Elegí un período predefinido o indicá fechas inclusivas.</p>
		</div>

		<div class="report-filter-grid">
			<div class="form-field">
				<label for="report-preset">Período predefinido</label>
				<select id="report-preset" value={selectedPreset} onchange={handlePresetChange}>
					<option value="current-month">Mes actual</option>
					<option value="previous-month">Mes anterior</option>
					<option value="current-year">Año actual</option>
					<option value="custom" disabled>Personalizado</option>
				</select>
			</div>

			<form class="report-custom-period" onsubmit={handleCustomPeriodSubmit}>
				<div class="form-field">
					<label for="report-start-date">Desde</label>
					<input id="report-start-date" type="date" bind:value={customStartDate} max={todayIso} />
				</div>
				<div class="form-field">
					<label for="report-end-date">Hasta</label>
					<input id="report-end-date" type="date" bind:value={customEndDate} max={todayIso} />
				</div>
				<button class="secondary-button" type="submit">Aplicar fechas</button>
			</form>
		</div>

		{#if periodError}
			<p class="inline-error" role="alert">{periodError}</p>
		{/if}
		<p class="report-effective-period" aria-live="polite">
			Período consultado: <strong>{formatPeriodDate(period.startDate)} — {formatPeriodDate(period.endDate)}</strong>
		</p>
	</section>

	{#if loading}
		<p class="page-state report-state" aria-live="polite">Cargando reporte…</p>
	{:else if loadError}
		<div class="state-block report-state-block">
			<p class="error-message" role="alert">{loadError}</p>
			<button class="secondary-button" type="button" onclick={() => void loadReport(period)}>Reintentar</button>
		</div>
	{:else if currencyReports.length === 0}
		<p class="empty-state report-empty-state">No hay movimientos en el período seleccionado.</p>
	{:else}
		<div class="report-currencies">
			{#each currencyReports as currencyReport}
				<section class="currency-report" aria-labelledby={`currency-report-${currencyReport.summary.currency}`}>
					<div class="currency-report-heading">
						<div>
							<p class="eyebrow">Moneda</p>
							<h2 id={`currency-report-${currencyReport.summary.currency}`}>{currencyReport.summary.currency}</h2>
						</div>
						<p class="muted-text">Los importes se muestran únicamente en {currencyReport.summary.currency}.</p>
					</div>

					<div class="report-summary-grid" aria-label={`Totales en ${currencyReport.summary.currency}`}>
						{#each summaryMetrics as metric}
							<article class={`report-metric-card report-metric-${metric.key}`}>
								<h3>{metric.label}</h3>
								<strong class:report-negative={metric.key === 'net' && isNegative(currencyReport.summary[metric.key])}>
									{formatMetricAmount(currencyReport.summary.currency, metric.key, currencyReport.summary[metric.key])}
								</strong>
							</article>
						{/each}
					</div>

					<div class="report-detail-grid">
						<section class="report-panel" aria-labelledby={`categories-${currencyReport.summary.currency}`}>
							<div class="section-heading">
								<h3 id={`categories-${currencyReport.summary.currency}`}>Por categoría</h3>
								<p class="muted-text">Importes ordenados de mayor a menor dentro de cada tipo.</p>
							</div>

							<div class="category-breakdown-grid">
								{#each currencyReport.categoryGroups as categoryGroup}
									<div class="category-breakdown">
										<h4>{categoryGroup.label}</h4>
										{#if categoryGroup.items.length === 0}
											<p class="empty-state">Sin datos.</p>
										{:else}
											<ul class="report-list">
												{#each categoryGroup.items as category (category.categoryId)}
													<li>
														<span>{category.categoryName}</span>
														<strong>{currencyReport.summary.currency} {formatAmount(category.amount)}</strong>
													</li>
												{/each}
											</ul>
										{/if}
									</div>
								{/each}
							</div>
						</section>

						<section class="report-panel" aria-labelledby={`monthly-${currencyReport.summary.currency}`}>
							<div class="section-heading">
								<h3 id={`monthly-${currencyReport.summary.currency}`}>Evolución mensual</h3>
								<p class="muted-text">Cada mes del período aparece aunque no tenga movimientos.</p>
							</div>

							<div class="monthly-table-wrapper">
								<table class="monthly-table">
									<caption class="sr-only">Evolución mensual en {currencyReport.summary.currency}</caption>
									<thead>
										<tr>
											<th scope="col">Mes</th>
											<th scope="col">Ingresos</th>
											<th scope="col">Gastos</th>
											<th scope="col">Neto</th>
										</tr>
									</thead>
									<tbody>
										{#each currencyReport.monthly as month}
											<tr>
												<th scope="row">{formatMonth(month.monthStart)}</th>
												<td>{currencyReport.summary.currency} {formatAmount(month.income)}</td>
												<td>{currencyReport.summary.currency} {formatAmount(month.expense)}</td>
												<td class:report-negative={isNegative(month.net)}>
													{formatMetricAmount(currencyReport.summary.currency, 'net', month.net)}
												</td>
											</tr>
										{/each}
									</tbody>
								</table>
							</div>
						</section>
					</div>
				</section>
			{/each}
		</div>
	{/if}
</main>
