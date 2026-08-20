<script lang="ts">
	import { onMount } from 'svelte';
	import CurrencySelector from '$lib/components/reports/CurrencySelector.svelte';
	import CategoryBarList from '$lib/components/reports/CategoryBarList.svelte';
	import BudgetProgressList from '$lib/components/budgets/BudgetProgressList.svelte';
	import MetricComparisonCard from '$lib/components/reports/MetricComparisonCard.svelte';
	import TrendChart from '$lib/components/reports/TrendChart.svelte';
	import TrendDataTable from '$lib/components/reports/TrendDataTable.svelte';
	import UpcomingSubscriptionsList from '$lib/components/subscriptions/UpcomingSubscriptionsList.svelte';
	import { currencies, type Currency } from '$lib/accounts/types';
	import {
		getDashboardReports,
		getFinancialReport,
		type DashboardReportLoad
	} from '$lib/reports/report-service';
	import { getBudgetProgress } from '$lib/budgets/budget-service';
	import { getUpcomingSubscriptions } from '$lib/subscriptions/subscription-service';
	import type { UpcomingSubscription } from '$lib/subscriptions/types';
	import {
		buildCategoryBarItems,
		buildFinancialReportComparison,
		buildUnavailableFinancialReportComparison
	} from '$lib/reports/report-comparison';
	import type {
		CurrencyComparison,
		FinancialReportComparison,
		ReportMetric
	} from '$lib/reports/types';

	let dashboardLoad = $state<DashboardReportLoad | null>(null);
	let dashboardLoading = $state(true);
	let dashboardRetryingComparison = $state(false);
	let dashboardRetryingTrend = $state(false);
	let dashboardRetryingBudget = $state(false);
	let dashboardCurrency = $state<Currency | null>(null);
	let dashboardShowTrendData = $state(false);
	let dashboardRequestVersion = 0;
	let upcomingSubscriptions = $state<UpcomingSubscription[]>([]);
	let upcomingSubscriptionsLoading = $state(true);
	let upcomingSubscriptionsError = $state<string | null>(null);
	let upcomingSubscriptionsRequestVersion = 0;
	const summaryMetrics: { key: ReportMetric; label: string }[] = [
		{ key: 'income', label: 'Ingresos' },
		{ key: 'expense', label: 'Gastos' },
		{ key: 'net', label: 'Resultado neto' }
	];

	let dashboardCurrentReport = $derived(dashboardLoad?.current.data ?? null);
	let dashboardCurrentError = $derived(dashboardLoad?.current.error ?? null);
	let dashboardComparisonError = $derived(dashboardLoad?.previous.error ?? null);
	let dashboardTrendError = $derived(dashboardLoad?.trend.error ?? null);
	let dashboardBudgetError = $derived(dashboardLoad?.budget.error ?? null);
	let dashboardBudgetItems = $derived(
		dashboardLoad?.budget.data?.filter((item) => item.currency === dashboardCurrency) ?? []
	);
	let dashboardHasBudget = $derived((dashboardLoad?.budget.data?.length ?? 0) > 0);
	let dashboardComparison = $derived.by<FinancialReportComparison | null>(() => {
		const current = dashboardLoad?.current.data;
		if (!current || !dashboardLoad) return null;

		const periods = {
			current: dashboardLoad.currentPeriod,
			previous: dashboardLoad.previousPeriod
		};
		return dashboardLoad.previous.data
			? buildFinancialReportComparison(current, dashboardLoad.previous.data, periods)
			: buildUnavailableFinancialReportComparison(current, periods);
	});
	let dashboardCurrencies = $derived(
		currencies.filter((currency) => {
			const inComparison = dashboardComparison?.currencies.some((item) => item.currency === currency);
			const inTrend = dashboardLoad?.trend.data?.monthly.some((point) => point.currency === currency);
			const inBudget = dashboardLoad?.budget.data?.some((item) => item.currency === currency);
			return inComparison || inTrend || inBudget;
		})
	);
	let dashboardSelectedComparison = $derived<CurrencyComparison | null>(
		dashboardComparison?.currencies.find((item) => item.currency === dashboardCurrency) ?? null
	);
	let dashboardSelectedSummary = $derived(
		dashboardCurrentReport?.summaries.find((summary) => summary.currency === dashboardCurrency) ?? null
	);
	let dashboardCategories = $derived(
		dashboardCurrentReport?.categories.filter((category) => category.currency === dashboardCurrency) ?? []
	);
	let dashboardCategoryItems = $derived({
		income: buildCategoryBarItems(
			dashboardCategories.filter((category) => category.metric === 'income'),
			dashboardSelectedSummary?.income ?? '0.00',
		5
		),
		expense: buildCategoryBarItems(
			dashboardCategories.filter((category) => category.metric === 'expense'),
			dashboardSelectedSummary?.expense ?? '0.00',
		5
		)
	});
	let dashboardTrendModel = $derived(
		dashboardLoad?.trend.data && dashboardCurrency
			? {
					currency: dashboardCurrency,
					points: dashboardLoad.trend.data.monthly.filter(
						(point) => point.currency === dashboardCurrency
					),
					series: summaryMetrics.map((metric) => ({ metric: metric.key, label: metric.label }))
				}
			: null
	);

	onMount(() => {
		void loadDashboard();
		void loadUpcomingSubscriptions();
	});

	async function loadDashboard() {
		const currentRequest = ++dashboardRequestVersion;
		dashboardLoading = true;
		dashboardLoad = null;
		dashboardRetryingComparison = false;
		dashboardRetryingTrend = false;
		dashboardRetryingBudget = false;
		dashboardCurrency = null;
		dashboardShowTrendData = false;

		const result = await getDashboardReports();
		if (currentRequest !== dashboardRequestVersion) return;

		dashboardLoad = result;
		dashboardCurrency = chooseDashboardCurrency(result);
		dashboardLoading = false;
	}

	async function loadUpcomingSubscriptions() {
		const currentRequest = ++upcomingSubscriptionsRequestVersion;
		upcomingSubscriptionsLoading = true;
		upcomingSubscriptionsError = null;

		const result = await getUpcomingSubscriptions(30);
		if (currentRequest !== upcomingSubscriptionsRequestVersion) return;

		upcomingSubscriptions = result.data ?? [];
		upcomingSubscriptionsError = result.error;
		upcomingSubscriptionsLoading = false;
	}

	async function retryDashboardComparison() {
		if (!dashboardLoad || dashboardRetryingComparison) return;

		const currentRequest = dashboardRequestVersion;
		dashboardRetryingComparison = true;
		const result = await getFinancialReport(dashboardLoad.previousPeriod);
		if (currentRequest === dashboardRequestVersion && dashboardLoad) {
			dashboardLoad = { ...dashboardLoad, previous: result };
		}
		dashboardRetryingComparison = false;
	}

	async function retryDashboardTrend() {
		if (!dashboardLoad || dashboardRetryingTrend) return;

		const currentRequest = dashboardRequestVersion;
		dashboardRetryingTrend = true;
		const result = await getFinancialReport(dashboardLoad.trendPeriod);
		if (currentRequest === dashboardRequestVersion && dashboardLoad) {
			dashboardLoad = { ...dashboardLoad, trend: result };
		}
		dashboardRetryingTrend = false;
	}

	async function retryDashboardBudget() {
		if (!dashboardLoad || dashboardRetryingBudget) return;

		const currentRequest = dashboardRequestVersion;
		dashboardRetryingBudget = true;
		const result = await getBudgetProgress(dashboardLoad.currentPeriod, false);
		if (currentRequest === dashboardRequestVersion && dashboardLoad) {
			dashboardLoad = { ...dashboardLoad, budget: result };
		}
		dashboardRetryingBudget = false;
	}

	function chooseDashboardCurrency(result: DashboardReportLoad): Currency | null {
		const comparison = result.current.data
			? result.previous.data
			? buildFinancialReportComparison(result.current.data, result.previous.data, {
					current: result.currentPeriod,
					previous: result.previousPeriod
				}).currencies
			: buildUnavailableFinancialReportComparison(result.current.data, {
					current: result.currentPeriod,
					previous: result.previousPeriod
				}).currencies
			: [];
		const options = currencies.filter(
			(currency) => comparison.some((item) => item.currency === currency) ||
				result.trend.data?.monthly.some((point) => point.currency === currency) ||
				result.budget.data?.some((item) => item.currency === currency)
		);

		return options.includes('PEN') ? 'PEN' : options[0] ?? null;
	}

