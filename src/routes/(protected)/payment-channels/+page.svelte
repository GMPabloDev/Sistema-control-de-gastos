<script lang="ts">
	import { onMount } from 'svelte';
	import { listAccounts } from '$lib/accounts/account-service';
	import type { Account } from '$lib/accounts/types';
	import {
		createPaymentChannel,
		deletePaymentChannel,
		listPaymentChannels,
		setPaymentChannelArchived,
		updatePaymentChannel
	} from '$lib/payment-channels/payment-channel-service';
	import {
		paymentChannelTypes,
		type PaymentChannel,
		type PaymentChannelInput,
		type PaymentChannelType
	} from '$lib/payment-channels/types';

	let accounts = $state<Account[]>([]);
	let paymentChannels = $state<PaymentChannel[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<PaymentChannelInput>(createEmptyForm());
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let deleteDialog = $state<HTMLDialogElement | null>(null);
	let channelPendingDelete = $state<PaymentChannel | null>(null);
	let form = $state<PaymentChannelInput>(createEmptyForm());

	let activePaymentChannels = $derived(paymentChannels.filter((channel) => !channel.is_archived));
	let archivedPaymentChannels = $derived(paymentChannels.filter((channel) => channel.is_archived));
	let activeBankAccounts = $derived(
		accounts.filter((account) => account.type === 'bank' && !account.is_archived)
	);

	onMount(() => {
		void loadData();
	});

	async function loadData() {
		loading = true;
		loadError = null;

		const [channelResult, accountResult] = await Promise.all([listPaymentChannels(), listAccounts()]);
		if (channelResult.error || accountResult.error) {
			loadError = channelResult.error ?? accountResult.error;
			paymentChannels = [];
			accounts = [];
		} else {
			paymentChannels = channelResult.data ?? [];
			accounts = accountResult.data ?? [];
			setDefaultAccount(form);
		}

		loading = false;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting || mutatingId !== null) return;

		submitting = true;
		formError = null;

		const result = await createPaymentChannel(form);
		if (result.error) {
			formError = result.error;
		} else if (result.data) {
			paymentChannels = [...paymentChannels, result.data].sort(comparePaymentChannels);
			form = createEmptyForm();
			setDefaultAccount(form);
		}

		submitting = false;
	}

	function startEditing(channel: PaymentChannel) {
		clearMutationError();
		editingId = channel.id;
		editingError = null;
		editingForm.accountId = channel.account_id;
		editingForm.name = channel.name;
		editingForm.type = channel.type;
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, channelId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = channelId;
		editingError = null;
		clearMutationError();

		const result = await updatePaymentChannel(channelId, editingForm);
		if (result.error) {
			editingError = result.error;
		} else if (result.data) {
			replacePaymentChannel(result.data);
			editingId = null;
		}

		mutatingId = null;
	}

	async function handleArchive(channel: PaymentChannel) {
		if (mutatingId !== null) return;

		mutatingId = channel.id;
		clearMutationError();
		const result = await setPaymentChannelArchived(channel.id, !channel.is_archived);
		if (result.error) {
			setMutationError(channel.id, result.error);
		} else if (result.data) {
			replacePaymentChannel(result.data);
		}

		mutatingId = null;
	}

	function openDeleteDialog(channel: PaymentChannel) {
		if (mutatingId !== null || deleteDialog?.open) return;

		channelPendingDelete = channel;
		deleteDialog?.showModal();
	}

	function closeDeleteDialog() {
		deleteDialog?.close();
	}

	function handleDeleteDialogClose() {
		channelPendingDelete = null;
	}

	function handleDeleteDialogClick(event: MouseEvent) {
		if (event.target === event.currentTarget) closeDeleteDialog();
	}

	async function confirmDelete() {
		const channel = channelPendingDelete;
		if (!channel || mutatingId !== null) return;

		closeDeleteDialog();
		mutatingId = channel.id;
		clearMutationError();
		const result = await deletePaymentChannel(channel.id);
		if (result.error) {
			setMutationError(channel.id, result.error);
		} else {
			paymentChannels = paymentChannels.filter((item) => item.id !== channel.id);
			if (editingId === channel.id) editingId = null;
		}

		mutatingId = null;
	}

	function replacePaymentChannel(updatedChannel: PaymentChannel) {
		paymentChannels = paymentChannels
			.map((channel) => (channel.id === updatedChannel.id ? updatedChannel : channel))
			.sort(comparePaymentChannels);
	}

	function setMutationError(channelId: number, error: string) {
		mutationErrorId = channelId;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(): PaymentChannelInput {
		return { accountId: 0, name: '', type: 'debit_card' };
	}

	function setDefaultAccount(input: PaymentChannelInput) {
		if (input.accountId === 0) input.accountId = activeBankAccounts[0]?.id ?? 0;
	}

	function comparePaymentChannels(left: PaymentChannel, right: PaymentChannel) {
		if (left.is_archived !== right.is_archived) return left.is_archived ? 1 : -1;
		return left.name.localeCompare(right.name);
	}

	function getAccount(accountId: number) {
		return accounts.find((account) => account.id === accountId);
	}

	function getAccountLabel(accountId: number) {
		return getAccount(accountId)?.name ?? 'Cuenta no disponible';
	}

	function getSelectableAccounts(channel: PaymentChannel) {
		const currentAccount = getAccount(channel.account_id);
		if (!currentAccount || !currentAccount.is_archived) return activeBankAccounts;
		return [...activeBankAccounts, currentAccount].sort((left, right) => left.name.localeCompare(right.name));
	}

	function channelTypeLabel(type: PaymentChannelType) {
		if (type === 'debit_card') return 'Tarjeta de débito';
		if (type === 'yape') return 'Yape';
		if (type === 'plin') return 'Plin';
		return 'Otro';
	}

	function handleCreateAccountChange(event: Event) {
		form.accountId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function handleEditingAccountChange(event: Event) {
		editingForm.accountId = Number((event.currentTarget as HTMLSelectElement).value);
	}
</script>

<svelte:head>
	<title>Canales de pago | CashPT</title>
</svelte:head>

<main class="payment-channels-page">
	<div class="payment-channels-content">
		<section class="accounts-panel" aria-labelledby="create-payment-channel-title">
			<div class="section-heading">
				<h2 id="create-payment-channel-title">Nuevo canal de pago</h2>
				<p class="muted-text">Vinculá tarjetas de débito, Yape o Plin a una cuenta bancaria activa.</p>
			</div>

			<form class="account-form" onsubmit={handleCreate}>
				<div class="form-field">
					<label for="payment-channel-name">Nombre</label>
					<input id="payment-channel-name" bind:value={form.name} autocomplete="off" />
				</div>

				<div class="form-field">
					<label for="payment-channel-type">Tipo</label>
					<select id="payment-channel-type" bind:value={form.type} disabled={submitting || mutatingId !== null}>
						{#each paymentChannelTypes as type}
							<option value={type}>{channelTypeLabel(type)}</option>
						{/each}
					</select>
				</div>

				<div class="form-field">
					<label for="payment-channel-account">Cuenta bancaria</label>
					<select
						id="payment-channel-account"
						value={form.accountId || ''}
						onchange={handleCreateAccountChange}
						disabled={activeBankAccounts.length === 0 || submitting || mutatingId !== null}
					>
						<option value="">Seleccioná una cuenta</option>
						{#each activeBankAccounts as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}</option>
						{/each}
					</select>
				</div>

				{#if activeBankAccounts.length === 0}
					<p class="inline-error" role="alert">Necesitás una cuenta bancaria activa para crear un canal de pago.</p>
				{/if}
				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<button class="primary-button" type="submit" disabled={submitting || mutatingId !== null || form.accountId === 0}>
						{submitting ? 'Creando canal…' : 'Crear canal de pago'}
					</button>
				</div>
			</form>
		</section>

		<section class="accounts-panel" aria-labelledby="payment-channels-title">
			<div class="section-heading">
				<h2 id="payment-channels-title">Canales de pago</h2>
				<p class="muted-text">Los canales archivados se conservan para identificar el historial.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando canales de pago…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<button class="secondary-button" type="button" onclick={() => void loadData()}>Reintentar</button>
				</div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-payment-channels-title">
						<div class="group-heading">
							<h3 id="active-payment-channels-title">Activos</h3>
							<span>{activePaymentChannels.length}</span>
						</div>

						{#if activePaymentChannels.length === 0}
							<p class="empty-state">Todavía no tenés canales de pago activos.</p>
						{:else}
							<ul class="account-list">
								{#each activePaymentChannels as channel (channel.id)}
									{@render paymentChannelCard(channel)}
								{/each}
							</ul>
						{/if}
					</section>

					<section class="account-group" aria-labelledby="archived-payment-channels-title">
						<div class="group-heading">
							<h3 id="archived-payment-channels-title">Archivados</h3>
							<span>{archivedPaymentChannels.length}</span>
						</div>

						{#if archivedPaymentChannels.length === 0}
							<p class="empty-state">No tenés canales de pago archivados.</p>
						{:else}
							<ul class="account-list">
								{#each archivedPaymentChannels as channel (channel.id)}
									{@render paymentChannelCard(channel)}
								{/each}
							</ul>
						{/if}
					</section>
				</div>
			{/if}
		</section>
	</div>
</main>

{#snippet paymentChannelCard(channel: PaymentChannel)}
	<li class="account-card" class:account-card-editing={editingId === channel.id} class:is-archived={channel.is_archived}>
		{#if editingId === channel.id}
			<form class="account-edit-form" onsubmit={(event) => handleUpdate(event, channel.id)}>
				<div class="account-edit-heading">
					<strong>Editar canal de pago</strong>
					<span>{channel.name}</span>
				</div>

				<div class="form-field">
					<label for={`edit-payment-channel-name-${channel.id}`}>Nombre</label>
					<input id={`edit-payment-channel-name-${channel.id}`} bind:value={editingForm.name} autocomplete="off" />
				</div>

				<div class="form-field">
					<label for={`edit-payment-channel-type-${channel.id}`}>Tipo</label>
					<select id={`edit-payment-channel-type-${channel.id}`} bind:value={editingForm.type} disabled={mutatingId !== null}>
						{#each paymentChannelTypes as type}
							<option value={type}>{channelTypeLabel(type)}</option>
						{/each}
					</select>
				</div>

				<div class="form-field">
					<label for={`edit-payment-channel-account-${channel.id}`}>Cuenta bancaria</label>
					<select
						id={`edit-payment-channel-account-${channel.id}`}
						value={editingForm.accountId}
						onchange={handleEditingAccountChange}
						disabled={channel.movement_count > 0 || mutatingId !== null}
					>
						{#each getSelectableAccounts(channel) as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}{account.is_archived ? ' · Archivada' : ''}</option>
						{/each}
					</select>
				</div>

				{#if channel.movement_count > 0}
					<p class="account-protection-note">Tiene {channel.movement_count} movimiento{channel.movement_count === 1 ? '' : 's'}. La cuenta y la eliminación están protegidas.</p>
				{/if}
				{#if editingError}
					<p class="inline-error" role="alert">{editingError}</p>
				{/if}

				<div class="account-actions">
					<button class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>
						{mutatingId === channel.id ? 'Guardando…' : 'Guardar cambios'}
					</button>
					<button class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>Cancelar</button>
				</div>
			</form>
		{:else}
			<div class="account-card-content">
				<div class="account-identity">
					<strong>{channel.name}</strong>
					<div class="account-labels">
						<span class="account-type-badge">{channelTypeLabel(channel.type)}</span>
						{#if channel.is_archived}
							<span class="account-status-badge"><span aria-hidden="true">●</span> Archivado</span>
						{/if}
					</div>
				</div>
			</div>

			<div class="payment-channel-account">Cuenta: {getAccountLabel(channel.account_id)}</div>
			{#if channel.movement_count > 0}
				<p class="account-protection-note">Tiene {channel.movement_count} movimiento{channel.movement_count === 1 ? '' : 's'}. La cuenta y la eliminación están protegidas.</p>
			{/if}

			<div class="account-actions">
				<button class="secondary-button compact-button" type="button" onclick={() => startEditing(channel)} disabled={mutatingId !== null}>Editar</button>
				<button class="secondary-button compact-button" type="button" onclick={() => void handleArchive(channel)} disabled={mutatingId !== null}>
					{channel.is_archived ? 'Reactivar' : 'Archivar'}
				</button>
				{#if channel.movement_count === 0}
					<button class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(channel)} disabled={mutatingId !== null}>Eliminar</button>
				{/if}
			</div>

			{#if mutationErrorId === channel.id && mutationError}
				<p class="inline-error" role="alert">{mutationError}</p>
			{/if}
		{/if}
	</li>
{/snippet}

<dialog
	bind:this={deleteDialog}
	class="delete-dialog"
	aria-labelledby="delete-payment-channel-dialog-title"
	aria-describedby="delete-payment-channel-dialog-description"
	onclick={handleDeleteDialogClick}
	onclose={handleDeleteDialogClose}
>
	<form method="dialog" class="delete-dialog-content">
		<div>
			<p class="eyebrow">Confirmar eliminación</p>
			<h2 id="delete-payment-channel-dialog-title">¿Eliminar este canal de pago?</h2>
			<p id="delete-payment-channel-dialog-description" class="muted-text">
				El canal <strong>{channelPendingDelete?.name}</strong> se eliminará permanentemente.
			</p>
		</div>

		<div class="delete-dialog-actions">
			<button class="secondary-button" value="cancel">Cancelar</button>
			<button class="danger-button" type="button" onclick={() => void confirmDelete()} disabled={mutatingId !== null}>
				{mutatingId === channelPendingDelete?.id ? 'Eliminando…' : 'Eliminar canal'}
			</button>
		</div>
	</form>
</dialog>
