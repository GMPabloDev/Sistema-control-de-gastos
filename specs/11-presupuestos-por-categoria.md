# SPEC 11 — Presupuestos por categoría

> **Status:** Implementado
> **Depends on:** SPEC 09
> **Date:** 2026-08-19
> **Objective:** Permitir planificar límites mensuales por categoría de gasto y moneda, gestionar su historial y comparar el gasto confirmado con el presupuesto en `/budgets`, Inicio y Reportes.

## Scope

**In:**

- Un presupuesto personal por combinación de categoría `expense`, moneda `PEN` o `USD` y mes calendario, con importe positivo y sin conversión entre monedas.
- Gestión en la nueva ruta protegida `/budgets`, con selección de mes, creación, edición y eliminación para el mes actual o meses futuros, y consulta de meses anteriores en modo de solo lectura.
- Cálculo dinámico del gasto confirmado desde movimientos `expense`, según `occurred_on`, categoría y moneda de la cuenta; crear, editar o eliminar un movimiento recalcula el avance sin snapshots.
- Seguimiento por categoría con presupuesto, gasto, restante o exceso y porcentaje consumido; el sobrante no se acumula al mes siguiente.
- Resumen del mes actual en `/` usando el presupuesto mensual completo frente al gasto acumulado hasta hoy.
- Integración en `/reports` para el período seleccionado, prorrateando por días los presupuestos de meses parciales y sumando los importes resultantes cuando el rango abarca varios meses.
- Conservación del historial asociado a categorías archivadas y protección de categorías con presupuestos frente al cambio de tipo o eliminación.
- Estados visibles de carga, vacío, envío, error, cobertura incompleta y reintento, con presentación accesible y adaptable.

**Out of scope:**

- Presupuestos de ingresos, límites globales sin categoría, subcategorías o más de un presupuesto para la misma categoría, moneda y mes.
- Rollover, fondos acumulables, redistribución automática, recurrencia, copia automática entre meses o recomendaciones de importes.
- Notificaciones push, correo, tareas programadas, alertas persistentes o umbrales configurables.
- Conversión de moneda, tipo de cambio o consolidación de PEN y USD.
- Proyecciones de cierre, comparación contra presupuestos de otros períodos o modificación de presupuestos de meses pasados.
- Contabilizar transferencias, saldos iniciales o canales de pago como gasto.

## Contracts and data

- Una migración imperativa versionada en `supabase/migrations/`, creada mediante Supabase CLI, agregará `public.category_budgets` con este contrato:
  - `id bigint generated always as identity primary key`.
  - `user_id uuid not null references auth.users(id) on delete cascade`.
  - `category_id bigint not null`.
  - `category_type text not null default 'expense'`, limitado a `expense` y usado junto con `category_id` y `user_id` para referenciar `categories(id, user_id, type)`.
  - `currency text not null`, limitado a `PEN` y `USD`.
  - `month_start date not null`, limitado al primer día de un mes calendario.
  - `amount numeric(14,2) not null`, mayor que cero.
  - `created_at timestamptz not null default now()`.
