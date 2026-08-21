<script lang="ts">
	import { onMount } from 'svelte';
	import ConfirmDialog from '$lib/components/operations/ConfirmDialog.svelte';
	import Button from '$lib/components/ui/Button.svelte';
	import Surface from '$lib/components/ui/Surface.svelte';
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
	let deleteDialogOpen = $state(false);
	let accountPendingDelete = $state<Account | null>(null);
	let form = $state<AccountInput>(createEmptyForm());

	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));
	let archivedAccounts = $derived(accounts.filter((account) => account.is_archived));

	onMount(() => {
		void loadAccounts();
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
		if (mutatingId !== null || deleteDialogOpen) return;

		accountPendingDelete = account;
		deleteDialogOpen = true;
	}

	function closeDeleteDialog() {
		deleteDialogOpen = false;
	}

	function handleDeleteDialogClose() {
		accountPendingDelete = null;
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
		return account.movement_count + account.transfer_count + account.subscription_count > 0;
	}

	function hasPaymentChannels(account: Account) {
		return account.payment_channel_count > 0;
	}

	function hasActiveSubscriptions(account: Account) {
		return account.active_subscription_count > 0;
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
			<form class="account-edit-form" aria-label={`Editar cuenta ${account.name}`} onsubmit={(event) => handleUpdate(event, account.id)}>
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
						<select id={`edit-type-${account.id}`} bind:value={editingForm.type} disabled={hasPaymentChannels(account) || account.subscription_count > 0 || mutatingId !== null}>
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
				{#if account.subscription_count > 0}
					<p class="account-protection-note">Tiene {account.subscription_count} suscripción{account.subscription_count === 1 ? '' : 'es'} vinculada{account.subscription_count === 1 ? '' : 's'}. La relación financiera y la eliminación están protegidas.</p>
				{/if}

				{#if editingError}
					<p class="inline-error" role="alert">{editingError}</p>
				{/if}

				<div class="account-actions" aria-label={`Acciones para ${account.name}`}>
					<Button icon="save" class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>
						{mutatingId === account.id ? 'Guardando…' : 'Guardar cambios'}
					</Button>
					<Button icon="close" variant="secondary" class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>
						Cancelar
					</Button>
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
						{#if account.subscription_count > 0}
							<span class="account-status-badge"><span aria-hidden="true">●</span> {account.subscription_count} suscripción{account.subscription_count === 1 ? '' : 'es'}</span>
						{/if}
					</div>
				</div>
				<div class="account-balance">
					<span class="account-balance-label">Saldo vigente</span>
					<strong>{account.currency} {formatBalance(account.current_balance)}</strong>
					<span class="account-type">Saldo inicial: {formatBalance(account.opening_balance)}</span>
				</div>
			</div>

			<div class="account-actions" aria-label={`Acciones para ${account.name}`}>
				<Button icon="edit" variant="secondary" class="secondary-button compact-button" type="button" onclick={() => startEditing(account)} disabled={mutatingId !== null}>
					Editar
				</Button>
					<Button icon={account.is_archived ? 'refresh' : 'archive'} variant="secondary" class="secondary-button compact-button" type="button" onclick={() => void handleArchive(account)} disabled={mutatingId !== null || hasActiveSubscriptions(account)}>
					{account.is_archived ? 'Reactivar' : 'Archivar'}
				</Button>
				{#if !hasFinancialHistory(account) && !hasPaymentChannels(account) && account.subscription_count === 0}
					<Button icon="trash" variant="secondary" class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(account)} disabled={mutatingId !== null}>
						Eliminar
					</Button>
				{/if}
			</div>

			{#if mutationErrorId === account.id && mutationError}
				<p class="inline-error" role="alert">{mutationError}</p>
			{/if}
		{/if}
	</li>
{/snippet}

<ConfirmDialog
	bind:open={deleteDialogOpen}
	title="¿Eliminar esta cuenta?"
	description={`La cuenta ${accountPendingDelete?.name ?? ''} se eliminará permanentemente.`}
	confirmLabel="Eliminar cuenta"
	confirming={mutatingId === accountPendingDelete?.id}
	onconfirm={() => void confirmDelete()}
	onclose={handleDeleteDialogClose}
/>

<svelte:head>
	<title>Cuentas | CashPT</title>
</svelte:head>

<main class="accounts-page accounts-management-page" aria-labelledby="accounts-page-title">
	<header class="accounts-header">
		<div class="accounts-header-copy">
			<p class="eyebrow">Gestión operativa</p>
			<h1 id="accounts-page-title">Cuentas</h1>
			<p class="muted-text">Administra tus cuentas y sus saldos sin mezclar esta tarea con el análisis financiero.</p>
		</div>
		<div class="accounts-header-actions">
			<a class="secondary-button" href="/">Volver al dashboard</a>
		</div>
	</header>

	<div class="accounts-summary" aria-label="Resumen de cuentas">
		<div class="accounts-summary-item">
			<span>Activas</span>
			<strong>{activeAccounts.length}</strong>
		</div>
		<div class="accounts-summary-item">
			<span>Archivadas</span>
			<strong>{archivedAccounts.length}</strong>
		</div>
	</div>

	<div class="accounts-content">
		<Surface as="section" class="accounts-panel accounts-create-panel" aria-labelledby="create-account-title">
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
					<Button icon="add" class="primary-button" type="submit" disabled={submitting}>
						{submitting ? 'Creando cuenta…' : 'Crear cuenta'}
					</Button>
				</div>
			</form>
		</Surface>

		<Surface as="section" class="accounts-panel accounts-list-panel" aria-labelledby="accounts-title">
			<div class="section-heading">
				<h2 id="accounts-title">Tus cuentas</h2>
				<p class="muted-text">El saldo vigente incluye los movimientos confirmados y respeta la moneda de cada cuenta.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando cuentas…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<Button icon="refresh" variant="secondary" class="secondary-button" type="button" onclick={() => void loadAccounts()}>Reintentar</Button>
				</div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-accounts-title">
						<div class="group-heading">
							<h3 id="active-accounts-title">Activas</h3>
							<span aria-label={`${activeAccounts.length} cuentas activas`}>{activeAccounts.length}</span>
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
							<span aria-label={`${archivedAccounts.length} cuentas archivadas`}>{archivedAccounts.length}</span>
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
		</Surface>
	</div>
</main>
