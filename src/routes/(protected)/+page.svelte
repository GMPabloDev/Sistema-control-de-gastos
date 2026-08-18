<script lang="ts">
	import { onMount } from 'svelte';
	import CurrencySelector from '$lib/components/reports/CurrencySelector.svelte';
	import CategoryBarList from '$lib/components/reports/CategoryBarList.svelte';
	import MetricComparisonCard from '$lib/components/reports/MetricComparisonCard.svelte';
	import TrendChart from '$lib/components/reports/TrendChart.svelte';
	import TrendDataTable from '$lib/components/reports/TrendDataTable.svelte';
	import {
		createAccount,
		deleteAccount,
		listAccounts,
		setAccountArchived,
		updateAccount
	} from '$lib/accounts/account-service';
	import {
		accountTypes,
		currencies,
		type Account,
		type AccountInput,
		type Currency
	} from '$lib/accounts/types';
	import {
		getDashboardReports,
		getFinancialReport,
		type DashboardReportLoad
	} from '$lib/reports/report-service';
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

	let accounts = $state<Account[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<AccountInput>(createEmptyForm());
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let deleteDialog = $state<HTMLDialogElement | null>(null);
	let accountPendingDelete = $state<Account | null>(null);
	let form = $state<AccountInput>(createEmptyForm());
	let dashboardLoad = $state<DashboardReportLoad | null>(null);
	let dashboardLoading = $state(true);
	let dashboardRetryingComparison = $state(false);
	let dashboardRetryingTrend = $state(false);
	let dashboardCurrency = $state<Currency | null>(null);
	let dashboardShowTrendData = $state(false);
	let dashboardRequestVersion = 0;
	const summaryMetrics: { key: ReportMetric; label: string }[] = [
		{ key: 'income', label: 'Ingresos' },
		{ key: 'expense', label: 'Gastos' },
		{ key: 'net', label: 'Resultado neto' }
	];

	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));
	let archivedAccounts = $derived(accounts.filter((account) => account.is_archived));
	let dashboardCurrentReport = $derived(dashboardLoad?.current.data ?? null);
	let dashboardCurrentError = $derived(dashboardLoad?.current.error ?? null);
	let dashboardComparisonError = $derived(dashboardLoad?.previous.error ?? null);
	let dashboardTrendError = $derived(dashboardLoad?.trend.error ?? null);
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
			return inComparison || inTrend;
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
		void loadAccounts();
		void loadDashboard();
	});

	async function loadAccounts() {
		loading = true;
		loadError = null;

		const result = await listAccounts();
		if (result.error) {
			loadError = result.error;
			accounts = [];
		} else {
			accounts = result.data ?? [];
		}

		loading = false;
	}

	async function loadDashboard() {
		const currentRequest = ++dashboardRequestVersion;
		dashboardLoading = true;
		dashboardLoad = null;
		dashboardCurrency = null;
		dashboardShowTrendData = false;

		const result = await getDashboardReports();
		if (currentRequest !== dashboardRequestVersion) return;

		dashboardLoad = result;
		dashboardCurrency = chooseDashboardCurrency(result);
		dashboardLoading = false;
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
				result.trend.data?.monthly.some((point) => point.currency === currency)
		);

		return options.includes('PEN') ? 'PEN' : options[0] ?? null;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting) return;

		submitting = true;
		formError = null;

		const result = await createAccount(form);
		if (result.error) {
			formError = result.error;
		} else if (result.data) {
			accounts = [...accounts, result.data].sort(compareAccounts);
			form = createEmptyForm();
		}

		submitting = false;
	}

	function startEditing(account: Account) {
		clearMutationError();
		editingId = account.id;
		editingError = null;
		editingForm.name = account.name;
		editingForm.type = account.type;
		editingForm.currency = account.currency;
		editingForm.openingBalance = account.opening_balance;
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, accountId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = accountId;
		editingError = null;
		clearMutationError();

		const result = await updateAccount(accountId, editingForm);
		if (result.error) {
			editingError = result.error;
		} else if (result.data) {
			replaceAccount(result.data);
			editingId = null;
		}

		mutatingId = null;
	}

	async function handleArchive(account: Account) {
		if (mutatingId !== null) return;

		mutatingId = account.id;
		clearMutationError();
		const result = await setAccountArchived(account.id, !account.is_archived);
		if (result.error) {
			setMutationError(account.id, result.error);
		} else if (result.data) {
			replaceAccount(result.data);
		}

		mutatingId = null;
	}

	function openDeleteDialog(account: Account) {
		if (mutatingId !== null || deleteDialog?.open) return;

		accountPendingDelete = account;
		deleteDialog?.showModal();
	}

	function closeDeleteDialog() {
		deleteDialog?.close();
	}

	function handleDeleteDialogClose() {
		accountPendingDelete = null;
	}

	function handleDeleteDialogClick(event: MouseEvent) {
		if (event.target === event.currentTarget) closeDeleteDialog();
	}

	async function confirmDelete() {
		const account = accountPendingDelete;
		if (!account || mutatingId !== null) return;

		closeDeleteDialog();
		mutatingId = account.id;
		clearMutationError();
		const result = await deleteAccount(account.id);
		if (result.error) {
			setMutationError(account.id, result.error);
		} else {
			accounts = accounts.filter((item) => item.id !== account.id);
			if (editingId === account.id) editingId = null;
		}

		mutatingId = null;
	}

	function replaceAccount(updatedAccount: Account) {
		accounts = accounts.map((account) =>
			account.id === updatedAccount.id ? updatedAccount : account
		).sort(compareAccounts);
	}

	function setMutationError(accountId: number, error: string) {
		mutationErrorId = accountId;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(): AccountInput {
		return {
			name: '',
			type: 'cash',
			currency: 'PEN',
			openingBalance: '0.00'
		};
	}

	function compareAccounts(left: Account, right: Account) {
		if (left.is_archived !== right.is_archived) return left.is_archived ? 1 : -1;
		return left.name.localeCompare(right.name);
	}

	function hasFinancialHistory(account: Account) {
		return account.movement_count + account.transfer_count > 0;
	}

	function hasPaymentChannels(account: Account) {
		return account.payment_channel_count > 0;
	}

	function formatBalance(value: string) {
		const [whole, decimals = ''] = value.split('.');
		return `${whole}.${decimals.padEnd(2, '0')}`;
	}

	function handleCurrencyChange(event: Event) {
		form.currency = (event.currentTarget as HTMLSelectElement).value as Currency;
	}

	function handleEditingCurrencyChange(event: Event) {
		editingForm.currency = (event.currentTarget as HTMLSelectElement).value as Currency;
	}
</script>

{#snippet accountCard(account: Account)}
	<li
		class="account-card"
		class:account-card-editing={editingId === account.id}
		class:is-archived={account.is_archived}
	>
		{#if editingId === account.id}
			<form class="account-edit-form" onsubmit={(event) => handleUpdate(event, account.id)}>
				<div class="account-edit-heading">
					<strong>Editar cuenta</strong>
					<span>{account.name}</span>
				</div>

				<div class="form-field">
					<label for={`edit-name-${account.id}`}>Nombre</label>
					<input id={`edit-name-${account.id}`} bind:value={editingForm.name} autocomplete="off" />
				</div>

				<div class="form-grid">
					<div class="form-field">
						<label for={`edit-type-${account.id}`}>Tipo</label>
						<select id={`edit-type-${account.id}`} bind:value={editingForm.type} disabled={hasPaymentChannels(account) || mutatingId !== null}>
							{#each accountTypes as type}
								<option value={type}>{type === 'cash' ? 'Efectivo' : 'Banco'}</option>
							{/each}
						</select>
					</div>

					<div class="form-field">
						<label for={`edit-currency-${account.id}`}>Moneda</label>
						<select
							id={`edit-currency-${account.id}`}
							value={editingForm.currency}
							onchange={handleEditingCurrencyChange}
							disabled={hasFinancialHistory(account)}
						>
							{#each currencies as currency}
								<option value={currency}>{currency}</option>
							{/each}
						</select>
					</div>
				</div>

				<div class="form-field">
					<label for={`edit-balance-${account.id}`}>Saldo inicial</label>
					<input
						id={`edit-balance-${account.id}`}
						bind:value={editingForm.openingBalance}
						inputmode="decimal"
						autocomplete="off"
						disabled={hasFinancialHistory(account)}
					/>
				</div>

				{#if hasFinancialHistory(account)}
					<p class="account-protection-note">Esta cuenta tiene historial financiero. La moneda y el saldo inicial están protegidos.</p>
				{/if}
				{#if hasPaymentChannels(account)}
					<p class="account-protection-note">Tiene {account.payment_channel_count} canal{account.payment_channel_count === 1 ? '' : 'es'} de pago. El tipo y la eliminación están protegidos.</p>
				{/if}

				{#if editingError}
					<p class="inline-error" role="alert">{editingError}</p>
				{/if}

				<div class="account-actions">
					<button class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>
						{mutatingId === account.id ? 'Guardando…' : 'Guardar cambios'}
					</button>
					<button class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>
						Cancelar
					</button>
				</div>
			</form>
		{:else}
			<div class="account-card-content">
				<div class="account-identity">
					<strong>{account.name}</strong>
					<div class="account-labels">
						<span class:account-type-bank={account.type === 'bank'} class="account-type-badge">
							<span class="account-type-icon" aria-hidden="true">{account.type === 'cash' ? 'E' : 'B'}</span>
							{account.type === 'cash' ? 'Efectivo' : 'Banco'}
						</span>
						{#if hasFinancialHistory(account)}
							<span class="account-status-badge"><span aria-hidden="true">●</span> Con historial</span>
						{/if}
						{#if hasPaymentChannels(account)}
							<span class="account-status-badge"><span aria-hidden="true">●</span> {account.payment_channel_count} canal{account.payment_channel_count === 1 ? '' : 'es'}</span>
						{/if}
					</div>
				</div>
				<div class="account-balance">
					<strong>{account.currency} {formatBalance(account.current_balance)}</strong>
					<span class="account-type">Inicial: {formatBalance(account.opening_balance)}</span>
				</div>
			</div>

			<div class="account-actions">
				<button class="secondary-button compact-button" type="button" onclick={() => startEditing(account)} disabled={mutatingId !== null}>
					Editar
				</button>
				<button class="secondary-button compact-button" type="button" onclick={() => void handleArchive(account)} disabled={mutatingId !== null}>
					{account.is_archived ? 'Reactivar' : 'Archivar'}
				</button>
				{#if !hasFinancialHistory(account) && !hasPaymentChannels(account)}
					<button class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(account)} disabled={mutatingId !== null}>
						Eliminar
					</button>
				{/if}
			</div>

			{#if mutationErrorId === account.id && mutationError}
				<p class="inline-error" role="alert">{mutationError}</p>
			{/if}
		{/if}
	</li>
{/snippet}

<dialog
	bind:this={deleteDialog}
	class="delete-dialog"
	aria-labelledby="delete-dialog-title"
	aria-describedby="delete-dialog-description"
	onclick={handleDeleteDialogClick}
	onclose={handleDeleteDialogClose}
>
	<form method="dialog" class="delete-dialog-content">
		<div>
			<p class="eyebrow">Confirmar eliminación</p>
			<h2 id="delete-dialog-title">¿Eliminar esta cuenta?</h2>
			<p id="delete-dialog-description" class="muted-text">
				La cuenta <strong>{accountPendingDelete?.name}</strong> se eliminará permanentemente.
			</p>
		</div>

		<div class="delete-dialog-actions">
			<button class="secondary-button" value="cancel">Cancelar</button>
			<button class="danger-button" type="button" onclick={() => void confirmDelete()} disabled={mutatingId !== null}>
				{mutatingId === accountPendingDelete?.id ? 'Eliminando…' : 'Eliminar cuenta'}
			</button>
		</div>
	</form>
</dialog>

<svelte:head>
	<title>Cuentas | CashPT</title>
</svelte:head>

<main class="accounts-page">
	<section class="accounts-panel monthly-summary-panel dashboard-panel" aria-labelledby="dashboard-title">
		<div class="section-heading summary-heading">
			<div>
				<p class="eyebrow">Dashboard financiero</p>
				<h2 id="dashboard-title">Resumen del mes actual</h2>
				<p class="muted-text">Ingresos, gastos y resultado neto desde el primer día del mes hasta hoy.</p>
			</div>
			<a class="secondary-button compact-button" href="/reports">Ver reportes</a>
		</div>

		{#if dashboardLoading}
			<p class="page-state" aria-live="polite">Cargando dashboard…</p>
		{:else if dashboardCurrentError}
			<div class="state-block">
				<p class="error-message" role="alert">{dashboardCurrentError}</p>
				<button class="secondary-button" type="button" onclick={() => void loadDashboard()}>Reintentar dashboard</button>
			</div>
		{:else}
			{#if dashboardCurrencies.length === 0}
				<p class="empty-state">No hay movimientos para mostrar en el dashboard.</p>
			{:else}
				<div class="dashboard-toolbar">
					<CurrencySelector
						id="dashboard-currency"
						options={dashboardCurrencies}
						bind:value={dashboardCurrency}
					/>
				</div>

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

	<div class="accounts-content">
		<section class="accounts-panel" aria-labelledby="create-account-title">
			<div class="section-heading">
				<h2 id="create-account-title">Nueva cuenta</h2>
				<p class="muted-text">El saldo inicial debe ser mayor o igual a cero.</p>
			</div>

			<form class="account-form" onsubmit={handleCreate}>
				<div class="form-field">
					<label for="account-name">Nombre</label>
					<input id="account-name" bind:value={form.name} autocomplete="off" />
				</div>

				<div class="form-grid">
					<div class="form-field">
						<label for="account-type">Tipo</label>
						<select id="account-type" bind:value={form.type}>
							{#each accountTypes as type}
								<option value={type}>{type === 'cash' ? 'Efectivo' : 'Banco'}</option>
							{/each}
						</select>
					</div>

					<div class="form-field">
						<label for="account-currency">Moneda</label>
						<select id="account-currency" value={form.currency} onchange={handleCurrencyChange}>
							{#each currencies as currency}
								<option value={currency}>{currency}</option>
							{/each}
						</select>
					</div>
				</div>

				<div class="form-field">
					<label for="opening-balance">Saldo inicial</label>
					<input
						id="opening-balance"
						bind:value={form.openingBalance}
						inputmode="decimal"
						placeholder="0.00"
						autocomplete="off"
					/>
				</div>

				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<button class="primary-button" type="submit" disabled={submitting}>
						{submitting ? 'Creando cuenta…' : 'Crear cuenta'}
					</button>
				</div>
			</form>
		</section>

		<section class="accounts-panel" aria-labelledby="accounts-title">
			<div class="section-heading">
				<h2 id="accounts-title">Cuentas</h2>
				<p class="muted-text">El saldo vigente incluye los movimientos confirmados y respeta la moneda de cada cuenta.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando cuentas…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<button class="secondary-button" type="button" onclick={() => void loadAccounts()}>
						Reintentar
					</button>
				</div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-accounts-title">
						<div class="group-heading">
							<h3 id="active-accounts-title">Activas</h3>
							<span>{activeAccounts.length}</span>
						</div>

						{#if activeAccounts.length === 0}
							<p class="empty-state">Todavía no tenés cuentas activas.</p>
						{:else}
							<ul class="account-list">
								{#each activeAccounts as account (account.id)}
									{@render accountCard(account)}
								{/each}
							</ul>
						{/if}
					</section>

					<section class="account-group" aria-labelledby="archived-accounts-title">
						<div class="group-heading">
							<h3 id="archived-accounts-title">Archivadas</h3>
							<span>{archivedAccounts.length}</span>
						</div>

						{#if archivedAccounts.length === 0}
							<p class="empty-state">No tenés cuentas archivadas.</p>
						{:else}
							<ul class="account-list">
								{#each archivedAccounts as account (account.id)}
									{@render accountCard(account)}
								{/each}
							</ul>
						{/if}
					</section>
				</div>
			{/if}
		</section>
	</div>
</main>
