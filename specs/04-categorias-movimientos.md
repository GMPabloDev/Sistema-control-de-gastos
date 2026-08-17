# SPEC 04 — Categorías de movimientos

> **Status:** Implementado
> **Depends on:** SPEC 03
> **Date:** 2026-08-17
> **Objective:** Permitir gestionar categorías personales y exigir una categoría compatible en cada ingreso o gasto.

## Scope

**In:**

- Catálogo personal de categorías con nombre, tipo `income` o `expense`, estado activo o archivado y gestión completa en la ruta protegida `/categories`.
- Creación, listado, edición de nombre y tipo, archivo, reactivación y eliminación confirmada de categorías sin movimientos.
- Unicidad del nombre por usuario y tipo sin distinguir mayúsculas de minúsculas.
- Asignación obligatoria de una categoría a cada movimiento; la categoría debe pertenecer al mismo usuario, coincidir con el tipo del movimiento y estar activa al crearla o cambiar la asignación.
- Conservación de la categoría histórica cuando se archive: permanece visible y puede mantenerse al corregir otros datos del movimiento.
- Protección de categorías usadas: nombre y estado de archivo siguen siendo editables, pero el tipo y la eliminación permanente quedan bloqueados.
- Estados visibles de carga, vacío, envío y error tanto para el catálogo como para su integración con movimientos.

**Out of scope:**

- Categorías predefinidas, creación automática o datos iniciales.
- Colores, iconos, jerarquías, subcategorías, etiquetas o más de una categoría por movimiento.
- Filtros, búsqueda, reportes, presupuestos o agregaciones por categoría.
- Recuperación de categorías eliminadas o auditoría de cambios.

## Contracts and data

- Una migración imperativa versionada en `supabase/migrations/`, creada mediante Supabase CLI, agregará `public.categories` con este contrato:
  - `id bigint generated always as identity primary key`.
  - `user_id uuid not null references auth.users(id) on delete cascade`.
  - `name text not null`, persistido sin espacios exteriores y no vacío.
  - `type text not null`, limitado a `income` y `expense`.
  - `is_archived boolean not null default false`.
  - `created_at timestamptz not null default now()`.
- Un índice único sobre `(user_id, type, lower(name))` impedirá nombres repetidos para un mismo tipo y permitirá reutilizar el mismo nombre entre ingresos y gastos. Los índices del catálogo comenzarán por `user_id` para acompañar RLS y sus patrones de listado.
- `public.categories` tendrá RLS habilitado y políticas separadas de `select`, `insert`, `update` y `delete` para `authenticated`, basadas en `(select auth.uid()) = user_id`; `update` incluirá `using` y `with check`. `anon` no tendrá privilegios y `authenticated` recibirá únicamente los privilegios de tabla y secuencia necesarios.
- Una segunda migración agregará `movements.category_id bigint not null`. No habrá backfill ni categorías automáticas porque los movimientos de desarrollo fueron eliminados antes de esta spec; la implementación verificará que no existan filas antes de aplicar la obligatoriedad y se detendrá si esa precondición dejó de cumplirse.
- Una clave candidata de `categories` y una clave foránea compuesta desde `movements` garantizarán en PostgreSQL que `category_id`, `user_id` y `type` pertenezcan a la misma categoría. La relación usará `on delete restrict`, impedirá cambiar el tipo de una categoría usada y tendrá un índice correspondiente en `movements`.
- La validación de escritura de movimientos rechazará una categoría archivada al crear un movimiento o al cambiar su categoría o tipo. Una edición que mantenga la categoría y el tipo actuales podrá conservar una categoría archivada.
- `public.category_usage` será una vista con `security_invoker = true` que expondrá cada categoría con `movement_count`; tendrá `select` solo para `authenticated` y respetará el RLS de las tablas subyacentes.
- `src/lib/categories/types.ts` definirá `Category`, `CategoryInput` y los resultados del servicio. `src/lib/categories/category-service.ts` encapsulará listado y CRUD, obtendrá el usuario autenticado sin aceptar `user_id` desde formularios, normalizará el nombre y traducirá errores de unicidad, uso, propiedad y sesión.
- `src/lib/movements/types.ts` incorporará `category_id` y `categoryId`; `src/lib/movements/movement-service.ts` enviará y devolverá la categoría y traducirá las nuevas restricciones sin sustituir las garantías de base de datos.

## Implementation plan

### Phase 1 — Catálogo personal de categorías

1. Crear mediante Supabase CLI una migración imperativa bajo `supabase/migrations/` para `public.categories`, sus restricciones, índices, RLS, políticas y privilegios explícitos para la Data API.
2. Crear `src/lib/categories/types.ts` y `src/lib/categories/category-service.ts` con listado y operaciones de creación, edición, archivo, reactivación y eliminación, validación local proporcional y traducción de errores.
3. Crear `src/routes/(protected)/categories/+page.svelte` con carga y reintento, estado vacío, formulario, listado de activas y archivadas, edición y eliminación confirmada; extender `src/routes/(protected)/+layout.svelte` con la navegación a `/categories` y ajustar `src/routes/layout.css` reutilizando los patrones visuales existentes.

