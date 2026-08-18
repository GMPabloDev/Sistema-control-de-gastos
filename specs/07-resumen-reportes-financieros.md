# SPEC 07 — Resumen y reportes financieros

> **Status:** Implementado
> **Depends on:** SPEC 06
> **Date:** 2026-08-17
> **Objective:** Mostrar un resumen financiero del mes actual y reportes por período de ingresos, gastos y resultado neto, separados por moneda y complementados con categorías y evolución mensual.

## Scope

**In:**

- Resumen compacto en `/` con ingresos, gastos y resultado neto del mes actual hasta hoy, separado por PEN y USD y con acceso al reporte detallado.
- Nueva ruta protegida `/reports` con los presets mes actual, mes anterior y año actual, además de un rango personalizado inclusivo.
- Totales de ingresos, gastos y resultado neto del período por moneda, sin consolidar PEN y USD.
- Desglose de ingresos y gastos por categoría y moneda, ordenado de mayor a menor importe dentro de cada tipo.
- Evolución mensual cronológica de ingresos, gastos y resultado neto para el período seleccionado.
- Cómputo basado exclusivamente en movimientos `income` y `expense` confirmados cuya `occurred_on` pertenezca al período.
- Inclusión del historial asociado a cuentas o categorías archivadas, identificado con el nombre vigente de la categoría.
- Estados visibles de carga, vacío y error con reintento, y presentación adaptable y accesible.

**Out of scope:**

- Contabilizar transferencias como ingresos o gastos o mostrarlas como otra métrica del reporte.
- Conversión de moneda, tipos de cambio o total consolidado entre PEN y USD.
- Desgloses por cuenta o canal de pago, comparación entre períodos, presupuestos, proyecciones o conciliación.
- Exportación CSV o PDF, impresión especializada y envío o programación de reportes.
- Navegación desde una agregación hacia movimientos individuales, paginación o persistencia de snapshots financieros.
- SSR, rutas de servidor y dependencias nuevas para gráficos o cálculo monetario.

## Contracts and data

- Una migración imperativa versionada en `supabase/migrations/`, creada mediante Supabase CLI, expondrá `public.get_financial_report(start_date date, end_date date)` como función `security invoker`, estable y con `search_path` vacío.
- La función no aceptará `user_id`: usará la identidad autenticada, respetará el RLS de `movements`, `accounts` y `categories`, tendrá `execute` únicamente para `authenticated` y revocará acceso a `public` y `anon`.
- `start_date` y `end_date` serán obligatorias e inclusivas. Se rechazará un inicio posterior al fin y un fin posterior a `current_date`; el cliente aplicará la misma validación para ofrecer errores inmediatos.
- La función devolverá filas agregadas con este contrato lógico:
  - `section text`, limitado a `summary`, `category` y `monthly`.
  - `currency text`, limitado a `PEN` y `USD`.
  - `metric text`, limitado a `income`, `expense` y `net`; `category` solo devolverá `income` o `expense`.
  - `category_id bigint null` y `category_name text null`, informados únicamente para `category`.
  - `month_start date null`, informado únicamente para `monthly` como primer día del mes.
  - `amount text`, representación decimal exacta con dos decimales; podrá ser negativo únicamente para `net`.
- `summary` devolverá ingresos, gastos y `income - expense` por cada moneda con actividad en el período. `category` agrupará por moneda, tipo e identidad de categoría. `monthly` cubrirá cada mes intersectado por el rango para cada moneda con actividad y completará con cero los meses sin movimientos de esa moneda.
- Los importes se sumarán con aritmética `numeric` en PostgreSQL y se devolverán como texto. TypeScript no recalculará importes monetarios con punto flotante; se limitará a validar, organizar y presentar las agregaciones recibidas.
- La consulta reutilizará el índice vigente de movimientos que comienza por `(user_id, occurred_on)` y las relaciones indexadas hacia cuentas y categorías. Solo se agregará otro índice si `EXPLAIN` sobre el patrón real demuestra que es necesario.
- `src/lib/reports/types.ts` definirá el período, las filas de la función y los modelos `FinancialSummary`, `CategoryBreakdown` y `MonthlyTrendPoint`, siempre con importes decimales como `string`.
- `src/lib/reports/report-service.ts` encapsulará la llamada RPC, normalizará el resultado por sección y traducirá errores de sesión, rango y carga sin aceptar identidad desde la interfaz.
- `src/lib/reports/report-period.ts` resolverá fechas de calendario en la zona local del navegador: mes actual desde su primer día hasta hoy, mes anterior completo, año actual desde el 1 de enero hasta hoy y rango personalizado con ambos extremos incluidos.

## Implementation plan

### Phase 1 — Agregación financiera y servicio de reportes

1. Crear mediante Supabase CLI la migración imperativa para `public.get_financial_report(date, date)`, con validación del rango, agregaciones exactas, meses sin actividad, aislamiento por usuario y privilegios mínimos.
2. Aplicar la migración en el entorno Supabase configurado y verificar el plan de consulta, la separación por moneda, la exclusión de transferencias, los límites inclusivos y el rechazo de rangos inválidos o acceso `anon`.
3. Crear `src/lib/reports/types.ts`, `src/lib/reports/report-period.ts` y `src/lib/reports/report-service.ts` para exponer un contrato tipado, presets deterministas, validación local y errores consumibles por las vistas.

