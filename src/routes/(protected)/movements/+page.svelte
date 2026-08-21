<script lang="ts">
	import { onMount } from 'svelte';
	import ConfirmDialog from '$lib/components/operations/ConfirmDialog.svelte';
	import Button from '$lib/components/ui/Button.svelte';
	import AppIcon from '$lib/components/ui/AppIcon.svelte';
	import Surface from '$lib/components/ui/Surface.svelte';
	import { listAccounts } from '$lib/accounts/account-service';
	import type { Account } from '$lib/accounts/types';
	import { listCategories } from '$lib/categories/category-service';
	import type { Category } from '$lib/categories/types';
	import { listPaymentChannels } from '$lib/payment-channels/payment-channel-service';
	import type { PaymentChannel } from '$lib/payment-channels/types';
	import {
		createMovement,
		deleteMovement,
		listMovements,
		updateMovement
	} from '$lib/movements/movement-service';
	import {
		movementTypes,
		type Movement,
		type MovementInput,
		type MovementType
	} from '$lib/movements/types';

	const todayIso = getTodayIso();

	let accounts = $state<Account[]>([]);
	let categories = $state<Category[]>([]);
	let paymentChannels = $state<PaymentChannel[]>([]);
	let movements = $state<Movement[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<MovementInput>(createEmptyForm());
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let deleteDialogOpen = $state(false);
	let movementPendingDelete = $state<Movement | null>(null);
	let form = $state<MovementInput>(createEmptyForm());

	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));
	let activePaymentChannels = $derived(
		paymentChannels.filter((channel) => !channel.is_archived && isActiveBankAccount(channel.account_id))
	);

	onMount(() => {
		void loadData();
	});

	async function loadData() {
		loading = true;
		loadError = null;

		const [movementResult, accountResult, categoryResult, paymentChannelResult] = await Promise.all([
			listMovements(),
			listAccounts(),
			listCategories(),
			listPaymentChannels()
		]);
		if (movementResult.error || accountResult.error || categoryResult.error || paymentChannelResult.error) {
			loadError = movementResult.error ?? accountResult.error ?? categoryResult.error ?? paymentChannelResult.error;
			movements = [];
			accounts = [];
			categories = [];
			paymentChannels = [];
		} else {
			movements = movementResult.data ?? [];
			accounts = accountResult.data ?? [];
			categories = categoryResult.data ?? [];
			paymentChannels = paymentChannelResult.data ?? [];
			setDefaultCategory(form);
		}

		loading = false;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting || mutatingId !== null) return;

		submitting = true;
		formError = null;

		const result = await createMovement(form);
		if (result.error) {
			formError = result.error;
		} else if (result.data) {
			movements = [result.data, ...movements].sort(compareMovements);
			form = createEmptyForm();
			setDefaultCategory(form);
		}

		submitting = false;
	}

	function startEditing(movement: Movement) {
		clearMutationError();
		editingId = movement.id;
		editingError = null;
		editingForm.accountId = movement.account_id;
		editingForm.paymentChannelId = movement.payment_channel_id;
		editingForm.type = movement.type;
		editingForm.categoryId = movement.category_id;
		editingForm.amount = movement.amount;
		editingForm.occurredOn = movement.occurred_on;
		editingForm.description = movement.description ?? '';
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, movementId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = movementId;
		editingError = null;
		clearMutationError();

		const result = await updateMovement(movementId, editingForm);
		if (result.error) {
			editingError = result.error;
		} else if (result.data) {
			replaceMovement(result.data);
			editingId = null;
		}

		mutatingId = null;
	}

	function openDeleteDialog(movement: Movement) {
		if (mutatingId !== null || deleteDialogOpen) return;

		movementPendingDelete = movement;
		deleteDialogOpen = true;
	}

	function closeDeleteDialog() {
		deleteDialogOpen = false;
	}

	function handleDeleteDialogClose() {
		movementPendingDelete = null;
	}

	async function confirmDelete() {
		const movement = movementPendingDelete;
		if (!movement || mutatingId !== null) return;

		closeDeleteDialog();
		mutatingId = movement.id;
		clearMutationError();
		const result = await deleteMovement(movement.id);
		if (result.error) {
			setMutationError(movement.id, result.error);
		} else {
			movements = movements.filter((item) => item.id !== movement.id);
			if (editingId === movement.id) editingId = null;
		}

		mutatingId = null;
	}

	function replaceMovement(updatedMovement: Movement) {
		movements = movements.map((movement) =>
			movement.id === updatedMovement.id ? updatedMovement : movement
		).sort(compareMovements);
	}

	function setMutationError(movementId: number, error: string) {
		mutationErrorId = movementId;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(): MovementInput {
		return {
			accountId: 0,
			paymentChannelId: null,
			type: 'expense',
			categoryId: 0,
			amount: '',
			occurredOn: todayIso,
			description: ''
		};
	}

	function compareMovements(left: Movement, right: Movement) {
		const dateComparison = right.occurred_on.localeCompare(left.occurred_on);
		return dateComparison !== 0 ? dateComparison : right.id - left.id;
	}

	function getAccount(accountId: number) {
		return accounts.find((account) => account.id === accountId);
	}

	function getAccountLabel(accountId: number) {
		return getAccount(accountId)?.name ?? 'Cuenta no disponible';
	}

	function isActiveBankAccount(accountId: number) {
		const account = getAccount(accountId);
		return account?.type === 'bank' && !account.is_archived;
	}

	function getPaymentChannel(channelId: number | null) {
		return channelId === null ? undefined : paymentChannels.find((channel) => channel.id === channelId);
	}

	function getPaymentChannelLabel(channelId: number | null) {
		return getPaymentChannel(channelId)?.name ?? 'Sin canal de pago';
	}

	function getAccountCurrency(accountId: number) {
		return getAccount(accountId)?.currency ?? '';
	}

	function getCategory(categoryId: number) {
		return categories.find((category) => category.id === categoryId);
	}

	function getCategoryLabel(categoryId: number) {
		return getCategory(categoryId)?.name ?? 'Categoría no disponible';
	}

	function getActiveCategories(type: MovementType) {
		return categories.filter((category) => !category.is_archived && category.type === type);
	}

	function getSelectableCategories(movement: Movement | null, type: MovementType) {
		const activeCategories = getActiveCategories(type);
		const currentCategory = movement ? getCategory(movement.category_id) : null;

		if (currentCategory?.is_archived && currentCategory.type === type) {
			return [...activeCategories, currentCategory].sort((left, right) => left.name.localeCompare(right.name));
		}

		return activeCategories;
	}

	function setDefaultCategory(input: MovementInput) {
		input.categoryId = getActiveCategories(input.type)[0]?.id ?? 0;
	}

	function getSelectableAccounts(movement: Movement | null = null) {
		if (!movement || !movement.account_id || !getAccount(movement.account_id)?.is_archived) {
			return activeAccounts;
		}

		return [...activeAccounts, getAccount(movement.account_id)!];
	}

	function getSelectablePaymentChannels(movement: Movement | null = null) {
		const currentChannel = movement ? getPaymentChannel(movement.payment_channel_id) : undefined;
		if (!currentChannel || activePaymentChannels.some((channel) => channel.id === currentChannel.id)) {
			return activePaymentChannels;
		}

		return [...activePaymentChannels, currentChannel].sort((left, right) => left.name.localeCompare(right.name));
	}

	function handleCreateAccountChange(event: Event) {
		form.accountId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function handleEditingAccountChange(event: Event) {
		editingForm.accountId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function handleCreatePaymentChannelChange(event: Event) {
		const value = Number((event.currentTarget as HTMLSelectElement).value);
		form.paymentChannelId = value > 0 ? value : null;
		const channel = getPaymentChannel(form.paymentChannelId);
		if (channel) form.accountId = channel.account_id;
	}

	function handleEditingPaymentChannelChange(event: Event) {
		const value = Number((event.currentTarget as HTMLSelectElement).value);
		editingForm.paymentChannelId = value > 0 ? value : null;
		const channel = getPaymentChannel(editingForm.paymentChannelId);
		if (channel) editingForm.accountId = channel.account_id;
	}

	function handleCreateTypeChange(event: Event) {
		form.type = (event.currentTarget as HTMLSelectElement).value as MovementType;
		setDefaultCategory(form);
	}

	function handleEditingTypeChange(event: Event, movement: Movement) {
		editingForm.type = (event.currentTarget as HTMLSelectElement).value as MovementType;
		editingForm.categoryId = getSelectableCategories(movement, editingForm.type)[0]?.id ?? 0;
	}

	function handleCreateCategoryChange(event: Event) {
		form.categoryId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function handleEditingCategoryChange(event: Event) {
		editingForm.categoryId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function formatAmount(value: string) {
		const [whole, decimals = ''] = value.split('.');
		return `${whole}.${decimals.padEnd(2, '0')}`;
	}

	function formatMovementAmount(movement: Movement) {
		const sign = movement.type === 'income' ? '+' : '−';
		return `${sign} ${getAccountCurrency(movement.account_id)} ${formatAmount(movement.amount)}`;
	}

	function formatMovementDate(value: string) {
		const [year, month, day] = value.split('-');
		const monthNames = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
		return `${Number(day)} ${monthNames[Number(month) - 1]} ${year}`;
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
	<title>Movimientos | CashPT</title>
</svelte:head>

<main class="movements-page transaction-flow-page movement-flow-page" aria-labelledby="movements-page-title">
	<header class="page-heading movement-page-heading">
		<div>
			<p class="eyebrow">Registro financiero</p>
			<h1 id="movements-page-title">Movimientos</h1>
			<p class="muted-text">Registra ingresos y gastos para mantener actualizado el saldo de tus cuentas.</p>
		</div>
	</header>

	<div class="movements-content">
		<Surface as="section" class="accounts-panel movement-create-panel" aria-labelledby="create-movement-title">
			<div class="section-heading">
				<h2 id="create-movement-title">Nuevo movimiento</h2>
				<p class="muted-text">Usa cuentas activas y fechas de hoy o anteriores. El canal seleccionado determina la cuenta.</p>
			</div>

			<form class="movement-form" onsubmit={handleCreate}>
				<div class="form-field">
					<label for="movement-payment-channel">Canal de pago <span class="optional-label">(opcional)</span></label>
					<select
						id="movement-payment-channel"
						value={form.paymentChannelId || ''}
						onchange={handleCreatePaymentChannelChange}
						disabled={submitting || mutatingId !== null}
					>
						<option value="">Sin canal de pago</option>
						{#each getSelectablePaymentChannels() as channel (channel.id)}
							<option value={channel.id}>{channel.name} · {getAccountLabel(channel.account_id)}</option>
						{/each}
					</select>
				</div>

				<div class="form-field">
					<label for="movement-account">Cuenta</label>
					<select
						id="movement-account"
						value={form.accountId || ''}
						onchange={handleCreateAccountChange}
						disabled={form.paymentChannelId !== null || activeAccounts.length === 0 || submitting || mutatingId !== null}
					>
						<option value="">Selecciona una cuenta</option>
						{#each activeAccounts as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}</option>
						{/each}
					</select>
					{#if form.paymentChannelId !== null}
						<p class="muted-text">La cuenta queda determinada por el canal seleccionado.</p>
					{/if}
				</div>

				<div class="form-grid">
					<div class="form-field">
						<label for="movement-type">Tipo</label>
						<select id="movement-type" value={form.type} onchange={handleCreateTypeChange} disabled={submitting || mutatingId !== null}>
							{#each movementTypes as type}
								<option value={type}>{type === 'income' ? 'Ingreso' : 'Gasto'}</option>
							{/each}
						</select>
					</div>

					<div class="form-field">
						<label for="movement-category">Categoría</label>
						<select
							id="movement-category"
							value={form.categoryId || ''}
							onchange={handleCreateCategoryChange}
							disabled={getActiveCategories(form.type).length === 0 || submitting || mutatingId !== null}
						>
							<option value="">Selecciona una categoría</option>
							{#each getActiveCategories(form.type) as category (category.id)}
								<option value={category.id}>{category.name}</option>
							{/each}
						</select>
					</div>

					<div class="form-field">
						<label for="movement-amount">Importe</label>
						<input id="movement-amount" bind:value={form.amount} inputmode="decimal" placeholder="0.00" autocomplete="off" disabled={submitting || mutatingId !== null} />
					</div>
				</div>

				<div class="form-field">
					<label for="movement-date">Fecha</label>
					<input id="movement-date" type="date" bind:value={form.occurredOn} max={todayIso} disabled={submitting || mutatingId !== null} />
				</div>

				<div class="form-field">
					<label for="movement-description">Descripción <span class="optional-label">(opcional)</span></label>
					<textarea id="movement-description" bind:value={form.description} rows="3" disabled={submitting || mutatingId !== null}></textarea>
				</div>

				{#if activeAccounts.length === 0}
					<p class="inline-error" role="alert">Necesitas una cuenta activa para registrar movimientos.</p>
				{/if}
				{#if getActiveCategories(form.type).length === 0}
					<p class="inline-error" role="alert">Necesitas una categoría activa para este tipo de movimiento. <a href="/categories">Gestionar categorías</a>.</p>
				{/if}
				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<Button class="primary-button" type="submit" disabled={submitting || mutatingId !== null || activeAccounts.length === 0 || form.categoryId === 0}>
						{submitting ? 'Guardando…' : 'Registrar movimiento'}
					</Button>
				</div>
			</form>
		</Surface>

		<Surface as="section" class="accounts-panel movement-history-panel" aria-labelledby="movements-list-title">
			<div class="section-heading">
				<h2 id="movements-list-title">Historial</h2>
				<p class="muted-text">Los movimientos más recientes aparecen primero.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando movimientos…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<Button variant="secondary" class="secondary-button" type="button" onclick={() => void loadData()}>Reintentar</Button>
				</div>
			{:else if movements.length === 0}
				<p class="empty-state">Todavía no tienes movimientos registrados.</p>
			{:else}
				<ul class="movement-list">
					{#each movements as movement (movement.id)}
						<li class="movement-card" class:movement-card-editing={editingId === movement.id}>
							{#if editingId === movement.id}
								<form class="movement-edit-form" aria-label={`Editar movimiento ${movement.id}`} onsubmit={(event) => handleUpdate(event, movement.id)}>
									<div class="form-grid">
										<div class="form-field">
											<label for={`edit-movement-payment-channel-${movement.id}`}>Canal de pago <span class="optional-label">(opcional)</span></label>
											<select
												id={`edit-movement-payment-channel-${movement.id}`}
												value={editingForm.paymentChannelId || ''}
												onchange={handleEditingPaymentChannelChange}
												disabled={mutatingId !== null}
											>
												<option value="">Sin canal de pago</option>
												{#each getSelectablePaymentChannels(movement) as channel (channel.id)}
													<option value={channel.id}>{channel.name} · {getAccountLabel(channel.account_id)}{channel.is_archived ? ' · Archivado' : ''}</option>
												{/each}
											</select>
										</div>

										<div class="form-field">
											<label for={`edit-movement-account-${movement.id}`}>Cuenta</label>
											<select
												id={`edit-movement-account-${movement.id}`}
												value={editingForm.accountId}
												onchange={handleEditingAccountChange}
												disabled={editingForm.paymentChannelId !== null || mutatingId !== null}
											>
												{#each getSelectableAccounts(movement) as account (account.id)}
													<option value={account.id}>{account.name} · {account.currency}{account.is_archived ? ' · Archivada' : ''}</option>
												{/each}
											</select>
										</div>

										<div class="form-field">
											<label for={`edit-movement-type-${movement.id}`}>Tipo</label>
											<select id={`edit-movement-type-${movement.id}`} value={editingForm.type} onchange={(event) => handleEditingTypeChange(event, movement)} disabled={mutatingId !== null}>
												{#each movementTypes as type}
													<option value={type}>{type === 'income' ? 'Ingreso' : 'Gasto'}</option>
												{/each}
											</select>
										</div>

										<div class="form-field">
											<label for={`edit-movement-category-${movement.id}`}>Categoría</label>
											<select
												id={`edit-movement-category-${movement.id}`}
												value={editingForm.categoryId || ''}
												onchange={handleEditingCategoryChange}
												disabled={getSelectableCategories(movement, editingForm.type).length === 0 || mutatingId !== null}
											>
												<option value="">Selecciona una categoría</option>
												{#each getSelectableCategories(movement, editingForm.type) as category (category.id)}
													<option value={category.id}>{category.name}{category.is_archived ? ' · Archivada' : ''}</option>
												{/each}
											</select>
										</div>
									</div>

									<div class="form-grid">
										<div class="form-field">
											<label for={`edit-movement-amount-${movement.id}`}>Importe</label>
											<input id={`edit-movement-amount-${movement.id}`} bind:value={editingForm.amount} inputmode="decimal" autocomplete="off" disabled={mutatingId !== null} />
										</div>

										<div class="form-field">
											<label for={`edit-movement-date-${movement.id}`}>Fecha</label>
											<input id={`edit-movement-date-${movement.id}`} type="date" bind:value={editingForm.occurredOn} max={todayIso} disabled={mutatingId !== null} />
										</div>
									</div>

									<div class="form-field">
										<label for={`edit-movement-description-${movement.id}`}>Descripción <span class="optional-label">(opcional)</span></label>
										<textarea id={`edit-movement-description-${movement.id}`} bind:value={editingForm.description} rows="3" disabled={mutatingId !== null}></textarea>
									</div>

									{#if getSelectableCategories(movement, editingForm.type).length === 0}
										<p class="inline-error" role="alert">Necesitas una categoría activa para este tipo. <a href="/categories">Gestionar categorías</a>.</p>
									{/if}
									{#if editingError}
										<p class="inline-error" role="alert">{editingError}</p>
									{/if}

									<div class="account-actions" aria-label={`Acciones para el movimiento ${movement.id}`}>
										<Button class="primary-button compact-button" type="submit" disabled={mutatingId !== null || editingForm.categoryId === 0}>
											{mutatingId === movement.id ? 'Guardando…' : 'Guardar cambios'}
										</Button>
										<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>Cancelar</Button>
									</div>
								</form>
							{:else}
								<div class="movement-card-header">
									<div>
										<span class:movement-kind-income={movement.type === 'income'} class:movement-kind-expense={movement.type === 'expense'} class="movement-kind-badge">
											<AppIcon name={movement.type === 'income' ? 'income' : 'expense'} size="sm" />
											{movement.type === 'income' ? 'Ingreso' : 'Gasto'}
										</span>
									<span class="movement-account">{getAccountLabel(movement.account_id)}</span>
									</div>
									<span class:movement-income={movement.type === 'income'} class:movement-expense={movement.type === 'expense'} class="movement-amount">
										{formatMovementAmount(movement)}
									</span>
								</div>

								<div class="movement-details">
									<time class="movement-date" datetime={movement.occurred_on}>{formatMovementDate(movement.occurred_on)}</time>
									<span class="movement-category">Categoría: {getCategoryLabel(movement.category_id)}</span>
								<span class="movement-channel">Canal: {getPaymentChannelLabel(movement.payment_channel_id)}{getPaymentChannel(movement.payment_channel_id)?.is_archived ? ' · Archivado' : ''}</span>
								{#if movement.subscription_period_id}
									<span class="movement-origin-badge">Generado por suscripción</span>
								{/if}
									{#if movement.description}
										<p class="movement-description">{movement.description}</p>
									{/if}
								</div>

								<div class="account-actions" aria-label={`Acciones para el movimiento ${movement.id}`}>
									<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => startEditing(movement)} disabled={mutatingId !== null}>Editar</Button>
									<Button variant="secondary" class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(movement)} disabled={mutatingId !== null}>Eliminar</Button>
								</div>

								{#if mutationErrorId === movement.id && mutationError}
									<p class="inline-error" role="alert">{mutationError}</p>
								{/if}
							{/if}
						</li>
					{/each}
				</ul>
			{/if}
		</Surface>
	</div>
</main>

<ConfirmDialog
	bind:open={deleteDialogOpen}
	title="¿Eliminar este movimiento?"
	description={`El movimiento de ${movementPendingDelete ? formatMovementAmount(movementPendingDelete) : ''} se eliminará permanentemente.`}
	confirmLabel="Eliminar movimiento"
	confirming={mutatingId === movementPendingDelete?.id}
	onconfirm={() => void confirmDelete()}
	onclose={handleDeleteDialogClose}
/>
