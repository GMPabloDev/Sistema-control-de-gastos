<script lang="ts">
	import { onMount } from 'svelte';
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
	import { getReportPeriod } from '$lib/reports/report-period';
	import { getFinancialReport } from '$lib/reports/report-service';
	import type { FinancialReport, ReportMetric } from '$lib/reports/types';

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
	let summaryReport = $state<FinancialReport | null>(null);
	let summaryLoading = $state(true);
	let summaryError = $state<string | null>(null);
	const summaryMetrics: { key: ReportMetric; label: string }[] = [
		{ key: 'income', label: 'Ingresos' },
		{ key: 'expense', label: 'Gastos' },
		{ key: 'net', label: 'Resultado neto' }
	];

	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));
	let archivedAccounts = $derived(accounts.filter((account) => account.is_archived));

	onMount(() => {
		void loadAccounts();
		void loadMonthlySummary();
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

	async function loadMonthlySummary() {
		summaryLoading = true;
		summaryError = null;
		summaryReport = null;

		const result = await getFinancialReport(getReportPeriod('current-month'));
		if (result.error) {
			summaryError = result.error;
		} else {
			summaryReport = result.data;
		}

		summaryLoading = false;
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

	function formatSummaryAmount(currency: string, metric: ReportMetric, value: string) {
		const isNegative = value.startsWith('-');
		const isZero = /^-?0\.00$/.test(value);
		const sign = metric === 'net' && !isZero ? (isNegative ? '−' : '+') : '';
		const normalized = isNegative ? value.slice(1) : value;
		const [whole, decimals = ''] = normalized.split('.');
		return `${sign} ${currency} ${whole}.${decimals.padEnd(2, '0')}`.trim();
	}

	function isNegative(value: string) {
		return value.startsWith('-');
	}

	function formatCurrentMonth() {
		return new Intl.DateTimeFormat('es-AR', { month: 'long' }).format(new Date());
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
	<section class="accounts-panel monthly-summary-panel" aria-labelledby="monthly-summary-title">
		<div class="section-heading summary-heading">
			<div>
				<h2 id="monthly-summary-title">Resumen de {formatCurrentMonth()}</h2>
				<p class="muted-text">Ingresos, gastos y resultado neto desde el primer día del mes hasta hoy.</p>
			</div>
			<a class="secondary-button compact-button" href="/reports">Ver reportes</a>
		</div>

		{#if summaryLoading}
			<p class="page-state" aria-live="polite">Cargando resumen…</p>
		{:else if summaryError}
			<div class="state-block">
				<p class="error-message" role="alert">{summaryError}</p>
				<button class="secondary-button" type="button" onclick={() => void loadMonthlySummary()}>Reintentar</button>
			</div>
		{:else if !summaryReport || summaryReport.summaries.length === 0}
			<p class="empty-state">No hay movimientos en el mes actual.</p>
		{:else}
			<div class="report-summary-grid" aria-label="Resumen mensual por moneda">
				{#each summaryReport.summaries as summary}
					<div class="monthly-summary-currency" aria-labelledby={`monthly-summary-${summary.currency}`}>
						<h3 id={`monthly-summary-${summary.currency}`}>{summary.currency}</h3>
						<div class="report-summary-grid monthly-summary-metrics">
							{#each summaryMetrics as metric}
								<article class={`report-metric-card report-metric-${metric.key}`}>
									<h4>{metric.label}</h4>
									<strong class:report-negative={metric.key === 'net' && isNegative(summary[metric.key])}>
										{formatSummaryAmount(summary.currency, metric.key, summary[metric.key])}
									</strong>
								</article>
							{/each}
						</div>
					</div>
				{/each}
			</div>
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