### Phase 2 — Categoría obligatoria en movimientos

1. Crear mediante Supabase CLI una segunda migración imperativa que verifique la ausencia de movimientos, agregue `movements.category_id` obligatorio, la relación compuesta e índices, adapte la validación de movimientos y exponga `public.category_usage` con `security_invoker = true` y privilegios mínimos.
2. Extender `src/lib/categories/types.ts`, `src/lib/categories/category-service.ts`, `src/lib/movements/types.ts` y `src/lib/movements/movement-service.ts` para incorporar `movement_count`, proteger categorías usadas y exigir una categoría propia, activa y compatible en cada escritura.
3. Actualizar `src/routes/(protected)/categories/+page.svelte` para reflejar las protecciones por uso y `src/routes/(protected)/movements/+page.svelte` para cargar categorías, seleccionarlas según el tipo, conservar asignaciones archivadas válidas y mostrar la categoría en el historial; completar los ajustes necesarios en `src/routes/layout.css` y validar con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración crea `public.categories` con los campos, restricciones, índices y privilegios definidos y puede aplicarse sin errores sobre el esquema implementado por SPEC 03.
- [ ] [Phase 1] Un usuario autenticado solo puede leer y mutar sus categorías; otro usuario y `anon` no pueden acceder a ellas. (MANUAL)
- [ ] [Phase 1] `/categories` muestra carga y luego el catálogo o un estado vacío; un fallo muestra un error con reintento.
- [ ] [Phase 1] El usuario puede crear y editar categorías de ingreso o gasto, y no puede repetir para el mismo tipo un nombre que solo difiera en mayúsculas, minúsculas o espacios exteriores.
- [ ] [Phase 1] El usuario puede archivar y reactivar una categoría, y la eliminación permanente solo ocurre después de una confirmación explícita; cancelar no modifica datos.
- [ ] [Phase 2] La migración comprueba que no existan movimientos previos, no crea categorías predeterminadas y deja `movements.category_id` como obligatorio.
- [ ] [Phase 2] PostgreSQL rechaza movimientos sin categoría, con una categoría ajena, de tipo distinto o archivada al crear o cambiar la asignación.
- [ ] [Phase 2] Una categoría con movimientos puede renombrarse, archivarse y reactivarse, pero no cambiar de tipo ni eliminarse; una categoría sin movimientos conserva todas esas operaciones.
- [ ] [Phase 2] Al crear un movimiento, el selector solo ofrece categorías activas del tipo elegido; sin una categoría compatible, el envío queda deshabilitado y se ofrece acceso a `/categories`.
- [ ] [Phase 2] Cambiar el tipo de un movimiento exige seleccionar una categoría activa del nuevo tipo y una combinación inválida conserva el último estado confirmado con un error comprensible.
- [ ] [Phase 2] Al editar otros datos, un movimiento puede conservar su categoría archivada actual, que se identifica como archivada y no se ofrece para movimientos nuevos ni para otras reasignaciones.
- [ ] [Phase 2] Cada elemento del historial de `/movements` muestra el nombre de su categoría y todas las mutaciones actualizan la interfaz únicamente después de la confirmación de Supabase.
- [ ] [Final] La navegación, formularios, estados, confirmaciones y acciones pueden usarse con teclado, ratón y controles táctiles, conservan foco visible y no producen desplazamiento horizontal a 320 px ni en escritorio.
- [ ] [Final] La solución no introduce SSR, rutas de servidor, dependencias nuevas, categorías automáticas, múltiples categorías por movimiento ni funcionalidades de reportes o presupuestos.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Las categorías son personales y administradas por el usuario; no se crean valores iniciales ni un catálogo global.
- Cada movimiento requiere exactamente una categoría y el tipo se valida en PostgreSQL para impedir combinaciones incoherentes fuera de la interfaz.
- El mismo nombre puede existir una vez para ingresos y otra para gastos, pero no duplicarse dentro del mismo tipo.
- Archivar conserva el historial y evita nuevas asignaciones; eliminar queda reservado a categorías sin movimientos.
- El tipo puede corregirse mientras la categoría no tenga movimientos. Una vez usada, queda protegido para no invalidar el historial, mientras nombre y archivo continúan editables.
- La gestión vive en `/categories`; `/movements` solo selecciona y muestra categorías para mantener separadas ambas responsabilidades.

## Risks

- La obligatoriedad se apoya en que el entorno de desarrollo no contiene movimientos. La migración debe abortar claramente si aparecen filas antes de aplicar `not null`, en lugar de inventar una categoría o alterar datos sin decisión del usuario.
- Cambiar tipo y categoría durante la edición puede dejar una selección temporal incompatible en la interfaz; el formulario debe restablecerla y la base de datos conservará la última defensa.
