<script lang="ts">
	import { onMount } from 'svelte';
	import ConfirmDialog from '$lib/components/operations/ConfirmDialog.svelte';
	import Button from '$lib/components/ui/Button.svelte';
	import Surface from '$lib/components/ui/Surface.svelte';
	import {
		createCategory,
		deleteCategory,
		listCategories,
		setCategoryArchived,
		updateCategory
	} from '$lib/categories/category-service';
	import {
		categoryTypes,
		type Category,
		type CategoryInput,
		type CategoryType
	} from '$lib/categories/types';

	let categories = $state<Category[]>([]);
	let loading = $state(true);
	let loadError = $state<string | null>(null);
	let formError = $state<string | null>(null);
	let submitting = $state(false);
	let editingId = $state<number | null>(null);
	let editingForm = $state<CategoryInput>(createEmptyForm());
	let editingError = $state<string | null>(null);
	let mutatingId = $state<number | null>(null);
	let mutationErrorId = $state<number | null>(null);
	let mutationError = $state<string | null>(null);
	let deleteDialogOpen = $state(false);
	let categoryPendingDelete = $state<Category | null>(null);
	let form = $state<CategoryInput>(createEmptyForm());

	let activeCategories = $derived(categories.filter((category) => !category.is_archived));
	let archivedCategories = $derived(categories.filter((category) => category.is_archived));

	onMount(() => {
		void loadCategories();
	});

	async function loadCategories() {
		loading = true;
		loadError = null;

		const result = await listCategories();
		if (result.error) {
			loadError = result.error;
			categories = [];
		} else {
			categories = result.data ?? [];
		}

		loading = false;
	}

	async function handleCreate(event: SubmitEvent) {
		event.preventDefault();
		if (submitting || mutatingId !== null) return;

		submitting = true;
		formError = null;

		const result = await createCategory(form);
		if (result.error) {
			formError = result.error;
		} else if (result.data) {
			categories = [...categories, result.data].sort(compareCategories);
			form = createEmptyForm();
		}

		submitting = false;
	}

	function startEditing(category: Category) {
		clearMutationError();
		editingId = category.id;
		editingError = null;
		editingForm.name = category.name;
		editingForm.type = category.type;
	}

	function cancelEditing() {
		editingId = null;
		editingError = null;
	}

	async function handleUpdate(event: SubmitEvent, categoryId: number) {
		event.preventDefault();
		if (mutatingId !== null) return;

		mutatingId = categoryId;
		editingError = null;
		clearMutationError();

		const result = await updateCategory(categoryId, editingForm);
		if (result.error) {
			editingError = result.error;
		} else if (result.data) {
			replaceCategory(result.data);
			editingId = null;
		}

		mutatingId = null;
	}

	async function handleArchive(category: Category) {
		if (mutatingId !== null) return;

		mutatingId = category.id;
		clearMutationError();
		const result = await setCategoryArchived(category.id, !category.is_archived);
		if (result.error) {
			setMutationError(category.id, result.error);
		} else if (result.data) {
			replaceCategory(result.data);
		}

		mutatingId = null;
	}

	function openDeleteDialog(category: Category) {
		if (mutatingId !== null || deleteDialogOpen) return;

		categoryPendingDelete = category;
		deleteDialogOpen = true;
	}

	function closeDeleteDialog() {
		deleteDialogOpen = false;
	}

	function handleDeleteDialogClose() {
		categoryPendingDelete = null;
	}

	async function confirmDelete() {
		const category = categoryPendingDelete;
		if (!category || mutatingId !== null) return;

		closeDeleteDialog();
		mutatingId = category.id;
		clearMutationError();
		const result = await deleteCategory(category.id);
		if (result.error) {
			setMutationError(category.id, result.error);
		} else {
			categories = categories.filter((item) => item.id !== category.id);
			if (editingId === category.id) editingId = null;
		}

		mutatingId = null;
	}

	function replaceCategory(updatedCategory: Category) {
		categories = categories
			.map((category) => (category.id === updatedCategory.id ? updatedCategory : category))
			.sort(compareCategories);
	}

	function setMutationError(categoryId: number, error: string) {
		mutationErrorId = categoryId;
		mutationError = error;
	}

	function clearMutationError() {
		mutationErrorId = null;
		mutationError = null;
	}

	function createEmptyForm(): CategoryInput {
		return { name: '', type: 'expense' };
	}

	function compareCategories(left: Category, right: Category) {
		if (left.is_archived !== right.is_archived) return left.is_archived ? 1 : -1;
		return left.name.localeCompare(right.name);
	}

	function categoryTypeLabel(type: CategoryType) {
		return type === 'income' ? 'Ingreso' : 'Gasto';
	}