### Phase 2 — Reporte detallado por período

1. Crear `src/routes/(protected)/reports/+page.svelte` con carga inicial del mes actual, selector de presets, formulario de rango personalizado, reintento y estado vacío sin conservar resultados de un período anterior durante errores.
2. Presentar por moneda los totales de ingresos, gastos y resultado neto, el desglose por categoría y la evolución mensual, manteniendo valores textuales accesibles junto a cualquier representación gráfica construida con los recursos actuales del proyecto.
3. Agregar `/reports` a `src/routes/(protected)/+layout.svelte` y ajustar `src/routes/layout.css` reutilizando patrones existentes para filtros, métricas y gráficos adaptables.

### Phase 3 — Resumen del mes actual en cuentas

1. Extender `src/routes/(protected)/+page.svelte` para cargar el resumen del mes actual mediante `report-service.ts` y mostrarlo como incremento independiente de la gestión existente de cuentas.
2. Incorporar estados compactos de carga, vacío y error con reintento, y un acceso visible a `/reports`, sin bloquear el listado ni las mutaciones de cuentas si falla el resumen.
3. Completar los ajustes proporcionales en `src/routes/layout.css` y validar el flujo integrado con teclado, ratón y controles táctiles mediante `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración expone `public.get_financial_report(date, date)` con el contrato definido y puede aplicarse sin errores sobre el esquema implementado por SPEC 06.
- [ ] [Phase 1] Un usuario autenticado obtiene únicamente agregaciones de sus movimientos; otro usuario y `anon` no pueden acceder a esos datos. (MANUAL)
- [ ] [Phase 1] Para un rango inclusivo, los totales, categorías y meses coinciden con la suma decimal exacta de los movimientos confirmados y mantienen PEN y USD separados.
- [ ] [Phase 1] Las transferencias no alteran ninguna agregación, los meses intermedios sin movimientos aparecen con cero y los rangos invertidos o futuros son rechazados.
- [ ] [Phase 1] Los presets producen mes actual hasta hoy, mes anterior completo y año actual hasta hoy según la fecha local; el rango personalizado exige fechas válidas, inicio no posterior al fin y fin no futuro.
- [ ] [Phase 2] Al entrar en `/reports` se carga el mes actual y el usuario puede aplicar cada preset o un rango personalizado válido viendo el período efectivo seleccionado.
- [ ] [Phase 2] Cada moneda con actividad presenta ingresos, gastos y resultado neto sin total combinado, y los importes negativos se identifican de forma comprensible sin depender solo del color.
- [ ] [Phase 2] El desglose muestra categorías separadas por ingreso y gasto, ordenadas de mayor a menor dentro de cada moneda, incluyendo categorías archivadas con su nombre vigente.
- [ ] [Phase 2] La evolución mensual aparece en orden cronológico, distingue ingreso, gasto y neto y representa explícitamente con cero los meses sin actividad de una moneda dentro del rango.
- [ ] [Phase 2] Durante la carga no se muestran datos obsoletos como si correspondieran al nuevo período; un período sin movimientos muestra un estado vacío y un fallo muestra un error con reintento.
- [ ] [Phase 3] `/` muestra ingresos, gastos y resultado neto desde el primer día del mes actual hasta hoy, separados por moneda, con un acceso visible a `/reports`.
- [ ] [Phase 3] Si el resumen está cargando, vacío o falla, la gestión y las mutaciones de cuentas continúan disponibles y el error del resumen puede reintentarse de forma independiente.
- [ ] [Final] Filtros, métricas, desgloses, gráficos y estados pueden utilizarse e interpretarse con teclado, ratón, lector de pantalla y controles táctiles, conservan foco visible y no producen desplazamiento horizontal a 320 px ni en escritorio.
- [ ] [Final] La solución no convierte ni consolida monedas, no trata transferencias como ingresos o gastos, no usa aritmética monetaria de punto flotante y no incorpora exportación, SSR, rutas de servidor ni dependencias nuevas.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- El resumen vive en `/` como información compacta del mes actual, mientras `/reports` concentra filtros y desgloses para no mezclar análisis detallado con la gestión de cuentas.
- Las transferencias se excluyen porque solo redistribuyen fondos propios; incluirlas inflaría ingresos y gastos sin representar resultado financiero.
- PEN y USD permanecen separados debido a que el producto no dispone de tipos de cambio ni una moneda base.
- La agregación se realiza en PostgreSQL y se consume mediante una sola RPC para conservar precisión decimal, evitar descargar historiales completos y no multiplicar consultas desde el cliente.
- Los nombres de categoría son los vigentes, no snapshots históricos, de acuerdo con el catálogo corregible existente.
- Las representaciones gráficas se construyen sin dependencias y siempre se acompañan con etiquetas y valores textuales para no convertir el gráfico en el único contrato observable.

## Risks

- Rangos personalizados extensos aumentarán el costo de agregación. El índice temporal por usuario y la revisión del plan mitigan el riesgo inicial; cualquier snapshot o agregado incremental requiere otra decisión basada en volumen medido.
- Renombrar una categoría cambia su etiqueta en reportes históricos. Se acepta porque el modelo actual preserva la identidad, pero no versiones del nombre.