- Una restricción única sobre `(user_id, category_id, currency, month_start)` impedirá duplicados. La relación con categorías usará `on delete restrict`; las columnas de propiedad, relación y períodos consultados tendrán índices acordes con RLS y con las consultas reales.
- PostgreSQL rechazará `insert`, `update` y `delete` de presupuestos cuyo `month_start` sea anterior al primer día de `current_date`. Crear o modificar un presupuesto exigirá una categoría propia, activa y de tipo `expense`; archivar una categoría conservará sus presupuestos, pero impedirá mutarlos mientras siga archivada.
- `public.category_budgets` tendrá RLS habilitado y políticas separadas de `select`, `insert`, `update` y `delete` para `authenticated`, basadas en `(select auth.uid()) = user_id`; `update` incluirá `using` y `with check`. Se revocarán privilegios a `public` y `anon`, y `authenticated` recibirá solo los privilegios de tabla y secuencia necesarios.
- `public.category_usage`, `src/lib/categories/types.ts`, `src/lib/categories/category-service.ts` y `/categories` incorporarán `budget_count`: una categoría con movimientos o presupuestos podrá renombrarse, archivarse y reactivarse, pero no cambiar de tipo ni eliminarse.
- La migración actualizará `public.reset_app_data()` para truncar `category_budgets` antes de categorías y conservará su ejecución exclusiva para `service_role`.
- `public.get_budget_progress(start_date date, end_date date, prorate_partial_months boolean)` será una función `security invoker`, estable, con `search_path` vacío, sin `user_id` de entrada y ejecutable únicamente por `authenticated`. Rechazará fechas ausentes o invertidas y devolverá solo categorías que tengan al menos un presupuesto en los meses intersectados.
- La función agregará exclusivamente movimientos confirmados `expense` del rango inclusivo y devolverá por categoría y moneda: `category_id bigint`, `category_name text`, `currency text`, `budget_amount text`, `spent_amount text`, `budgeted_months integer`, `period_months integer` y `coverage_complete boolean`.
- Con `prorate_partial_months = false`, cada mes intersectado aportará su presupuesto completo; `/budgets` e Inicio usarán este modo. Con `true`, cada mes aportará `amount × días incluidos / días del mes`, redondeado a dos decimales antes de sumar; `/reports` usará este modo.
- `coverage_complete` será verdadero únicamente cuando la categoría y moneda tengan presupuesto en todos los meses intersectados. Con cobertura incompleta se mostrarán el gasto y el presupuesto conocido, pero no restante, porcentaje ni estado de exceso para el rango completo.
- Los importes monetarios se calcularán con `numeric` en PostgreSQL y se transportarán como strings de dos decimales. `src/lib/budgets/budget-progress.ts` calculará restante, exceso y porcentaje a un decimal mediante enteros decimales, sin punto flotante monetario.
- `src/lib/budgets/types.ts` definirá `CategoryBudget`, `CategoryBudgetInput`, `BudgetProgressRow`, `BudgetProgress` y `BudgetServiceResult<T>`. `src/lib/budgets/budget-service.ts` encapsulará listado, CRUD y carga de avance, obtendrá el usuario autenticado sin aceptar `user_id` desde formularios y traducirá errores de duplicado, período cerrado, categoría, propiedad y sesión.

## Implementation plan

### Phase 1 — Persistencia y agregación presupuestaria

1. Crear mediante Supabase CLI una migración imperativa bajo `supabase/migrations/` para `public.category_budgets`, sus restricciones, relación compuesta con categorías, índices, RLS, políticas y privilegios mínimos.
2. Extender `public.category_usage` y las protecciones de categorías para contabilizar presupuestos, y actualizar `public.reset_app_data()` manteniendo aislada su ejecución con `service_role`.
3. Crear `public.get_budget_progress(date, date, boolean)` con agregación exacta, prorrateo inclusivo, cobertura mensual y aislamiento por usuario; verificar el plan real antes de agregar índices adicionales.

### Phase 2 — Contratos y lógica de presupuesto

1. Crear `src/lib/budgets/types.ts`, `src/lib/budgets/budget-service.ts` y `src/lib/budgets/budget-progress.ts` con validación de mes, categoría, moneda e importe, mutaciones confirmadas y cálculo exacto de restante, exceso y porcentaje.
2. Extender `src/lib/categories/types.ts` y `src/lib/categories/category-service.ts` con `budget_count` y traducción de las nuevas protecciones, sin cambiar las operaciones vigentes del catálogo.
3. Extender `src/lib/reports/types.ts` y `src/lib/reports/report-service.ts` para cargar el avance presupuestario como resultado independiente del reporte financiero y conservar datos financieros válidos si falla esa carga.

### Phase 3 — Gestión mensual en Presupuestos