</script>

<svelte:head>
	<title>Inicio | CashPT</title>
</svelte:head>

<main class="accounts-page dashboard-page">
	<section class="accounts-panel monthly-summary-panel dashboard-panel" aria-labelledby="dashboard-title">
		<div class="section-heading summary-heading">
			<div>
				<p class="eyebrow">Dashboard financiero</p>
				<h2 id="dashboard-title">Resumen del mes actual</h2>
				<p class="muted-text">Ingresos, gastos y resultado neto desde el primer día del mes hasta hoy.</p>
			</div>
			<div class="dashboard-actions">
				<a class="secondary-button compact-button" href="/reports">Ver reportes</a>
				<a class="secondary-button compact-button" href="/accounts">Gestionar cuentas</a>
			</div>
		</div>

		{#if dashboardLoading}
			<p class="page-state" aria-live="polite">Cargando dashboard…</p>
		{:else if dashboardCurrentError}
			<div class="state-block">
				<p class="error-message" role="alert">{dashboardCurrentError}</p>
				<button class="secondary-button" type="button" onclick={() => void loadDashboard()}>Reintentar dashboard</button>
			</div>
		{:else}
			{#if dashboardCurrencies.length === 0 && !dashboardHasBudget && !dashboardBudgetError}
				<p class="empty-state">No hay movimientos para mostrar en el dashboard.</p>
			{:else}
				{#if dashboardCurrencies.length > 0}
					<div class="dashboard-toolbar">
						<CurrencySelector
							id="dashboard-currency"
							options={dashboardCurrencies}
							bind:value={dashboardCurrency}
						/>
					</div>
				{/if}

				{#if dashboardSelectedComparison && dashboardCurrency}
					<div class="report-summary-grid dashboard-summary-grid" aria-label={`Resumen mensual en ${dashboardCurrency}`}>
						{#each summaryMetrics as metric}
							<MetricComparisonCard
								currency={dashboardCurrency}
								metric={metric.key}
								label={metric.label}
								comparison={dashboardSelectedComparison.metrics[metric.key]}
							/>
						{/each}
					</div>

					{#if dashboardComparisonError}
						<div class="report-partial-error" role="status">
							<p>No se pudo cargar el período de comparación. Se muestran los datos actuales sin referencia.</p>
							<button class="secondary-button compact-button" type="button" onclick={() => void retryDashboardComparison()} disabled={dashboardRetryingComparison}>
								{dashboardRetryingComparison ? 'Reintentando…' : 'Reintentar comparación'}
							</button>
						</div>
					{/if}
				{/if}

				<section class="report-panel dashboard-budget-panel" aria-label={`Presupuesto mensual en ${dashboardCurrency ?? 'la moneda seleccionada'}`}>
					{#if dashboardBudgetError}
						<div class="state-block">
							<p class="error-message" role="alert">No se pudo cargar el presupuesto mensual.</p>
							<button class="secondary-button" type="button" onclick={() => void retryDashboardBudget()} disabled={dashboardRetryingBudget}>
								{dashboardRetryingBudget ? 'Reintentando…' : 'Reintentar presupuesto'}
							</button>
						</div>
					{:else if dashboardLoad?.budget.data && dashboardCurrency}
						<BudgetProgressList
							currency={dashboardCurrency}
							title="Presupuesto del mes"
							description="Límite mensual completo frente al gasto acumulado hasta hoy."
							items={dashboardBudgetItems}
							emptyLabel="No hay presupuestos para esta moneda este mes."
						/>
					{:else}
						<p class="empty-state">No hay presupuestos para mostrar.</p>
					{/if}
				</section>

				<div class="dashboard-detail-grid">
					{#if dashboardCurrency}
						<section class="report-panel" aria-label={`Principales categorías en ${dashboardCurrency}`}>
							<CategoryBarList
								currency={dashboardCurrency}
								title="Principales ingresos"
								description="Las cinco categorías con mayor ingreso del mes."
								items={dashboardCategoryItems.income}
								emptyLabel="Sin ingresos categorizados este mes."
							/>
							<CategoryBarList
								currency={dashboardCurrency}
								title="Principales gastos"
								description="Las cinco categorías con mayor gasto del mes."
								items={dashboardCategoryItems.expense}
								emptyLabel="Sin gastos categorizados este mes."
							/>
						</section>
					{/if}

					<section class="report-panel" aria-label="Tendencia anual del dashboard">
						{#if dashboardTrendError}
							<div class="state-block">
								<p class="error-message" role="alert">No se pudo cargar la tendencia anual.</p>
								<button class="secondary-button" type="button" onclick={() => void retryDashboardTrend()} disabled={dashboardRetryingTrend}>
									{dashboardRetryingTrend ? 'Reintentando…' : 'Reintentar tendencia'}
								</button>
							</div>
						{:else if dashboardTrendModel && dashboardCurrency}
							<TrendChart
								id={`dashboard-trend-${dashboardCurrency}`}
								title="Tendencia del año actual"
								model={dashboardTrendModel}
							/>
							<TrendDataTable
								id={`dashboard-trend-data-${dashboardCurrency}`}
								currency={dashboardCurrency}
								points={dashboardTrendModel.points}
								bind:open={dashboardShowTrendData}
							/>
						{:else}
							<p class="empty-state">No hay datos de tendencia para esta moneda.</p>
						{/if}
					</section>
				</div>
			{/if}
		{/if}
	</section>

	<UpcomingSubscriptionsList
		items={upcomingSubscriptions}
		loading={upcomingSubscriptionsLoading}
		error={upcomingSubscriptionsError}
		onRetry={() => void loadUpcomingSubscriptions()}
	/>
</main>
