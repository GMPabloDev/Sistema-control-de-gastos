<script lang="ts">
	import { onMount } from 'svelte';
	import ConfirmDialog from '$lib/components/operations/ConfirmDialog.svelte';
	import Button from '$lib/components/ui/Button.svelte';
	import Surface from '$lib/components/ui/Surface.svelte';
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
	let deleteDialogOpen = $state(false);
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
		if (mutatingId !== null || deleteDialogOpen) return;

		channelPendingDelete = channel;
		deleteDialogOpen = true;
	}

	function closeDeleteDialog() {
		deleteDialogOpen = false;
	}

	function handleDeleteDialogClose() {
		channelPendingDelete = null;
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


<main class="payment-channels-page catalog-page" aria-labelledby="payment-channels-page-title">
	<header class="page-heading catalog-page-heading">
		<div>
			<p class="eyebrow">Catálogo operativo</p>
			<h1 id="payment-channels-page-title">Canales de pago</h1>
			<p class="muted-text">Vincula instrumentos de pago a tus cuentas bancarias activas.</p>
		</div>
	</header>

	<div class="catalog-summary" aria-label="Resumen de canales de pago">
		<div class="catalog-summary-item">
			<span>Activos</span>
			<strong>{activePaymentChannels.length}</strong>
		</div>
		<div class="catalog-summary-item">
			<span>Archivados</span>
			<strong>{archivedPaymentChannels.length}</strong>
		</div>
	</div>

	<div class="payment-channels-content">
		<Surface as="section" class="accounts-panel catalog-create-panel" aria-labelledby="create-payment-channel-title">
			<div class="section-heading">
				<h2 id="create-payment-channel-title">Nuevo canal de pago</h2>
				<p class="muted-text">Vincula tarjetas de débito, Yape o Plin a una cuenta bancaria activa.</p>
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
						<option value="">Selecciona una cuenta</option>
						{#each activeBankAccounts as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}</option>
						{/each}
					</select>
				</div>

				{#if activeBankAccounts.length === 0}
					<p class="inline-error" role="alert">Necesitas una cuenta bancaria activa para crear un canal de pago.</p>
				{/if}
				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<Button icon="add" class="primary-button" type="submit" disabled={submitting || mutatingId !== null || form.accountId === 0}>
						{submitting ? 'Creando canal…' : 'Crear canal de pago'}
					</Button>
				</div>
			</form>
		</Surface>

		<Surface as="section" class="accounts-panel catalog-list-panel" aria-labelledby="payment-channels-title">
			<div class="section-heading">
				<h2 id="payment-channels-title">Tus canales de pago</h2>
				<p class="muted-text">Los canales archivados se conservan para identificar el historial.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando canales de pago…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<Button icon="refresh" variant="secondary" class="secondary-button" type="button" onclick={() => void loadData()}>Reintentar</Button>
				</div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-payment-channels-title">
						<div class="group-heading">
							<h3 id="active-payment-channels-title">Activos</h3>
							<span aria-label={`${activePaymentChannels.length} canales activos`}>{activePaymentChannels.length}</span>
						</div>

						{#if activePaymentChannels.length === 0}
							<p class="empty-state">Todavía no tienes canales de pago activos.</p>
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
							<span aria-label={`${archivedPaymentChannels.length} canales archivados`}>{archivedPaymentChannels.length}</span>
						</div>

						{#if archivedPaymentChannels.length === 0}
							<p class="empty-state">No tienes canales de pago archivados.</p>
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
		</Surface>
	</div>
</main>

{#snippet paymentChannelCard(channel: PaymentChannel)}
	<li class="account-card" class:account-card-editing={editingId === channel.id} class:is-archived={channel.is_archived}>
		{#if editingId === channel.id}
			<form class="account-edit-form" aria-label={`Editar canal de pago ${channel.name}`} onsubmit={(event) => handleUpdate(event, channel.id)}>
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
						disabled={channel.movement_count > 0 || channel.subscription_count > 0 || mutatingId !== null}
					>
						{#each getSelectableAccounts(channel) as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}{account.is_archived ? ' · Archivada' : ''}</option>
						{/each}
					</select>
				</div>

				{#if channel.movement_count > 0}
					<p class="account-protection-note">Tienes {channel.movement_count} movimiento{channel.movement_count === 1 ? '' : 's'}. La cuenta y la eliminación están protegidas.</p>
				{/if}
				{#if channel.subscription_count > 0}
					<p class="account-protection-note">Tienes {channel.subscription_count} suscripción{channel.subscription_count === 1 ? '' : 'es'} vinculada{channel.subscription_count === 1 ? '' : 's'}. La cuenta y la eliminación están protegidas.</p>
				{/if}
				{#if editingError}
					<p class="inline-error" role="alert">{editingError}</p>
				{/if}

				<div class="account-actions" aria-label={`Acciones para ${channel.name}`}>
					<Button icon="save" class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>
						{mutatingId === channel.id ? 'Guardando…' : 'Guardar cambios'}
					</Button>
					<Button icon="close" variant="secondary" class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>Cancelar</Button>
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
						{#if channel.movement_count > 0}
							<span class="account-status-badge">{channel.movement_count} movimiento{channel.movement_count === 1 ? '' : 's'}</span>
						{/if}
						{#if channel.subscription_count > 0}
							<span class="account-status-badge">{channel.subscription_count} suscripción{channel.subscription_count === 1 ? '' : 'es'}</span>
						{/if}
					</div>
				</div>
			</div>

			<div class="payment-channel-account">Cuenta: {getAccountLabel(channel.account_id)}</div>
			{#if channel.movement_count > 0}
				<p class="account-protection-note">Tienes {channel.movement_count} movimiento{channel.movement_count === 1 ? '' : 's'}. La cuenta y la eliminación están protegidas.</p>
			{/if}
			{#if channel.subscription_count > 0}
				<p class="account-protection-note">Tienes {channel.subscription_count} suscripción{channel.subscription_count === 1 ? '' : 'es'} vinculada{channel.subscription_count === 1 ? '' : 's'}. La cuenta y la eliminación están protegidas.</p>
			{/if}

			<div class="account-actions" aria-label={`Acciones para ${channel.name}`}>
				<Button icon="edit" variant="secondary" class="secondary-button compact-button" type="button" onclick={() => startEditing(channel)} disabled={mutatingId !== null}>Editar</Button>
				<Button icon={channel.is_archived ? 'refresh' : 'archive'} variant="secondary" class="secondary-button compact-button" type="button" onclick={() => void handleArchive(channel)} disabled={mutatingId !== null || channel.active_subscription_count > 0}>
					{channel.is_archived ? 'Reactivar' : 'Archivar'}
				</Button>
				{#if channel.movement_count === 0 && channel.subscription_count === 0}
					<Button icon="trash" variant="secondary" class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(channel)} disabled={mutatingId !== null}>Eliminar</Button>
				{/if}
			</div>

			{#if mutationErrorId === channel.id && mutationError}
				<p class="inline-error" role="alert">{mutationError}</p>
			{/if}
		{/if}
	</li>
{/snippet}

<ConfirmDialog
	bind:open={deleteDialogOpen}
	title="¿Eliminar este canal de pago?"
	description={`El canal ${channelPendingDelete?.name ?? ''} se eliminará permanentemente.`}
	confirmLabel="Eliminar canal"
	confirming={mutatingId === channelPendingDelete?.id}
	onconfirm={() => void confirmDelete()}
	onclose={handleDeleteDialogClose}
/>