1. Crear `src/routes/(protected)/budgets/+page.svelte` con mes actual inicial, navegación mensual, carga y reintento, estado vacío, formulario por categoría de gasto activa y moneda, y listado de presupuestos con avance confirmado.
2. Aplicar edición y eliminación confirmada solo al mes actual o futuro, mantener meses pasados y categorías archivadas en modo de solo lectura, y conservar el último estado confirmado durante errores o envíos pendientes.
3. Agregar `/budgets` a `src/lib/components/shell/navigation.ts` dentro de “Más”, extender `src/lib/components/ui/AppIcon.svelte` con su icono y ajustar `src/routes/layout.css` reutilizando los primitives y patrones operativos existentes.

### Phase 4 — Seguimiento en Inicio y Reportes

1. Crear `src/lib/components/budgets/BudgetProgressList.svelte` para presentar por moneda los importes exactos, porcentaje y estados disponible, agotado, excedido o cobertura incompleta sin depender solo del color.
2. Integrar en `src/routes/(protected)/+page.svelte` el presupuesto completo del mes actual frente al gasto hasta hoy, incluyendo categorías y monedas presupuestadas aunque todavía no tengan movimientos, con carga, error y reintento independientes del dashboard existente.
3. Integrar en `src/routes/(protected)/reports/+page.svelte` el presupuesto prorrateado del rango seleccionado para la moneda activa, sin sustituir el desglose actual de gastos y sin mostrar restante, porcentaje o exceso cuando la cobertura mensual sea incompleta.
4. Completar los ajustes responsive y accesibles en `src/routes/layout.css` y validar la integración con `bun test`, `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración crea `public.category_budgets` con importes exactos, primer día de mes, unicidad por usuario/categoría/moneda/mes, relación de gasto y los índices y privilegios definidos.
- [ ] [Phase 1] Un usuario autenticado solo puede leer y mutar sus presupuestos; otro usuario y `anon` no pueden acceder a ellos ni ejecutar la agregación. (MANUAL)
- [ ] [Phase 1] PostgreSQL rechaza presupuestos duplicados, no positivos, de categorías ajenas, de ingreso o archivadas, y cualquier mutación de un mes anterior al mes vigente de la base de datos.
- [ ] [Phase 1] Una categoría con presupuesto no puede cambiar de tipo ni eliminarse, pero puede renombrarse, archivarse y reactivarse; sus presupuestos históricos permanecen vinculados y usan el nombre vigente.
- [ ] [Phase 1] `get_budget_progress` excluye ingresos, transferencias y saldos iniciales, separa PEN y USD, incluye presupuestos con gasto cero y refleja inmediatamente altas, ediciones y eliminaciones de movimientos confirmados.
- [ ] [Phase 1] Para un rango parcial, cada presupuesto mensual se prorratea por días inclusivos y se redondea a dos decimales antes de sumarse; `coverage_complete` solo es verdadero si todos los meses intersectados tienen presupuesto.
- [ ] [Phase 1] `bun run clean` también elimina presupuestos sin debilitar RLS ni exponer `reset_app_data()` al cliente autenticado.
- [ ] [Phase 2] El servicio normaliza el importe como string de dos decimales, no acepta `user_id` desde la interfaz y traduce de forma comprensible errores de sesión, duplicado, categoría y período cerrado.
- [ ] [Phase 2] Restante, exceso y porcentaje a un decimal se derivan con aritmética decimal exacta; gasto igual al presupuesto produce estado agotado y gasto superior produce el exceso exacto.
- [ ] [Phase 2] La carga presupuestaria de reportes puede fallar o reintentarse sin ocultar el resumen, comparativas, categorías ni tendencias financieras disponibles.
- [ ] [Phase 3] `/budgets` carga inicialmente el mes actual y permite consultar meses anteriores y futuros mostrando el período efectivo, con estados de carga, vacío y error reintentable.
- [ ] [Phase 3] En el mes actual o futuro se puede crear un único presupuesto positivo por categoría de gasto activa y moneda, editar su importe y eliminarlo mediante confirmación explícita; las mutaciones solo aparecen tras confirmación de Supabase.
- [ ] [Phase 3] Los meses anteriores y presupuestos de categorías archivadas son de solo lectura y no presentan acciones mutables; una categoría sin presupuesto continúa disponible en PEN y USD de forma independiente.
- [ ] [Phase 3] `/budgets` es accesible desde la navegación de escritorio y desde “Más” en móvil sin desplazar los cuatro destinos principales de la barra inferior.
- [ ] [Phase 4] Inicio muestra por moneda cada categoría presupuestada del mes actual con límite mensual completo, gasto acumulado hasta hoy, restante o exceso y porcentaje, aunque el gasto sea cero.
- [ ] [Phase 4] Un fallo del presupuesto en Inicio no oculta el resumen, comparativas, rankings ni tendencia existentes y ofrece reintento independiente.
- [ ] [Phase 4] `/reports` conserva sus presets y rango personalizado y muestra, para la moneda seleccionada, el presupuesto proporcional al rango junto al gasto confirmado de las categorías presupuestadas.
- [ ] [Phase 4] Si una categoría y moneda carecen de presupuesto en algún mes intersectado, `/reports` identifica cobertura incompleta, muestra gasto y presupuesto conocido y omite restante, porcentaje y estado de exceso del rango.
- [ ] [Final] PEN y USD nunca se convierten ni consolidan, el sobrante no pasa al mes siguiente y no se contabilizan ingresos, transferencias, saldos iniciales ni canales de pago como consumo presupuestario.
- [ ] [Final] Formularios, navegación mensual, progreso, estados y confirmaciones son operables con teclado, lector de pantalla y controles táctiles, mantienen foco visible y no producen desplazamiento horizontal a `320px`, `768px`, `1024px` ni `1280px`. (MANUAL)
- [ ] [Final] La solución conserva SvelteKit como aplicación cliente sin SSR ni rutas de servidor y no añade dependencias, tareas programadas, notificaciones ni persistencia fuera de Supabase.
- [ ] [Final] `bun test`, `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Cada presupuesto pertenece a un mes concreto en lugar de repetirse automáticamente, para conservar el importe que se planificó en cada período sin versionado implícito.
- Categoría y moneda forman parte de la identidad porque una misma categoría puede registrar gastos en cuentas PEN y USD y esos importes no son comparables sin tipo de cambio.
- Los meses cerrados son de solo lectura; el presupuesto es planificación y no debe reescribirse después de conocer el resultado, mientras los movimientos históricos siguen siendo corregibles y recalculan el gasto observado.
- Inicio compara el gasto hasta hoy con el límite mensual completo para mostrar cuánto queda disponible. Reportes prorratea el límite a los días seleccionados para comparar períodos parciales de forma proporcional.
- El prorrateo redondea cada asignación mensual antes de sumar para que cada mes produzca un importe monetario independiente y determinista.
- Una cobertura incompleta no se interpreta como presupuesto cero: se conserva la información conocida, pero se omiten indicadores que afirmarían falsamente si el rango está dentro o fuera del límite.
- El presupuesto se integra como módulo independiente y no reemplaza el desglose financiero existente, que debe seguir mostrando también categorías sin presupuesto.

## Risks

- El mes vigente calculado con `current_date` en PostgreSQL puede cambiar antes o después que el calendario local del navegador cerca de medianoche; la base de datos será la defensa final y la interfaz deberá presentar el rechazo sin perder el estado confirmado.
- El prorrateo diario supone distribución uniforme dentro del mes y puede diferir de cómo el usuario planea gastar; Reportes lo identificará como presupuesto proporcional, mientras Inicio conservará el límite mensual completo.
- Agregar presupuestos al dashboard y a cada cambio de filtro aumenta las consultas coordinadas; las cargas independientes, la deduplicación de períodos y la revisión con `EXPLAIN` evitarán bloquear datos financieros ya disponibles o crear índices especulativos.
- Una categoría archivada durante el mes puede conservar gasto y presupuesto vigentes, pero deja de aceptar nuevos movimientos; mantenerla visible y de solo lectura evita borrar contexto o sugerir que sigue disponible.
