<script lang="ts">
	import { onMount } from 'svelte';
	import { listAccounts } from '$lib/accounts/account-service';
	import type { Account } from '$lib/accounts/types';
	import {
		createTransfer,
		deleteTransfer,
		listTransfers,
		updateTransfer
	} from '$lib/transfers/transfer-service';
	import type { Transfer, TransferInput } from '$lib/transfers/types';

	const todayIso = getTodayIso();

	let accounts = $state<Account[]>([]);
	let transfers = $state<Transfer[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<TransferInput>(createEmptyForm());
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let deleteDialog = $state<HTMLDialogElement | null>(null);
	let transferPendingDelete = $state<Transfer | null>(null);
	let form = $state<TransferInput>(createEmptyForm());

	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));

	onMount(() => {
		void loadData();
	});

	async function loadData() {
		loading = true;
		loadError = null;

		const error = await refreshData();
		if (error) {
			loadError = error;
			transfers = [];
			accounts = [];
		}

		loading = false;
	}

	async function refreshData(): Promise<string | null> {
		const [transferResult, accountResult] = await Promise.all([listTransfers(), listAccounts()]);
		const error = transferResult.error ?? accountResult.error;
		if (error) return error;

		transfers = transferResult.data ?? [];
		accounts = accountResult.data ?? [];
		return null;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting || mutatingId !== null) return;

		submitting = true;
		formError = null;

		const result = await createTransfer(form);
		if (result.error) {
			formError = result.error;
		} else {
			form = createEmptyForm();
			const refreshError = await refreshData();
			if (refreshError) formError = refreshError;
		}

		submitting = false;
	}

	function startEditing(transfer: Transfer) {
		clearMutationError();
		editingId = transfer.id;
		editingError = null;
		editingForm.sourceAccountId = transfer.source_account_id;
		editingForm.destinationAccountId = transfer.destination_account_id;
		editingForm.amount = transfer.amount;
		editingForm.occurredOn = transfer.occurred_on;
		editingForm.description = transfer.description ?? '';
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, transferId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = transferId;
		editingError = null;
		clearMutationError();

		const result = await updateTransfer(transferId, editingForm);
		if (result.error) {
			editingError = result.error;
		} else {
			editingId = null;
			const refreshError = await refreshData();
			if (refreshError) setMutationError(transferId, refreshError);
		}

		mutatingId = null;
	}

	function openDeleteDialog(transfer: Transfer) {
		if (mutatingId !== null || deleteDialog?.open) return;

		transferPendingDelete = transfer;
		deleteDialog?.showModal();
	}

	function closeDeleteDialog() {
		deleteDialog?.close();
	}

	function handleDeleteDialogClose() {
		transferPendingDelete = null;
	}

	function handleDeleteDialogClick(event: MouseEvent) {
		if (event.target === event.currentTarget) closeDeleteDialog();
	}

	async function confirmDelete() {
		const transfer = transferPendingDelete;
		if (!transfer || mutatingId !== null) return;

		closeDeleteDialog();
		mutatingId = transfer.id;
		clearMutationError();

		const result = await deleteTransfer(transfer.id);
		if (result.error) {
			setMutationError(transfer.id, result.error);
		} else {
			const refreshError = await refreshData();
			if (refreshError) setMutationError(transfer.id, refreshError);
		}

		mutatingId = null;
	}

	function setMutationError(transferId: number, error: string) {
		mutationErrorId = transferId;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(): TransferInput {
		return {
			sourceAccountId: 0,
			destinationAccountId: 0,
			amount: '',
			occurredOn: todayIso,
			description: ''
		};
	}

	function getAccount(accountId: number) {
		return accounts.find((account) => account.id === accountId);
	}

	function getSelectableSourceAccounts(transfer: Transfer | null = null) {
		const selectableAccounts = [...activeAccounts];
		const currentSource = transfer ? getAccount(transfer.source_account_id) : null;

		if (currentSource?.is_archived) selectableAccounts.push(currentSource);
		return uniqueAccounts(selectableAccounts).sort(compareAccounts);
	}

	function getSelectableDestinationAccounts(sourceAccountId: number, transfer: Transfer | null = null) {
		const sourceAccount = getAccount(sourceAccountId);
		if (!sourceAccount) return [];

		const selectableAccounts = activeAccounts.filter(
			(account) => account.id !== sourceAccountId && account.currency === sourceAccount.currency
		);
		const currentDestination = transfer ? getAccount(transfer.destination_account_id) : null;

		if (
			currentDestination?.is_archived &&
			currentDestination.currency === sourceAccount.currency &&
			currentDestination.id !== sourceAccountId
		) {
			selectableAccounts.push(currentDestination);
		}

		return uniqueAccounts(selectableAccounts).sort(compareAccounts);
	}

	function uniqueAccounts(accountList: Account[]) {
		return accountList.filter(
		(account, index, allAccounts) => allAccounts.findIndex((item) => item.id === account.id) === index
		);
	}

	function compareAccounts(left: Account, right: Account) {
		return left.name.localeCompare(right.name);
	}

	function handleCreateSourceChange(event: Event) {
		form.sourceAccountId = Number((event.currentTarget as HTMLSelectElement).value);
		form.destinationAccountId = getSelectableDestinationAccounts(form.sourceAccountId)[0]?.id ?? 0;
	}

	function handleCreateDestinationChange(event: Event) {
		form.destinationAccountId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function handleEditingSourceChange(event: Event, transfer: Transfer) {
		editingForm.sourceAccountId = Number((event.currentTarget as HTMLSelectElement).value);
		const destinations = getSelectableDestinationAccounts(editingForm.sourceAccountId, transfer);
		if (!destinations.some((account) => account.id === editingForm.destinationAccountId)) {
			editingForm.destinationAccountId = destinations[0]?.id ?? 0;
		}
	}

	function handleEditingDestinationChange(event: Event) {
		editingForm.destinationAccountId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function formatAmount(value: string) {
		const [whole, decimals = ''] = value.split('.');
		return `${whole}.${decimals.padEnd(2, '0')}`;
	}

	function formatTransferAmount(transfer: Transfer) {
		const currency = getAccount(transfer.source_account_id)?.currency ?? '';
		return `${currency} ${formatAmount(transfer.amount)}`;
	}

	function getAccountLabel(accountId: number) {
		const account = getAccount(accountId);
		if (!account) return 'Cuenta no disponible';
		return `${account.name}${account.is_archived ? ' · Archivada' : ''}`;
	}

	function formatTransferDate(value: string) {
		const [year, month, day] = value.split('-');
		const monthNames = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
		return `${Number(day)} ${monthNames[Number(month) - 1]} ${year}`;
	}

	function hasCreateDestination() {
		return getSelectableDestinationAccounts(form.sourceAccountId).length > 0;
	}

	function hasEditingDestination(transfer: Transfer) {
		return getSelectableDestinationAccounts(editingForm.sourceAccountId, transfer).some(
			(account) => account.id === editingForm.destinationAccountId
		);
	}

	function getTodayIso() {
		const today = new Date();
		const year = today.getFullYear();
		const month = String(today.getMonth() + 1).padStart(2, '0');
		const day = String(today.getDate()).padStart(2, '0');
		return `${year}-${month}-${day}`;
	}
</script>

<svelte:head>
	<title>Transferencias | CashPT</title>
</svelte:head>

<main class="transfers-page">
	<header class="page-heading">
		<div>
			<p class="eyebrow">Movimiento entre cuentas</p>
			<h1>Transferencias</h1>
			<p class="muted-text">Mové fondos entre cuentas de la misma moneda sin crear ingresos ni gastos.</p>
		</div>
	</header>

	<div class="transfers-content">
		<section class="accounts-panel" aria-labelledby="create-transfer-title">
			<div class="section-heading">
				<h2 id="create-transfer-title">Nueva transferencia</h2>
				<p class="muted-text">Solo podés usar cuentas activas de la misma moneda.</p>
			</div>

			<form class="transfer-form" onsubmit={handleCreate}>
				<div class="form-field">
					<label for="transfer-source">Cuenta de origen</label>
					<select
						id="transfer-source"
						value={form.sourceAccountId || ''}
						onchange={handleCreateSourceChange}
						disabled={activeAccounts.length === 0 || submitting || mutatingId !== null}
					>
						<option value="">Seleccioná una cuenta</option>
						{#each activeAccounts as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}</option>
						{/each}
					</select>
				</div>

				<div class="form-field">
					<label for="transfer-destination">Cuenta de destino</label>
					<select
						id="transfer-destination"
						value={form.destinationAccountId || ''}
						onchange={handleCreateDestinationChange}
						disabled={!hasCreateDestination() || submitting || mutatingId !== null}
					>
						<option value="">Seleccioná una cuenta</option>
						{#each getSelectableDestinationAccounts(form.sourceAccountId) as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}</option>
						{/each}
					</select>
				</div>

				<div class="form-field">
					<label for="transfer-amount">Importe</label>
					<input id="transfer-amount" bind:value={form.amount} inputmode="decimal" placeholder="0.00" autocomplete="off" disabled={submitting || mutatingId !== null} />
				</div>

				<div class="form-field">
					<label for="transfer-date">Fecha</label>
					<input id="transfer-date" type="date" bind:value={form.occurredOn} max={todayIso} disabled={submitting || mutatingId !== null} />
				</div>

				<div class="form-field">
					<label for="transfer-description">Descripción <span class="optional-label">(opcional)</span></label>
					<textarea id="transfer-description" bind:value={form.description} rows="3" disabled={submitting || mutatingId !== null}></textarea>
				</div>

				{#if activeAccounts.length < 2}
					<p class="inline-error" role="alert">Necesitás al menos dos cuentas activas para transferir fondos.</p>
				{:else if form.sourceAccountId && !hasCreateDestination()}
					<p class="inline-error" role="alert">No hay otra cuenta activa con la misma moneda para usar como destino.</p>
				{/if}
				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<button
						class="primary-button"
						type="submit"
						disabled={submitting || mutatingId !== null || !form.sourceAccountId || !form.destinationAccountId || !hasCreateDestination()}
					>
						{submitting ? 'Guardando…' : 'Registrar transferencia'}
					</button>
				</div>
			</form>
		</section>

		<section class="accounts-panel" aria-labelledby="transfers-list-title">
			<div class="section-heading">
				<h2 id="transfers-list-title">Historial</h2>
				<p class="muted-text">Las transferencias más recientes aparecen primero.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando transferencias…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<button class="secondary-button" type="button" onclick={() => void loadData()}>Reintentar</button>
				</div>
			{:else if transfers.length === 0}
				<p class="empty-state">Todavía no tenés transferencias registradas.</p>
			{:else}
				<ul class="transfer-list">
					{#each transfers as transfer (transfer.id)}
						<li class="transfer-card" class:transfer-card-editing={editingId === transfer.id}>
							{#if editingId === transfer.id}
								<form class="transfer-edit-form" onsubmit={(event) => handleUpdate(event, transfer.id)}>
									<div class="form-field">
										<label for={`edit-transfer-source-${transfer.id}`}>Cuenta de origen</label>
										<select
											id={`edit-transfer-source-${transfer.id}`}
											value={editingForm.sourceAccountId}
											onchange={(event) => handleEditingSourceChange(event, transfer)}
											disabled={mutatingId !== null}
										>
											{#each getSelectableSourceAccounts(transfer) as account (account.id)}
												<option value={account.id}>{account.name} · {account.currency}{account.is_archived ? ' · Archivada' : ''}</option>
											{/each}
										</select>
									</div>

									<div class="form-field">
										<label for={`edit-transfer-destination-${transfer.id}`}>Cuenta de destino</label>
										<select
											id={`edit-transfer-destination-${transfer.id}`}
											value={editingForm.destinationAccountId}
											onchange={handleEditingDestinationChange}
											disabled={!hasEditingDestination(transfer) || mutatingId !== null}
										>
											{#each getSelectableDestinationAccounts(editingForm.sourceAccountId, transfer) as account (account.id)}
												<option value={account.id}>{account.name} · {account.currency}{account.is_archived ? ' · Archivada' : ''}</option>
											{/each}
										</select>
									</div>

									<div class="form-grid">
										<div class="form-field">
											<label for={`edit-transfer-amount-${transfer.id}`}>Importe</label>
											<input id={`edit-transfer-amount-${transfer.id}`} bind:value={editingForm.amount} inputmode="decimal" autocomplete="off" disabled={mutatingId !== null} />
										</div>

										<div class="form-field">
											<label for={`edit-transfer-date-${transfer.id}`}>Fecha</label>
											<input id={`edit-transfer-date-${transfer.id}`} type="date" bind:value={editingForm.occurredOn} max={todayIso} disabled={mutatingId !== null} />
										</div>
									</div>

									<div class="form-field">
										<label for={`edit-transfer-description-${transfer.id}`}>Descripción <span class="optional-label">(opcional)</span></label>
										<textarea id={`edit-transfer-description-${transfer.id}`} bind:value={editingForm.description} rows="3" disabled={mutatingId !== null}></textarea>
									</div>

									{#if !hasEditingDestination(transfer)}
										<p class="inline-error" role="alert">Seleccioná una cuenta de destino válida y compatible.</p>
									{/if}
									{#if editingError}
										<p class="inline-error" role="alert">{editingError}</p>
									{/if}

									<div class="account-actions">
										<button class="primary-button compact-button" type="submit" disabled={mutatingId !== null || !editingForm.sourceAccountId || !editingForm.destinationAccountId || !hasEditingDestination(transfer)}>
											{mutatingId === transfer.id ? 'Guardando…' : 'Guardar cambios'}
										</button>
										<button class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>Cancelar</button>
									</div>
								</form>
							{:else}
								<div class="transfer-card-header">
									<div class="transfer-route">
										<span class="transfer-kind-badge"><span aria-hidden="true">↔</span> Transferencia</span>
										<strong>
											{getAccountLabel(transfer.source_account_id)}
											<span class="transfer-arrow" aria-hidden="true">→</span>
											{getAccountLabel(transfer.destination_account_id)}
										</strong>
									</div>
									<span class="transfer-amount">{formatTransferAmount(transfer)}</span>
								</div>

								<div class="transfer-details">
									<time class="transfer-date" datetime={transfer.occurred_on}>{formatTransferDate(transfer.occurred_on)}</time>
									{#if transfer.description}
										<p class="transfer-description">{transfer.description}</p>
									{/if}
								</div>

								<div class="account-actions">
									<button class="secondary-button compact-button" type="button" onclick={() => startEditing(transfer)} disabled={mutatingId !== null}>Editar</button>
									<button class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(transfer)} disabled={mutatingId !== null}>Eliminar</button>
								</div>

								{#if mutationErrorId === transfer.id && mutationError}
									<p class="inline-error" role="alert">{mutationError}</p>
								{/if}
							{/if}
						</li>
					{/each}
				</ul>
			{/if}
		</section>
	</div>
</main>

<dialog
	bind:this={deleteDialog}
	class="delete-dialog"
	aria-labelledby="delete-transfer-dialog-title"
	aria-describedby="delete-transfer-dialog-description"
	onclick={handleDeleteDialogClick}
	onclose={handleDeleteDialogClose}
>
	<form method="dialog" class="delete-dialog-content">
		<div>
			<p class="eyebrow">Confirmar eliminación</p>
			<h2 id="delete-transfer-dialog-title">¿Eliminar esta transferencia?</h2>
			<p id="delete-transfer-dialog-description" class="muted-text">
				La transferencia de <strong>{transferPendingDelete ? formatTransferAmount(transferPendingDelete) : ''}</strong> se eliminará permanentemente.
			</p>
		</div>

		<div class="delete-dialog-actions">
			<button class="secondary-button" value="cancel">Cancelar</button>
			<button class="danger-button" type="button" onclick={() => void confirmDelete()} disabled={mutatingId !== null}>
				{mutatingId === transferPendingDelete?.id ? 'Eliminando…' : 'Eliminar transferencia'}
			</button>
		</div>
	</form>
</dialog>
