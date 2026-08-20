<script lang="ts">
	import { onMount } from 'svelte';
	import type { Currency } from '$lib/accounts/types';
	import BudgetProgressList from '$lib/components/budgets/BudgetProgressList.svelte';
	import CurrencySelector from '$lib/components/reports/CurrencySelector.svelte';
	import CategoryBarList from '$lib/components/reports/CategoryBarList.svelte';
	import MetricComparisonCard from '$lib/components/reports/MetricComparisonCard.svelte';
	import TrendChart from '$lib/components/reports/TrendChart.svelte';
	import TrendDataTable from '$lib/components/reports/TrendDataTable.svelte';
	import {
		createCustomReportPeriod,
		getReportPeriod,
		getTodayIsoDate,
		isReportPreset
	} from '$lib/reports/report-period';
	import {
		getFinancialReport,
		getFinancialReportComparison,
		type FinancialReportComparisonLoad
	} from '$lib/reports/report-service';
	import { getBudgetProgress } from '$lib/budgets/budget-service';
	import {
		buildCategoryBarItems,
		buildFinancialReportComparison,
		buildUnavailableFinancialReportComparison
	} from '$lib/reports/report-comparison';
	import {
		type CurrencyComparison,
		type FinancialReportComparison,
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

	const initialPeriod = getReportPeriod('current-month');
	let selectedPreset = $state<ReportPreset | 'custom'>('current-month');
	let period = $state<ReportPeriod>(initialPeriod);
	let customStartDate = $state(initialPeriod.startDate);
	let customEndDate = $state(initialPeriod.endDate);
	let periodError = $state<string | null>(null);
	let comparisonLoad = $state<FinancialReportComparisonLoad | null>(null);
	let loading = $state(true);
	let comparisonRetrying = $state(false);
	let budgetRetrying = $state(false);
	let selectedCurrency = $state<Currency | null>(null);
	let showTrendData = $state(false);
	let requestVersion = 0;

	let report = $derived(comparisonLoad?.current.data ?? null);
	let currentError = $derived(comparisonLoad?.current.error ?? null);
	let comparisonError = $derived(comparisonLoad?.previous.error ?? null);
	let budgetError = $derived(comparisonLoad?.budget.error ?? null);
	let selectedBudgetItems = $derived(
		comparisonLoad?.budget.data?.filter((item) => item.currency === selectedCurrency) ?? []
	);
	let financialComparison = $derived.by<FinancialReportComparison | null>(() => {
		const current = comparisonLoad?.current.data;
		if (!current || !comparisonLoad) return null;

		const periods = {
			current: comparisonLoad.currentPeriod,
			previous: comparisonLoad.previousPeriod
		};
		return comparisonLoad.previous.data
			? buildFinancialReportComparison(current, comparisonLoad.previous.data, periods)
			: buildUnavailableFinancialReportComparison(current, periods);
	});
	let availableCurrencies = $derived(
		Array.from(
			new Set([
				...(financialComparison?.currencies.map((currency) => currency.currency) ?? []),
				...(comparisonLoad?.budget.data?.map((item) => item.currency) ?? [])
			])
		)
	);
	let selectedComparison = $derived<CurrencyComparison | null>(
		financialComparison?.currencies.find((currency) => currency.currency === selectedCurrency) ?? null
	);
	let selectedSummary = $derived(
		report?.summaries.find((summary) => summary.currency === selectedCurrency) ?? null
	);
	let selectedCategories = $derived(
		report?.categories.filter((category) => category.currency === selectedCurrency) ?? []
	);
	let categoryItems = $derived({
		income: buildCategoryBarItems(
			selectedCategories.filter((category) => category.metric === 'income'),
			selectedSummary?.income ?? '0.00'
		),
		expense: buildCategoryBarItems(
			selectedCategories.filter((category) => category.metric === 'expense'),
			selectedSummary?.expense ?? '0.00'
		)
	});
	let trendModel = $derived(
			report && selectedCurrency
			? {
					currency: selectedCurrency,
					points: report.monthly.filter((point) => point.currency === selectedCurrency),
					series: summaryMetrics.map((metric) => ({ metric: metric.key, label: metric.label }))
				}
			: null
	);

	onMount(() => {
		void loadReport(period);
	});

	async function loadReport(nextPeriod: ReportPeriod) {
		const currentRequest = ++requestVersion;
		period = nextPeriod;
		loading = true;
		periodError = null;
		comparisonLoad = null;
		comparisonRetrying = false;
		budgetRetrying = false;
		selectedCurrency = null;
		showTrendData = false;

		const result = await getFinancialReportComparison(nextPeriod);
		if (currentRequest !== requestVersion) return;

		comparisonLoad = result;
		selectedCurrency = chooseCurrency(result);
		loading = false;
	}

	async function retryPreviousReport() {
		if (!comparisonLoad || comparisonRetrying) return;

		const currentRequest = requestVersion;
		comparisonRetrying = true;
		const result = await getFinancialReport(comparisonLoad.previousPeriod);
		if (currentRequest === requestVersion && comparisonLoad) {
			comparisonLoad = { ...comparisonLoad, previous: result };
		}
		comparisonRetrying = false;
	}

	async function retryBudget() {
		if (!comparisonLoad || budgetRetrying) return;

		const currentRequest = requestVersion;
		budgetRetrying = true;
		const result = await getBudgetProgress(comparisonLoad.currentPeriod, true);
		if (currentRequest === requestVersion && comparisonLoad) {
			comparisonLoad = { ...comparisonLoad, budget: result };
		}
		budgetRetrying = false;
	}

	function chooseCurrency(result: FinancialReportComparisonLoad): Currency | null {
		const financialCurrencies = result.current.data
			? result.previous.data
			? buildFinancialReportComparison(
					result.current.data,
					result.previous.data,
					{ current: result.currentPeriod, previous: result.previousPeriod }
				).currencies.map((currency) => currency.currency)
			: buildUnavailableFinancialReportComparison(result.current.data, {
					current: result.currentPeriod,
					previous: result.previousPeriod
				}).currencies.map((currency) => currency.currency)
			: [];

		const budgetCurrencies = result.budget.data?.map((item) => item.currency) ?? [];
		const options = Array.from(new Set([...financialCurrencies, ...budgetCurrencies]));

		return options.includes('PEN') ? 'PEN' : options[0] ?? null;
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
			periodError = result.error ?? 'Ingresa un rango de fechas válido.';
			return;
		}

		selectedPreset = 'custom';
		void loadReport(result.data);
	}

	function formatPeriodDate(value: string) {
		return new Intl.DateTimeFormat('es-PE', {
			day: 'numeric',
			month: 'long',
			year: 'numeric',
			timeZone: 'UTC'
		}).format(new Date(`${value}T00:00:00Z`));
	}
