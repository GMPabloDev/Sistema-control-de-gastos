<script lang="ts">
	import { onMount } from 'svelte';
	import ConfirmDialog from '$lib/components/operations/ConfirmDialog.svelte';
	import Button from '$lib/components/ui/Button.svelte';
	import Surface from '$lib/components/ui/Surface.svelte';
	import { listAccounts } from '$lib/accounts/account-service';
	import type { Account } from '$lib/accounts/types';
	import { listCategories } from '$lib/categories/category-service';
	import type { Category } from '$lib/categories/types';
	import { listPaymentChannels } from '$lib/payment-channels/payment-channel-service';
	import type { PaymentChannel } from '$lib/payment-channels/types';
	import {
		cancelSubscription,
		createSubscription,
		deleteSubscription,
		getUpcomingSubscriptions,
		listSubscriptionPeriods,
		listSubscriptions,
		retrySubscriptionPeriod,
		skipSubscriptionPeriod,
		updateSubscription
	} from '$lib/subscriptions/subscription-service';
	import type {
		Subscription,
		SubscriptionInput,
		SubscriptionPeriod,
		SubscriptionPeriodStatus,
		UpcomingSubscription
	} from '$lib/subscriptions/types';

	type PendingAction = 'cancel' | 'delete' | 'retry' | 'skip';

	let subscriptions = $state<Subscription[]>([]);
	let periods = $state<SubscriptionPeriod[]>([]);
	let accounts = $state<Account[]>([]);
	let categories = $state<Category[]>([]);
	let paymentChannels = $state<PaymentChannel[]>([]);
	let upcoming = $state<UpcomingSubscription[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<SubscriptionInput>(createEmptyForm());
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let actionDialogOpen = $state(false);
	let pendingAction = $state<PendingAction | null>(null);
	let pendingSubscription = $state<Subscription | null>(null);
	let pendingPeriod = $state<SubscriptionPeriod | null>(null);
	let form = $state<SubscriptionInput>(createEmptyForm());

	let activeSubscriptions = $derived(
		subscriptions.filter((subscription) => subscription.cancelled_at === null)
	);
	let cancelledSubscriptions = $derived(
		subscriptions.filter((subscription) => subscription.cancelled_at !== null)
	);
	let activeAccounts = $derived(accounts.filter((account) => !account.is_archived));
	let activeExpenseCategories = $derived(
		categories.filter((category) => !category.is_archived && category.type === 'expense')
	);
	let activePaymentChannels = $derived(
		paymentChannels.filter((channel) => !channel.is_archived)
	);
	let dialogTitle = $derived(getDialogTitle());
	let dialogDescription = $derived(getDialogDescription());
	let dialogConfirmLabel = $derived(getDialogConfirmLabel());
	let dialogEyebrow = $derived(getDialogEyebrow());
	let dialogConfirmingLabel = $derived(getDialogConfirmingLabel());

	onMount(() => {
		void loadData();
	});

	async function loadData() {
		loading = true;
		loadError = null;

		const [subscriptionResult, periodResult, accountResult, categoryResult, channelResult, upcomingResult] =
			await Promise.all([
				listSubscriptions(),
				listSubscriptionPeriods(),
				listAccounts(),
				listCategories(),
				listPaymentChannels(),
				getUpcomingSubscriptions()
			]);

		const firstError =
			subscriptionResult.error ??
			periodResult.error ??
			accountResult.error ??
			categoryResult.error ??
			channelResult.error ??
			upcomingResult.error;

		if (firstError) {
			loadError = firstError;
		} else {
			subscriptions = subscriptionResult.data ?? [];
			periods = periodResult.data ?? [];
			accounts = accountResult.data ?? [];
			categories = categoryResult.data ?? [];
			paymentChannels = channelResult.data ?? [];
			upcoming = upcomingResult.data ?? [];
			setDefaultFormAccount();
		}

		loading = false;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting || mutatingId !== null) return;

		submitting = true;
		formError = null;
		const result = await createSubscription(form);

		if (result.error) {
			formError = result.error;
		} else {
			form = createEmptyForm();
			await loadData();
		}

		submitting = false;
	}

	function startEditing(subscription: Subscription) {
		clearMutationError();
		editingId = subscription.id;
		editingError = null;
		editingForm = {
			name: subscription.name,
			accountId: subscription.account_id,
			categoryId: subscription.category_id,
			paymentChannelId: subscription.payment_channel_id,
			amount: subscription.amount,
			billingDay: subscription.billing_day,
			firstChargeOn: subscription.first_charge_on
		};
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, subscriptionId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = subscriptionId;
		editingError = null;
		const result = await updateSubscription(subscriptionId, editingForm);

		if (result.error) {
			editingError = result.error;
		} else {
			editingId = null;
			await loadData();
		}

		mutatingId = null;
	}

	function openActionDialog(
		action: PendingAction,
		subscription: Subscription | null = null,
		period: SubscriptionPeriod | null = null
	) {
		if (mutatingId !== null || actionDialogOpen) return;

		pendingAction = action;
		pendingSubscription = subscription;
		pendingPeriod = period;
		actionDialogOpen = true;
	}

	function closeActionDialog() {
		if (mutatingId !== null) return;
		actionDialogOpen = false;
	}

	function handleActionDialogClose() {
		pendingAction = null;
		pendingSubscription = null;
		pendingPeriod = null;
	}

	async function confirmAction() {
		const action = pendingAction;
		const subscription = pendingSubscription;
		const period = pendingPeriod;
		const targetId = subscription?.id ?? period?.id ?? null;
		if (!action || !targetId || mutatingId !== null) return;

		actionDialogOpen = false;
		mutatingId = targetId;
		clearMutationError();

		const result =
			action === 'cancel'
				? await cancelSubscription(targetId)
				: action === 'delete'
					? await deleteSubscription(targetId)
					: action === 'retry'
						? await retrySubscriptionPeriod(targetId)
						: await skipSubscriptionPeriod(targetId);

		if (result.error) {
			setMutationError(targetId, result.error);
		} else {
			await loadData();
		}

		mutatingId = null;
	}

	function setMutationError(id: number, error: string) {
		mutationErrorId = id;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(): SubscriptionInput {
		const today = getTodayIso();
		return {
			name: '',
			accountId: 0,
			categoryId: 0,
			paymentChannelId: null,
			amount: '',
			billingDay: Number(today.slice(8, 10)),
			firstChargeOn: today
		};
	}

	function setDefaultFormAccount() {
		if (form.accountId === 0) form.accountId = activeAccounts[0]?.id ?? 0;
		if (form.categoryId === 0) form.categoryId = activeExpenseCategories[0]?.id ?? 0;
	}

	function handleCreateDateChange(event: Event) {
		form.firstChargeOn = (event.currentTarget as HTMLInputElement).value;
		form.billingDay = Number(form.firstChargeOn.slice(8, 10));
	}

	function handleEditAccountChange(event: Event) {
		editingForm.accountId = Number((event.currentTarget as HTMLSelectElement).value);
		if (getPaymentChannel(editingForm.paymentChannelId)?.account_id !== editingForm.accountId) {
			editingForm.paymentChannelId = null;
		}
	}

	function handleCreateAccountChange(event: Event) {
		form.accountId = Number((event.currentTarget as HTMLSelectElement).value);
		if (getPaymentChannel(form.paymentChannelId)?.account_id !== form.accountId) {
			form.paymentChannelId = null;
		}
	}

	function getPaymentChannel(channelId: number | null) {
		return channelId === null ? undefined : paymentChannels.find((channel) => channel.id === channelId);
	}

	function getChannelsForAccount(accountId: number) {
		return activePaymentChannels.filter((channel) => channel.account_id === accountId);
	}

	function getPeriodsFor(subscriptionId: number) {
		return periods
			.filter((period) => period.subscription_id === subscriptionId)
			.sort((left, right) => right.due_on.localeCompare(left.due_on));
	}

	function getLastPeriod(subscriptionId: number) {
		return getPeriodsFor(subscriptionId)[0];
	}

	function formatAmount(amount: string, currency: string) {
		const [whole, decimals = ''] = amount.split('.');
		return `${currency} ${whole}.${decimals.padEnd(2, '0')}`;
	}

	function formatDate(value: string | null) {
		if (!value) return 'Sin fecha';
		const [year, month, day] = value.split('-');
		const monthNames = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
		return `${Number(day)} ${monthNames[Number(month) - 1]} ${year}`;
	}

	function periodStatusLabel(status: SubscriptionPeriodStatus) {
		if (status === 'generated') return 'Generado';
		if (status === 'failed') return 'Fallido';
		return 'Omitido';
	}

	function getAccountCurrency(accountId: number) {
		return accounts.find((account) => account.id === accountId)?.currency ?? '';
	}

	function getAccountName(accountId: number) {
		return accounts.find((account) => account.id === accountId)?.name ?? 'Cuenta no disponible';
	}

	function getCategoryName(categoryId: number) {
		return categories.find((category) => category.id === categoryId)?.name ?? 'Categoría no disponible';
	}

	function getDialogTitle() {
		if (pendingAction === 'cancel') return '¿Cancelar esta suscripción?';
		if (pendingAction === 'delete') return '¿Eliminar esta suscripción?';
		if (pendingAction === 'retry') return '¿Reintentar este período?';
		return '¿Omitir este período?';
	}

	function getDialogDescription() {
		const name = pendingSubscription?.name ?? 'este período';
		if (pendingAction === 'cancel') return `${name} dejará de generar cobros futuros, pero conservará su historial.`;
		if (pendingAction === 'delete') return `${name} se eliminará permanentemente porque todavía no tiene períodos.`;
		if (pendingAction === 'retry') return 'Se intentará generar el gasto usando la configuración original del período.';
		return 'El período quedará omitido y no volverá a generar un gasto.';
	}

	function getDialogConfirmLabel() {
		if (pendingAction === 'cancel') return 'Cancelar suscripción';
		if (pendingAction === 'delete') return 'Eliminar suscripción';
		if (pendingAction === 'retry') return 'Reintentar período';
		return 'Omitir período';
	}

	function getDialogEyebrow() {
		if (pendingAction === 'delete') return 'Confirmar eliminación';
		if (pendingAction === 'cancel') return 'Confirmar cancelación';
		return 'Confirmar operación';
	}

	function getDialogConfirmingLabel() {
		if (pendingAction === 'delete') return 'Eliminando…';
		if (pendingAction === 'cancel') return 'Cancelando…';
		if (pendingAction === 'retry') return 'Reintentando…';
		return 'Omitiendo…';
	}

	function getTodayIso() {
		const today = new Date();
		return `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-${String(today.getDate()).padStart(2, '0')}`;
	}
</script>

{#snippet subscriptionCard(subscription: Subscription)}
	{@const subscriptionPeriods = getPeriodsFor(subscription.id)}
	{@const lastPeriod = subscriptionPeriods[0]}
	<li class="account-card subscription-card" class:is-archived={subscription.cancelled_at !== null} class:account-card-editing={editingId === subscription.id}>
		{#if editingId === subscription.id}
			<form class="account-edit-form" aria-label={`Editar suscripción ${subscription.name}`} onsubmit={(event) => handleUpdate(event, subscription.id)}>
				<div class="account-edit-heading">
					<strong>Editar suscripción</strong>
					<span>{subscription.name}</span>
				</div>
				<div class="form-field">
					<label for={`edit-subscription-name-${subscription.id}`}>Nombre</label>
					<input id={`edit-subscription-name-${subscription.id}`} bind:value={editingForm.name} autocomplete="off" disabled={mutatingId !== null} />
				</div>
				<div class="form-grid">
					<div class="form-field">
						<label for={`edit-subscription-amount-${subscription.id}`}>Importe mensual</label>
						<input id={`edit-subscription-amount-${subscription.id}`} bind:value={editingForm.amount} inputmode="decimal" autocomplete="off" disabled={mutatingId !== null} />
					</div>
					<div class="form-field">
						<label for={`edit-subscription-day-${subscription.id}`}>Día de cobro</label>
						<select id={`edit-subscription-day-${subscription.id}`} bind:value={editingForm.billingDay} disabled={mutatingId !== null}>
							{#each Array.from({ length: 31 }, (_, index) => index + 1) as day}
								<option value={day}>{day}</option>
							{/each}
						</select>
					</div>
				</div>
				<div class="form-field">
					<label for={`edit-subscription-account-${subscription.id}`}>Cuenta</label>
					<select id={`edit-subscription-account-${subscription.id}`} value={editingForm.accountId} onchange={handleEditAccountChange} disabled={mutatingId !== null}>
						{#each activeAccounts as account (account.id)}
							<option value={account.id}>{account.name} · {account.currency}</option>
						{/each}
					</select>
				</div>
				<div class="form-grid">
					<div class="form-field">
						<label for={`edit-subscription-category-${subscription.id}`}>Categoría de gasto</label>
						<select id={`edit-subscription-category-${subscription.id}`} bind:value={editingForm.categoryId} disabled={mutatingId !== null}>
							{#each activeExpenseCategories as category (category.id)}
								<option value={category.id}>{category.name}</option>
							{/each}
						</select>
					</div>
					<div class="form-field">
						<label for={`edit-subscription-channel-${subscription.id}`}>Canal <span class="optional-label">(opcional)</span></label>
						<select id={`edit-subscription-channel-${subscription.id}`} bind:value={editingForm.paymentChannelId} disabled={mutatingId !== null}>
							<option value={null}>Sin canal</option>
							{#each getChannelsForAccount(editingForm.accountId) as channel (channel.id)}
								<option value={channel.id}>{channel.name}</option>
							{/each}
						</select>
					</div>
				</div>
				<div class="form-field">
					<label for={`edit-subscription-date-${subscription.id}`}>Primera fecha</label>
					<input id={`edit-subscription-date-${subscription.id}`} type="date" bind:value={editingForm.firstChargeOn} disabled={subscriptionPeriods.length > 0 || mutatingId !== null} />
				</div>
				{#if subscriptionPeriods.length > 0}
					<p class="account-protection-note">La primera fecha queda protegida porque esta suscripción ya tiene períodos. Los cambios afectan cobros futuros no intentados.</p>
				{/if}
				{#if editingError}<p class="inline-error" role="alert">{editingError}</p>{/if}
				<div class="account-actions">
					<Button class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>{mutatingId === subscription.id ? 'Guardando…' : 'Guardar cambios'}</Button>
					<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>Cancelar</Button>
				</div>
			</form>
		{:else}
			<div class="account-card-content">
				<div class="account-identity">
					<strong>{subscription.name}</strong>
					<div class="account-labels">
						<span class="account-type-badge subscription-kind-badge">Mensual</span>
						<span class:subscription-status-cancelled={subscription.cancelled_at !== null} class:subscription-status-active={subscription.cancelled_at === null} class="account-status-badge">
							{subscription.cancelled_at ? 'Cancelada' : 'Activa'}
						</span>
						<span class="account-status-badge subscription-amount-badge">{formatAmount(subscription.amount, getAccountCurrency(subscription.account_id))}</span>
					</div>
				</div>
				<div class="subscription-next-charge">
					<span>{subscription.cancelled_at ? 'Cancelada el' : 'Próximo cobro'}</span>
					<strong>{formatDate(subscription.cancelled_at ?? subscription.next_charge_on)}</strong>
				</div>
			</div>
			<div class="subscription-details">
				<span>Cuenta: {getAccountName(subscription.account_id)}</span>
				<span>Categoría: {getCategoryName(subscription.category_id)}</span>
				<span>Día mensual: {subscription.billing_day}</span>
				<span>Períodos registrados: {subscriptionPeriods.length}</span>
				{#if lastPeriod}<span>Último: {periodStatusLabel(lastPeriod.status)} · {formatDate(lastPeriod.due_on)}</span>{/if}
			</div>
			<div class="account-actions" aria-label={`Acciones para ${subscription.name}`}>
				{#if !subscription.cancelled_at}
					<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => startEditing(subscription)} disabled={mutatingId !== null}>Editar</Button>
					<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => openActionDialog('cancel', subscription)} disabled={mutatingId !== null}>Cancelar suscripción</Button>
				{/if}
				{#if subscriptionPeriods.length === 0}
					<Button variant="secondary" class="danger-button compact-button" type="button" onclick={() => openActionDialog('delete', subscription)} disabled={mutatingId !== null}>Eliminar</Button>
				{/if}
			</div>
			{#if mutationErrorId === subscription.id && mutationError}<p class="inline-error" role="alert">{mutationError}</p>{/if}
		{/if}
	</li>
{/snippet}

{#snippet periodException(period: SubscriptionPeriod)}
	{@const subscription = subscriptions.find((item) => item.id === period.subscription_id)}
	<li class="subscription-exception-card">
		<div>
			<strong>{subscription?.name ?? 'Suscripción'}</strong>
			<span>{periodStatusLabel(period.status)} · {formatDate(period.due_on)} · {formatAmount(period.snapshot_amount, getAccountCurrency(period.snapshot_account_id))}</span>
			{#if period.failure_code}<small>{period.failure_code}</small>{/if}
		</div>
		{#if period.status === 'failed'}
			<div class="account-actions">
				<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => openActionDialog('retry', subscription ?? null, period)} disabled={mutatingId !== null}>Reintentar</Button>
				<Button variant="secondary" class="danger-button compact-button" type="button" onclick={() => openActionDialog('skip', subscription ?? null, period)} disabled={mutatingId !== null}>Omitir</Button>
			</div>
		{/if}
		{#if mutationErrorId === period.id && mutationError}<p class="inline-error" role="alert">{mutationError}</p>{/if}
	</li>
{/snippet}

<ConfirmDialog
	bind:open={actionDialogOpen}
	title={dialogTitle}
	description={dialogDescription}
	eyebrow={dialogEyebrow}
	confirmLabel={dialogConfirmLabel}
	confirmingLabel={dialogConfirmingLabel}
	confirming={mutatingId !== null}
	onconfirm={() => void confirmAction()}
	onclose={handleActionDialogClose}
/>

<svelte:head><title>Suscripciones | CashPT</title></svelte:head>

<main class="subscriptions-page catalog-page" aria-labelledby="subscriptions-page-title">
	<header class="page-heading catalog-page-heading">
		<div>
			<p class="eyebrow">Planificación automática</p>
			<h1 id="subscriptions-page-title">Suscripciones</h1>
			<p class="muted-text">Genera gastos mensuales sin perder el control sobre cada período.</p>
		</div>
	</header>

	<div class="catalog-summary" aria-label="Resumen de suscripciones">
		<div class="catalog-summary-item"><span>Activas</span><strong>{activeSubscriptions.length}</strong></div>
		<div class="catalog-summary-item"><span>Canceladas</span><strong>{cancelledSubscriptions.length}</strong></div>
		<div class="catalog-summary-item"><span>Próximos 30 días</span><strong>{upcoming.filter((item) => item.status === 'upcoming').length}</strong></div>
	</div>

	<div class="subscriptions-content">
		<Surface as="section" class="accounts-panel catalog-create-panel" aria-labelledby="create-subscription-title">
			<div class="section-heading">
				<h2 id="create-subscription-title">Nueva suscripción</h2>
				<p class="muted-text">La primera fecha define el día mensual del cobro.</p>
			</div>
			<form class="account-form" onsubmit={handleCreate}>
				<div class="form-field"><label for="subscription-name">Nombre</label><input id="subscription-name" bind:value={form.name} autocomplete="off" /></div>
				<div class="form-grid">
					<div class="form-field"><label for="subscription-amount">Importe mensual</label><input id="subscription-amount" bind:value={form.amount} inputmode="decimal" placeholder="0.00" autocomplete="off" /></div>
					<div class="form-field"><label for="subscription-first-date">Primera fecha</label><input id="subscription-first-date" type="date" min={getTodayIso()} value={form.firstChargeOn} onchange={handleCreateDateChange} /></div>
				</div>
				<div class="form-field"><label for="subscription-account">Cuenta</label><select id="subscription-account" value={form.accountId || ''} onchange={handleCreateAccountChange} disabled={activeAccounts.length === 0 || submitting || mutatingId !== null}><option value="">Selecciona una cuenta</option>{#each activeAccounts as account (account.id)}<option value={account.id}>{account.name} · {account.currency}</option>{/each}</select></div>
				<div class="form-grid">
					<div class="form-field"><label for="subscription-category">Categoría de gasto</label><select id="subscription-category" bind:value={form.categoryId} disabled={activeExpenseCategories.length === 0 || submitting || mutatingId !== null}><option value={0}>Selecciona una categoría</option>{#each activeExpenseCategories as category (category.id)}<option value={category.id}>{category.name}</option>{/each}</select></div>
					<div class="form-field"><label for="subscription-channel">Canal <span class="optional-label">(opcional)</span></label><select id="subscription-channel" bind:value={form.paymentChannelId} disabled={submitting || mutatingId !== null}><option value={null}>Sin canal</option>{#each getChannelsForAccount(form.accountId) as channel (channel.id)}<option value={channel.id}>{channel.name}</option>{/each}</select></div>
				</div>
				<p class="subscription-form-note">Día mensual configurado: <strong>{form.billingDay}</strong>. Los días 29, 30 y 31 se ajustan al último día disponible.</p>
				{#if activeAccounts.length === 0}<p class="inline-error" role="alert">Necesitas una cuenta activa para crear suscripciones.</p>{/if}
				{#if activeExpenseCategories.length === 0}<p class="inline-error" role="alert">Necesitas una categoría de gasto activa para crear suscripciones.</p>{/if}
				{#if formError}<p class="error-message" role="alert">{formError}</p>{/if}
				<div class="form-actions"><Button class="primary-button" type="submit" disabled={submitting || mutatingId !== null || form.accountId === 0 || form.categoryId === 0}>{submitting ? 'Creando suscripción…' : 'Crear suscripción'}</Button></div>
			</form>
		</Surface>

		<Surface as="section" class="accounts-panel catalog-list-panel" aria-labelledby="subscriptions-list-title">
			<div class="section-heading"><h2 id="subscriptions-list-title">Tus suscripciones</h2><p class="muted-text">Los cobros generados aparecen después en Movimientos.</p></div>
			{#if loading}
				<p class="page-state" aria-live="polite">Cargando suscripciones…</p>
			{:else if loadError}
				<div class="state-block"><p class="error-message" role="alert">{loadError}</p><Button variant="secondary" class="secondary-button" type="button" onclick={() => void loadData()}>Reintentar</Button></div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-subscriptions-title"><div class="group-heading"><h3 id="active-subscriptions-title">Activas</h3><span>{activeSubscriptions.length}</span></div>{#if activeSubscriptions.length === 0}<p class="empty-state">Todavía no tienes suscripciones activas.</p>{:else}<ul class="account-list">{#each activeSubscriptions as subscription (subscription.id)}{@render subscriptionCard(subscription)}{/each}</ul>{/if}</section>
					<section class="account-group" aria-labelledby="cancelled-subscriptions-title"><div class="group-heading"><h3 id="cancelled-subscriptions-title">Canceladas</h3><span>{cancelledSubscriptions.length}</span></div>{#if cancelledSubscriptions.length === 0}<p class="empty-state">No tienes suscripciones canceladas.</p>{:else}<ul class="account-list">{#each cancelledSubscriptions as subscription (subscription.id)}{@render subscriptionCard(subscription)}{/each}</ul>{/if}</section>
				</div>
			{/if}
		</Surface>

		<Surface as="section" class="accounts-panel subscription-exceptions-panel" aria-labelledby="subscription-exceptions-title">
			<div class="section-heading"><h2 id="subscription-exceptions-title">Excepciones de cobro</h2><p class="muted-text">Los fallos no bloquean los meses siguientes y permanecen disponibles para resolver.</p></div>
			{@const exceptions = periods.filter((period) => period.status === 'failed' || period.status === 'skipped').sort((left, right) => right.due_on.localeCompare(left.due_on))}
			{#if exceptions.length === 0}<p class="empty-state">No hay períodos fallidos u omitidos.</p>{:else}<ul class="subscription-exception-list">{#each exceptions as period (`${period.id}-${period.status}`)}{@render periodException(period)}{/each}</ul>{/if}
		</Surface>
	</div>
</main>
