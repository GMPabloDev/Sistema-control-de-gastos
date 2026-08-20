<script lang="ts">
	import { onMount } from 'svelte';
	import ConfirmDialog from '$lib/components/operations/ConfirmDialog.svelte';
	import { currencies, type Currency } from '$lib/accounts/types';
	import {
		createBudget,
		deleteBudget,
		getBudgetProgress,
		listBudgets,
		updateBudget
	} from '$lib/budgets/budget-service';
	import type { BudgetPeriod, BudgetProgress, CategoryBudget, CategoryBudgetInput } from '$lib/budgets/types';
	import { listCategories } from '$lib/categories/category-service';
	import type { Category } from '$lib/categories/types';
	import Alert from '$lib/components/ui/Alert.svelte';
	import Button from '$lib/components/ui/Button.svelte';
	import Surface from '$lib/components/ui/Surface.svelte';

	let selectedMonth = $state(getCurrentMonthStart());
	let categories = $state<Category[]>([]);
	let budgets = $state<CategoryBudget[]>([]);
	let progress = $state<BudgetProgress[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let form = $state<CategoryBudgetInput>(createEmptyForm(getCurrentMonthStart()));
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<CategoryBudgetInput>(createEmptyForm(getCurrentMonthStart()));
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let deleteDialogOpen = $state(false);
	let budgetPendingDelete = $state<CategoryBudget | null>(null);
	let requestVersion = 0;

	let currentMonthStart = $derived(getCurrentMonthStart());
	let canMutateMonth = $derived(selectedMonth >= currentMonthStart);
	let isCurrentMonth = $derived(selectedMonth === currentMonthStart);
	let monthLabel = $derived(formatMonthLabel(selectedMonth));
	let activeExpenseCategories = $derived(
		categories.filter((category) => category.type === 'expense' && !category.is_archived)
	);
	let availableExpenseCategories = $derived(
		activeExpenseCategories.filter(
			(category) =>
				!budgets.some(
					(budget) =>
						budget.category_id === category.id && budget.currency === form.currency
					)
		)
	);

	onMount(() => {
		void loadBudgetData(selectedMonth);
	});

	async function loadBudgetData(monthStart: string) {
		const currentRequest = ++requestVersion;
		loading = true;
		loadError = null;
		editingId = null;
		editingError = null;
		clearMutationError();

		const period = getMonthPeriod(monthStart);
		const [categoryResult, budgetResult, progressResult] = await Promise.all([
			listCategories(),
			listBudgets(monthStart),
			getBudgetProgress(period, false)
		]);

		if (currentRequest !== requestVersion) return;

		categories = categoryResult.data ?? [];
		budgets = sortBudgets(budgetResult.data ?? []);
		progress = progressResult.data ?? [];
		loadError = categoryResult.error ?? budgetResult.error ?? progressResult.error;
		setDefaultCategory();
		loading = false;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (!canMutateMonth || submitting || mutatingId !== null) return;

		submitting = true;
		formError = null;
		const result = await createBudget({ ...form, monthStart: selectedMonth });

		if (result.error) {
			formError = result.error;
		} else if (result.data) {
			budgets = sortBudgets([...budgets, result.data]);
			form = createEmptyForm(selectedMonth);
			setDefaultCategory();
			await refreshProgress();
		}

		submitting = false;
	}

	function startEditing(budget: CategoryBudget) {
		if (isReadOnly(budget) || mutatingId !== null) return;

		clearMutationError();
		editingId = budget.id;
		editingError = null;
		editingForm.categoryId = budget.category_id;
		editingForm.currency = budget.currency;
		editingForm.monthStart = budget.month_start;
		editingForm.amount = budget.amount;
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, budgetId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = budgetId;
		editingError = null;
		clearMutationError();
		const result = await updateBudget(budgetId, { ...editingForm, monthStart: selectedMonth });

		if (result.error) {
			editingError = result.error;
		} else if (result.data) {
			budgets = sortBudgets(
				budgets.map((budget) => (budget.id === budgetId ? result.data! : budget))
			);
			editingId = null;
			await refreshProgress();
		}

		mutatingId = null;
	}

	function openDeleteDialog(budget: CategoryBudget) {
		if (isReadOnly(budget) || mutatingId !== null || deleteDialogOpen) return;

		budgetPendingDelete = budget;
		deleteDialogOpen = true;
	}

	function closeDeleteDialog() {
		deleteDialogOpen = false;
	}

	function handleDeleteDialogClose() {
		budgetPendingDelete = null;
	}

	async function confirmDelete() {
		const budget = budgetPendingDelete;
		if (!budget || isReadOnly(budget) || mutatingId !== null) return;

		closeDeleteDialog();
		mutatingId = budget.id;
		clearMutationError();
		const result = await deleteBudget(budget.id);

		if (result.error) {
			setMutationError(budget.id, result.error);
		} else {
			budgets = budgets.filter((item) => item.id !== budget.id);
			await refreshProgress();
		}

		mutatingId = null;
	}

	async function refreshProgress() {
		const result = await getBudgetProgress(getMonthPeriod(selectedMonth), false);
		if (result.error) {
			loadError = result.error;
			return;
		}

		progress = result.data ?? [];
		loadError = null;
	}

	function navigateMonth(offset: number) {
		if (loading || submitting || mutatingId !== null) return;

		selectedMonth = shiftMonth(selectedMonth, offset);
		form = createEmptyForm(selectedMonth);
		formError = null;
		void loadBudgetData(selectedMonth);
	}

	function goToCurrentMonth() {
		if (isCurrentMonth) return;
		selectedMonth = currentMonthStart;
		form = createEmptyForm(selectedMonth);
		formError = null;
		void loadBudgetData(selectedMonth);
	}

	function handleFormCurrencyChange(event: Event) {
		form.currency = (event.currentTarget as HTMLSelectElement).value as Currency;
		setDefaultCategory();
	}

	function handleFormCategoryChange(event: Event) {
		form.categoryId = Number((event.currentTarget as HTMLSelectElement).value);
	}

	function setDefaultCategory() {
		const categoryStillAvailable = availableExpenseCategories.some(
			(category) => category.id === form.categoryId
		);
		if (!categoryStillAvailable) form.categoryId = availableExpenseCategories[0]?.id ?? 0;
	}

	function getCategory(categoryId: number) {
		return categories.find((category) => category.id === categoryId);
	}

	function getProgress(budget: CategoryBudget) {
		return progress.find(
			(item) => item.categoryId === budget.category_id && item.currency === budget.currency
		);
	}

	function isReadOnly(budget: CategoryBudget) {
		return !canMutateMonth || getCategory(budget.category_id)?.is_archived === true;
	}

	function setMutationError(budgetId: number, error: string) {
		mutationErrorId = budgetId;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(monthStart: string): CategoryBudgetInput {
		return { categoryId: 0, currency: 'PEN', monthStart, amount: '' };
	}

	function sortBudgets(items: CategoryBudget[]) {
		return [...items].sort((left, right) => {
			if (left.currency !== right.currency) return left.currency.localeCompare(right.currency);
			return (getCategory(left.category_id)?.name ?? '').localeCompare(
				getCategory(right.category_id)?.name ?? ''
			);
		});
	}

	function formatMonthLabel(monthStart: string) {
		const date = parseMonthStart(monthStart);
		const label = new Intl.DateTimeFormat('es-PE', { month: 'long', year: 'numeric' }).format(date);
		return label.charAt(0).toUpperCase() + label.slice(1);
	}

	function getMonthPeriod(monthStart: string): BudgetPeriod {
		const date = parseMonthStart(monthStart);
		const end = new Date(date.getFullYear(), date.getMonth() + 1, 0);
		return { startDate: monthStart, endDate: formatLocalDate(end) };
	}

	function parseMonthStart(monthStart: string) {
		const [year, month] = monthStart.split('-').map(Number);
		return new Date(year, month - 1, 1);
	}

	function shiftMonth(monthStart: string, offset: number) {
		const date = parseMonthStart(monthStart);
		date.setMonth(date.getMonth() + offset);
		return formatLocalDate(date);
	}

	function getCurrentMonthStart() {
		const today = new Date();
		return `${today.getFullYear()}-${String(today.getMonth() + 1).padStart(2, '0')}-01`;
	}

	function formatLocalDate(date: Date) {
		return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
	}

	function statusLabel(item: BudgetProgress | undefined) {
		if (!item) return 'Sin avance disponible';
		if (item.status === 'available') return 'Disponible';
		if (item.status === 'exhausted') return 'Presupuesto agotado';
		if (item.status === 'exceeded') return 'Presupuesto excedido';
		return 'Cobertura incompleta';
	}

	function progressWidth(item: BudgetProgress | undefined) {
		if (!item?.percentage || item.status === 'incomplete') return 0;
		return Math.min(100, Math.max(0, Number(item.percentage)));
	}
</script>

<ConfirmDialog
	bind:open={deleteDialogOpen}
	title="¿Eliminar este presupuesto?"
	description={`El presupuesto de ${getCategory(budgetPendingDelete?.category_id ?? 0)?.name ?? 'esta categoría'} para ${budgetPendingDelete?.currency ?? ''} se eliminará permanentemente.`}
	confirmLabel="Eliminar presupuesto"
	confirming={mutatingId === budgetPendingDelete?.id}
	onconfirm={() => void confirmDelete()}
	onclose={handleDeleteDialogClose}
/>

<svelte:head>
	<title>Presupuestos | CashPT</title>
</svelte:head>

<main class="budgets-page catalog-page" aria-labelledby="budgets-page-title">
	<header class="budgets-page-heading">
		<div>
			<p class="eyebrow">Planificación mensual</p>
			<h1 id="budgets-page-title">Presupuestos</h1>
			<p class="muted-text">Define cuánto querés gastar por categoría y revisá tu avance sin mezclar monedas.</p>
		</div>

		<div class="budget-month-nav" aria-label="Navegación de meses">
			<Button
				variant="secondary"
				class="secondary-button compact-button"
				type="button"
				ariaLabel="Mes anterior"
				onclick={() => navigateMonth(-1)}
				disabled={loading || submitting || mutatingId !== null}
			>
				Anterior
			</Button>
			<strong aria-live="polite">{monthLabel}</strong>
			<Button
				variant="secondary"
				class="secondary-button compact-button"
				type="button"
				ariaLabel="Mes siguiente"
				onclick={() => navigateMonth(1)}
				disabled={loading || submitting || mutatingId !== null}
			>
				Siguiente
			</Button>
			{#if !isCurrentMonth}
				<Button variant="ghost" class="compact-button" type="button" onclick={goToCurrentMonth}>
					Ir al mes actual
				</Button>
			{/if}
		</div>
	</header>

	<div class="catalog-summary budget-summary" aria-label="Resumen del mes seleccionado">
		<div class="catalog-summary-item">
			<span>Presupuestos</span>
			<strong>{budgets.length}</strong>
		</div>
		<div class="catalog-summary-item">
			<span>Estado</span>
			<strong>{canMutateMonth ? 'Editable' : 'Solo lectura'}</strong>
		</div>
	</div>

	<div class="budgets-content">
		<Surface as="section" class="accounts-panel catalog-create-panel budget-create-panel" aria-labelledby="create-budget-title">
			<div class="section-heading">
				<h2 id="create-budget-title">Nuevo presupuesto</h2>
				<p class="muted-text">Mes: {monthLabel}. Cada moneda tiene un límite independiente.</p>
			</div>

			{#if !canMutateMonth}
				<Alert tone="info">Este mes ya terminó. Sus presupuestos se conservan como historial de solo lectura.</Alert>
			{:else if activeExpenseCategories.length === 0}
				<Alert tone="info">
					Creá primero una categoría de gasto activa desde <a href="/categories">Categorías</a>.
				</Alert>
			{:else if availableExpenseCategories.length === 0}
				<Alert tone="info">Ya definiste un presupuesto para cada categoría activa en {form.currency}.</Alert>
			{:else}
				<form class="account-form" onsubmit={handleCreate}>
					<div class="form-field">
						<label for="budget-category">Categoría de gasto</label>
						<select id="budget-category" value={form.categoryId} onchange={handleFormCategoryChange} disabled={submitting || mutatingId !== null}>
							{#each availableExpenseCategories as category (category.id)}
								<option value={category.id}>{category.name}</option>
							{/each}
						</select>
					</div>

					<div class="form-grid">
						<div class="form-field">
							<label for="budget-currency">Moneda</label>
							<select id="budget-currency" value={form.currency} onchange={handleFormCurrencyChange} disabled={submitting || mutatingId !== null}>
								{#each currencies as currency}
									<option value={currency}>{currency}</option>
								{/each}
							</select>
							<small class="field-hint">PEN y USD se administran por separado.</small>
						</div>

						<div class="form-field">
							<label for="budget-amount">Límite mensual</label>
							<input id="budget-amount" bind:value={form.amount} inputmode="decimal" placeholder="0.00" autocomplete="off" disabled={submitting || mutatingId !== null} />
						</div>
					</div>

					{#if formError}
						<p class="error-message" role="alert">{formError}</p>
					{/if}

					<div class="form-actions">
						<Button class="primary-button" type="submit" disabled={submitting || mutatingId !== null || form.categoryId === 0}>
							{submitting ? 'Guardando presupuesto…' : 'Crear presupuesto'}
						</Button>
					</div>
				</form>
			{/if}
		</Surface>

		<Surface as="section" class="accounts-panel catalog-list-panel budgets-list-panel" aria-labelledby="budgets-list-title">
			<div class="section-heading">
				<h2 id="budgets-list-title">Presupuestos de {monthLabel}</h2>
				<p class="muted-text">El gasto se calcula con movimientos confirmados de la misma categoría y moneda.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando presupuestos…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<Button variant="secondary" class="secondary-button" type="button" onclick={() => void loadBudgetData(selectedMonth)}>Reintentar</Button>
				</div>
			{:else if budgets.length === 0}
				<p class="empty-state">No hay presupuestos definidos para este mes.</p>
			{:else}
				<ul class="account-list budget-list">
					{#each budgets as budget (budget.id)}
						{@const category = getCategory(budget.category_id)}
						{@const item = getProgress(budget)}
						<li class="account-card budget-card" class:budget-card-readonly={isReadOnly(budget)} class:budget-card-archived={category?.is_archived}>
							{#if editingId === budget.id}
								<form class="account-edit-form" aria-label={`Editar presupuesto de ${category?.name ?? 'categoría'}`} onsubmit={(event) => handleUpdate(event, budget.id)}>
									<div class="account-edit-heading">
										<strong>Editar presupuesto</strong>
										<span>{category?.name ?? 'Categoría no disponible'} · {budget.currency}</span>
									</div>
									<div class="form-field">
										<label for={`edit-budget-amount-${budget.id}`}>Límite mensual</label>
										<input id={`edit-budget-amount-${budget.id}`} bind:value={editingForm.amount} inputmode="decimal" autocomplete="off" disabled={mutatingId !== null} />
									</div>
									{#if editingError}
										<p class="inline-error" role="alert">{editingError}</p>
									{/if}
									<div class="account-actions" aria-label={`Acciones para ${category?.name ?? 'presupuesto'}`}>
										<Button class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>
											{mutatingId === budget.id ? 'Guardando…' : 'Guardar cambios'}
										</Button>
										<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>Cancelar</Button>
									</div>
								</form>
							{:else}
								<div class="budget-card-header">
									<div class="account-identity">
										<strong>{category?.name ?? 'Categoría no disponible'}</strong>
										<div class="account-labels">
											<span class="account-type-badge">{budget.currency}</span>
											{#if category?.is_archived}
												<span class="account-status-badge">Archivada</span>
											{/if}
											<span class="budget-status-badge budget-status-badge--{item?.status ?? 'incomplete'}">{statusLabel(item)}</span>
										</div>
									</div>
								</div>

								{#if item}
									<div class="budget-metrics">
										<div><span>Límite</span><strong>{budget.currency} {item.budgetAmount}</strong></div>
										<div><span>Gastado</span><strong>{budget.currency} {item.spentAmount}</strong></div>
										<div>
											<span>{item.status === 'exceeded' ? 'Exceso' : 'Disponible'}</span>
											<strong>{item.coverageComplete ? `${budget.currency} ${item.status === 'exceeded' ? item.excessAmount : item.remainingAmount}` : 'No disponible'}</strong>
										</div>
									</div>

									{#if item.coverageComplete}
										<div class="budget-progress" aria-label={`${item.percentage}% del presupuesto consumido`}>
											<div class="budget-progress-track" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow={progressWidth(item)}>
												<span class="budget-progress-fill budget-progress-fill--{item.status}" style={`--budget-progress-width: ${progressWidth(item)}%`}></span>
											</div>
											<span class="budget-progress-label">{item.percentage}% consumido</span>
										</div>
									{:else}
										<p class="budget-coverage-note">Cobertura incompleta: {item.budgetedMonths} de {item.periodMonths} meses tienen presupuesto.</p>
									{/if}
								{:else}
									<p class="budget-coverage-note">No hay avance disponible para este presupuesto.</p>
								{/if}

								{#if isReadOnly(budget)}
									<p class="budget-readonly-note">{category?.is_archived ? 'La categoría está archivada.' : 'El mes está cerrado.'} Este presupuesto es de solo lectura.</p>
								{:else}
									<div class="account-actions budget-actions" aria-label={`Acciones para ${category?.name ?? 'presupuesto'}`}>
										<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => startEditing(budget)} disabled={mutatingId !== null}>Editar</Button>
										<Button variant="secondary" class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(budget)} disabled={mutatingId !== null}>Eliminar</Button>
									</div>
								{/if}

								{#if mutationErrorId === budget.id && mutationError}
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