</script>

<svelte:head>
	<title>Reportes | CashPT</title>
</svelte:head>

<main class="reports-page">
	<header class="page-heading">
		<div>
			<p class="eyebrow">Análisis financiero</p>
			<h1>Reportes</h1>
			<p class="muted-text">Consulta ingresos, gastos y resultado neto sin mezclar monedas ni transferencias.</p>
		</div>
	</header>

	<section class="report-panel report-filters" aria-labelledby="report-filters-title">
		<div class="section-heading">
			<h2 id="report-filters-title">Período</h2>
			<p class="muted-text">Elige un período predefinido o indica fechas inclusivas.</p>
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
		{#if comparisonLoad}
			<p class="report-effective-period">
				Comparado con: <strong>{formatPeriodDate(comparisonLoad.previousPeriod.startDate)} — {formatPeriodDate(comparisonLoad.previousPeriod.endDate)}</strong>
			</p>
		{/if}
	</section>

	{#if loading}
		<p class="page-state report-state" aria-live="polite">Cargando reporte…</p>
	{:else if currentError}
		<div class="state-block report-state-block">
			<p class="error-message" role="alert">{currentError}</p>
			<button class="secondary-button" type="button" onclick={() => void loadReport(period)}>Reintentar</button>
		</div>
	{:else if availableCurrencies.length === 0}
		<p class="empty-state report-empty-state">No hay movimientos en el período seleccionado.</p>
	{:else}
		<div class="report-analysis-toolbar">
			<CurrencySelector id="report-currency" options={availableCurrencies} bind:value={selectedCurrency} />
		</div>

		{#if selectedCurrency && selectedComparison}
			<section class="currency-report" aria-labelledby={`currency-report-${selectedCurrency}`}>
				<div class="currency-report-heading">
					<div>
						<p class="eyebrow">Moneda seleccionada</p>
						<h2 id={`currency-report-${selectedCurrency}`}>{selectedCurrency}</h2>
					</div>
					<p class="muted-text">Los importes se muestran únicamente en {selectedCurrency}.</p>
				</div>

				<div class="report-summary-grid" aria-label={`Totales en ${selectedCurrency}`}>
					{#each summaryMetrics as metric}
						<MetricComparisonCard
							currency={selectedCurrency}
							metric={metric.key}
							label={metric.label}
							comparison={selectedComparison.metrics[metric.key]}
						/>
					{/each}
				</div>

				{#if comparisonError}
					<div class="report-partial-error" role="status">
						<p>No se pudo cargar el período de comparación. Se muestran los datos actuales sin referencia.</p>
						<button class="secondary-button compact-button" type="button" onclick={() => void retryPreviousReport()} disabled={comparisonRetrying}>
							{comparisonRetrying ? 'Reintentando…' : 'Reintentar comparación'}
						</button>
					</div>
				{/if}

				<div class="report-detail-grid">
					<section class="report-panel" aria-label={`Categorías en ${selectedCurrency}`}>
						<CategoryBarList
							currency={selectedCurrency}
							title="Ingresos por categoría"
							description="Desglose completo ordenado por importe."
							items={categoryItems.income}
						/>
						<CategoryBarList
							currency={selectedCurrency}
							title="Gastos por categoría"
							description="Desglose completo ordenado por importe."
							items={categoryItems.expense}
						/>
					</section>

					<section class="report-panel" aria-label={`Evolución mensual en ${selectedCurrency}`}>
						{#if trendModel}
							<TrendChart
								id={`report-trend-${selectedCurrency}`}
								title="Evolución mensual"
								model={trendModel}
							/>
							<TrendDataTable
								id={`report-trend-data-${selectedCurrency}`}
								currency={selectedCurrency}
								points={trendModel.points}
								bind:open={showTrendData}
							/>
						{/if}
					</section>
				</div>
			</section>
		{/if}

		{#if selectedCurrency}
			<section class="report-panel report-budget-panel" aria-label={`Presupuesto del período en ${selectedCurrency}`}>
				{#if budgetError}
					<div class="state-block">
						<p class="error-message" role="alert">No se pudo cargar el presupuesto del período.</p>
						<button class="secondary-button" type="button" onclick={() => void retryBudget()} disabled={budgetRetrying}>
							{budgetRetrying ? 'Reintentando…' : 'Reintentar presupuesto'}
						</button>
					</div>
				{:else if comparisonLoad?.budget.data}
					<BudgetProgressList
						currency={selectedCurrency}
						title="Presupuesto del período"
						description="Límite proporcional a los días incluidos, comparado con el gasto confirmado."
						items={selectedBudgetItems}
						emptyLabel="No hay presupuestos para esta moneda en el período."
					/>
				{:else}
					<p class="empty-state">No hay datos presupuestarios para mostrar.</p>
				{/if}
			</section>
		{/if}
	{/if}
</main>
