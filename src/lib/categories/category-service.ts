import { supabase } from '$lib/supabase/client';
import { categoryTypes, type Category, type CategoryInput, type CategoryServiceResult } from './types';

const categorySelect =
	'id, user_id, name, type, is_archived, created_at, movement_count, budget_count, subscription_count, active_subscription_count';
const categoryWriteSelect = 'id';

export async function listCategories(): Promise<CategoryServiceResult<Category[]>> {
	const { data, error } = await supabase
		.from('category_usage')
		.select(categorySelect)
		.order('is_archived', { ascending: true })
		.order('name', { ascending: true });

	if (error) {
		return { data: null, error: 'No se pudieron cargar las categorías. Intentá nuevamente.' };
	}

	return { data: (data ?? []).map(normalizeCategory), error: null };
}

export async function createCategory(
	input: CategoryInput
): Promise<CategoryServiceResult<Category>> {
	const validationError = validateCategoryInput(input);
	if (validationError) return { data: null, error: validationError };

	const sessionError = await getSessionError('crear');
	if (sessionError) return { data: null, error: sessionError };

	const { data: userData } = await supabase.auth.getUser();
	const { data, error } = await supabase
		.from('categories')
		.insert({
			user_id: userData.user!.id,
			name: input.name.trim(),
			type: input.type
		})
		.select(categoryWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translateCategoryError(error, 'crear') };
	}

	return getCategoryById(data.id, 'crear');
}

export async function updateCategory(
	categoryId: number,
	input: CategoryInput
): Promise<CategoryServiceResult<Category>> {
	const validationError = validateCategoryInput(input);
	if (validationError) return { data: null, error: validationError };

	const sessionError = await getSessionError('actualizar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('categories')
		.update({ name: input.name.trim(), type: input.type })
		.eq('id', categoryId)
		.select(categoryWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translateCategoryError(error, 'actualizar') };
	}

	return getCategoryById(data.id, 'actualizar');
}

export async function setCategoryArchived(
	categoryId: number,
	isArchived: boolean
): Promise<CategoryServiceResult<Category>> {
	const sessionError = await getSessionError(isArchived ? 'archivar' : 'reactivar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('categories')
		.update({ is_archived: isArchived })
		.eq('id', categoryId)
		.select(categoryWriteSelect)
		.single();

	if (error) {
		return { data: null, error: translateCategoryError(error, isArchived ? 'archivar' : 'reactivar') };
	}

	return getCategoryById(data.id, isArchived ? 'archivar' : 'reactivar');
}

export async function deleteCategory(categoryId: number): Promise<CategoryServiceResult<null>> {
	const sessionError = await getSessionError('eliminar');
	if (sessionError) return { data: null, error: sessionError };

	const { data, error } = await supabase
		.from('categories')
		.delete()
		.eq('id', categoryId)
		.select('id')
		.single();

	if (error || !data) {
		return {
			data: null,
			error: error ? translateCategoryError(error, 'eliminar') : 'No se pudo eliminar la categoría. Intentá nuevamente.'
		};
	}

	return { data: null, error: null };
}

type CategoryRow = Omit<
	Category,
	'id' | 'movement_count' | 'budget_count' | 'subscription_count' | 'active_subscription_count'
> & {
	id: number | string;
	movement_count: number | string;
	budget_count: number | string;
	subscription_count: number | string;
	active_subscription_count: number | string;
};

function normalizeCategory(row: CategoryRow): Category {
	return {
		...row,
		id: Number(row.id),
		movement_count: Number(row.movement_count),
		budget_count: Number(row.budget_count),
		subscription_count: Number(row.subscription_count),
		active_subscription_count: Number(row.active_subscription_count)
	};
}

async function getCategoryById(
	categoryId: number,
	action: string
): Promise<CategoryServiceResult<Category>> {
	const { data, error } = await supabase
		.from('category_usage')
		.select(categorySelect)
		.eq('id', categoryId)
		.single();

	if (error || !data) {
		return { data: null, error: `No se pudo ${action} la categoría. Intentá nuevamente.` };
	}

	return { data: normalizeCategory(data), error: null };
}

function validateCategoryInput(input: CategoryInput): string | null {
	if (!input.name.trim()) return 'Ingresá un nombre para la categoría.';
	if (!categoryTypes.includes(input.type)) return 'Seleccioná un tipo de categoría válido.';
	return null;
}

async function getSessionError(action: string): Promise<string | null> {
	const { data, error } = await supabase.auth.getUser();
	return error || !data.user ? `No hay una sesión válida para ${action} la categoría.` : null;
}

function translateCategoryError(
	error: { code?: string; message?: string },
	action: string
): string {
	if (error.code === '23505' && error.message?.includes('categories_user_type_name_unique_idx')) {
		return action === 'actualizar'
			? 'Ya existe otra categoría con ese nombre y tipo.'
			: 'Ya existe una categoría con ese nombre y tipo.';
	}

	if (error.message?.includes('CATEGORY_HAS_MOVEMENTS')) {
		return action === 'eliminar'
			? 'No se puede eliminar una categoría que tiene movimientos.'
			: 'No se puede cambiar el tipo de una categoría que tiene movimientos.';
	}

	if (error.message?.includes('CATEGORY_HAS_BUDGETS')) {
		return action === 'eliminar'
			? 'No se puede eliminar una categoría que tiene presupuestos.'
			: 'No se puede cambiar el tipo de una categoría que tiene presupuestos.';
	}

	if (error.message?.includes('CATEGORY_HAS_ACTIVE_SUBSCRIPTIONS')) {
		return 'No se puede archivar una categoría que tiene suscripciones activas.';
	}

	if (error.message?.includes('CATEGORY_HAS_SUBSCRIPTIONS')) {
		return action === 'eliminar'
			? 'No se puede eliminar una categoría que tiene suscripciones vinculadas.'
			: 'No se puede cambiar el tipo de una categoría que tiene suscripciones vinculadas.';
	}

	return `No se pudo ${action} la categoría. Intentá nuevamente.`;
}