</script>

{#snippet categoryCard(category: Category)}
	<li class="account-card" class:account-card-editing={editingId === category.id} class:is-archived={category.is_archived}>
		{#if editingId === category.id}
			<form class="account-edit-form" aria-label={`Editar categoría ${category.name}`} onsubmit={(event) => handleUpdate(event, category.id)}>
				<div class="account-edit-heading">
					<strong>Editar categoría</strong>
					<span>{category.name}</span>
				</div>

				<div class="form-field">
					<label for={`edit-category-name-${category.id}`}>Nombre</label>
					<input id={`edit-category-name-${category.id}`} bind:value={editingForm.name} autocomplete="off" />
				</div>

				<div class="form-field">
					<label for={`edit-category-type-${category.id}`}>Tipo</label>
					<select
						id={`edit-category-type-${category.id}`}
						bind:value={editingForm.type}
						disabled={category.movement_count > 0 || category.budget_count > 0 || category.subscription_count > 0 || mutatingId !== null}
					>
						{#each categoryTypes as type}
							<option value={type}>{categoryTypeLabel(type)}</option>
						{/each}
					</select>
				</div>

				{#if category.movement_count > 0 || category.budget_count > 0 || category.subscription_count > 0}
					<p class="account-protection-note">
						{#if category.movement_count > 0}
							Tienes {category.movement_count} movimiento{category.movement_count === 1 ? '' : 's'}.
						{/if}
						{#if category.budget_count > 0}
							{category.movement_count > 0 ? ' ' : ''}
							Tienes {category.budget_count} presupuesto{category.budget_count === 1 ? '' : 's'}.
						{/if}
						{#if category.subscription_count > 0}
							{category.movement_count > 0 || category.budget_count > 0 ? ' ' : ''}
							Tienes {category.subscription_count} suscripción{category.subscription_count === 1 ? '' : 'es'} vinculada{category.subscription_count === 1 ? '' : 's'}.
						{/if}
						El tipo y la eliminación están protegidos.
					</p>
				{/if}

				{#if editingError}
					<p class="inline-error" role="alert">{editingError}</p>
				{/if}

				<div class="account-actions" aria-label={`Acciones para ${category.name}`}>
					<Button class="primary-button compact-button" type="submit" disabled={mutatingId !== null}>
						{mutatingId === category.id ? 'Guardando…' : 'Guardar cambios'}
					</Button>
					<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={cancelEditing} disabled={mutatingId !== null}>
						Cancelar
					</Button>
				</div>
			</form>
		{:else}
			<div class="account-card-content">
				<div class="account-identity">
					<strong>{category.name}</strong>
					<div class="account-labels">
						<span
							class:category-type-income={category.type === 'income'}
							class:category-type-expense={category.type === 'expense'}
							class="account-type-badge"
						>
							{categoryTypeLabel(category.type)}
						</span>
						{#if category.is_archived}
							<span class="account-status-badge"><span aria-hidden="true">●</span> Archivada</span>
						{/if}
						{#if category.movement_count > 0}
							<span class="account-status-badge">{category.movement_count} movimiento{category.movement_count === 1 ? '' : 's'}</span>
						{/if}
						{#if category.budget_count > 0}
							<span class="account-status-badge">{category.budget_count} presupuesto{category.budget_count === 1 ? '' : 's'}</span>
						{/if}
						{#if category.subscription_count > 0}
							<span class="account-status-badge">{category.subscription_count} suscripción{category.subscription_count === 1 ? '' : 'es'}</span>
						{/if}
					</div>
				</div>
			</div>

			<div class="account-actions" aria-label={`Acciones para ${category.name}`}>
				<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => startEditing(category)} disabled={mutatingId !== null}>
					Editar
				</Button>
				<Button variant="secondary" class="secondary-button compact-button" type="button" onclick={() => void handleArchive(category)} disabled={mutatingId !== null || category.active_subscription_count > 0}>
					{category.is_archived ? 'Reactivar' : 'Archivar'}
				</Button>
				{#if category.movement_count === 0 && category.budget_count === 0 && category.subscription_count === 0}
					<Button variant="secondary" class="danger-button compact-button" type="button" onclick={() => openDeleteDialog(category)} disabled={mutatingId !== null}>
						Eliminar
					</Button>
				{/if}
			</div>

			{#if mutationErrorId === category.id && mutationError}
				<p class="inline-error" role="alert">{mutationError}</p>
			{/if}
		{/if}
	</li>
{/snippet}

<ConfirmDialog
	bind:open={deleteDialogOpen}
	title="¿Eliminar esta categoría?"
	description={`La categoría ${categoryPendingDelete?.name ?? ''} se eliminará permanentemente.`}
	confirmLabel="Eliminar categoría"
	confirming={mutatingId === categoryPendingDelete?.id}
	onconfirm={() => void confirmDelete()}
	onclose={handleDeleteDialogClose}
/>

<svelte:head>
	<title>Categorías | CashPT</title>
</svelte:head>


<main class="accounts-page categories-page catalog-page" aria-labelledby="categories-page-title">
	<header class="page-heading catalog-page-heading">
		<div>
			<p class="eyebrow">Catálogo operativo</p>
			<h1 id="categories-page-title">Categorías</h1>
			<p class="muted-text">Organiza tus ingresos y gastos con categorías personales.</p>
		</div>
	</header>

	<div class="catalog-summary" aria-label="Resumen de categorías">
		<div class="catalog-summary-item">
			<span>Activas</span>
			<strong>{activeCategories.length}</strong>
		</div>
		<div class="catalog-summary-item">
			<span>Archivadas</span>
			<strong>{archivedCategories.length}</strong>
		</div>
	</div>

	<div class="accounts-content">
		<Surface as="section" class="accounts-panel catalog-create-panel" aria-labelledby="create-category-title">
			<div class="section-heading">
				<h2 id="create-category-title">Nueva categoría</h2>
				<p class="muted-text">Usa nombres claros para clasificar tus ingresos y gastos.</p>
			</div>

			<form class="account-form" onsubmit={handleCreate}>
				<div class="form-field">
					<label for="category-name">Nombre</label>
					<input id="category-name" bind:value={form.name} autocomplete="off" />
				</div>

				<div class="form-field">
					<label for="category-type">Tipo</label>
					<select id="category-type" bind:value={form.type}>
						{#each categoryTypes as type}
							<option value={type}>{categoryTypeLabel(type)}</option>
						{/each}
					</select>
				</div>

				{#if formError}
					<p class="error-message" role="alert">{formError}</p>
				{/if}

				<div class="form-actions">
					<Button class="primary-button" type="submit" disabled={submitting || mutatingId !== null}>
						{submitting ? 'Creando categoría…' : 'Crear categoría'}
					</Button>
				</div>
			</form>
		</Surface>

		<Surface as="section" class="accounts-panel catalog-list-panel" aria-labelledby="categories-title">
			<div class="section-heading">
				<h2 id="categories-title">Tus categorías</h2>
				<p class="muted-text">Las categorías archivadas se conservan para el historial.</p>
			</div>

			{#if loading}
				<p class="page-state" aria-live="polite">Cargando categorías…</p>
			{:else if loadError}
				<div class="state-block">
					<p class="error-message" role="alert">{loadError}</p>
					<Button variant="secondary" class="secondary-button" type="button" onclick={() => void loadCategories()}>Reintentar</Button>
				</div>
			{:else}
				<div class="account-groups">
					<section class="account-group" aria-labelledby="active-categories-title">
						<div class="group-heading">
							<h3 id="active-categories-title">Activas</h3>
							<span aria-label={`${activeCategories.length} categorías activas`}>{activeCategories.length}</span>
						</div>

						{#if activeCategories.length === 0}
							<p class="empty-state">Todavía no tienes categorías activas.</p>
						{:else}
							<ul class="account-list">
								{#each activeCategories as category (category.id)}
									{@render categoryCard(category)}
								{/each}
							</ul>
						{/if}
					</section>

					<section class="account-group" aria-labelledby="archived-categories-title">
						<div class="group-heading">
							<h3 id="archived-categories-title">Archivadas</h3>
							<span aria-label={`${archivedCategories.length} categorías archivadas`}>{archivedCategories.length}</span>
						</div>

						{#if archivedCategories.length === 0}
							<p class="empty-state">No tienes categorías archivadas.</p>
						{:else}
							<ul class="account-list">
								{#each archivedCategories as category (category.id)}
									{@render categoryCard(category)}
								{/each}
							</ul>
						{/if}
					</section>
				</div>
			{/if}
		</Surface>
	</div>
</main>
