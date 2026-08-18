# SPEC 03 — Registro de movimientos y saldo vigente

> **Status:** Implementado
> **Amended by:** SPEC 08 (la cabecera protegida y navegación superior se sustituyen por sidebar y barra inferior responsive)
> **Amended by:** SPEC 05 (el saldo y la protección financiera pasan a considerar transferencias además de ingresos y gastos)
> **Depends on:** SPEC 02
> **Supersedes:** SPEC 02 (saldo y mutabilidad financiera de las cuentas: saldo igual a `opening_balance` y base editable → saldo derivado de movimientos y base protegida cuando existe historial)
> **Date:** 2026-08-17
> **Objective:** Permitir registrar ingresos y gastos por cuenta y mantener un saldo vigente derivado, sin admitir fechas futuras ni saldos negativos.

## Scope

**In:**

- Registro, listado, edición y eliminación confirmada de movimientos `income` y `expense` del usuario autenticado.
- Cada movimiento pertenece a una cuenta, tiene importe positivo, fecha de ocurrencia y una descripción opcional.
- La fecha predeterminada es el día actual; se permiten fechas pasadas y se rechazan fechas futuras.
- El saldo vigente de cada cuenta se deriva de `opening_balance + ingresos - gastos` y se actualiza después de cada mutación confirmada.
- Rechazo de cualquier creación, edición, cambio de cuenta o eliminación que deje saldo negativo en una cuenta afectada.
- Selección de cuentas activas al crear o mover un movimiento; los movimientos existentes de cuentas archivadas permanecen visibles y pueden corregirse o eliminarse si conservan los invariantes financieros.
- Protección de la moneda, el saldo inicial y la eliminación permanente de una cuenta desde que tenga al menos un movimiento; su nombre, tipo y estado de archivo continúan siendo editables.
- Persistencia y aislamiento mediante Supabase, con estados visibles de carga, vacío, envío y error.
- Ruta protegida `/movements` y navegación entre movimientos y cuentas.

**Out of scope:**

- Transferencias entre cuentas.
- Categorías, etiquetas, adjuntos, movimientos recurrentes, presupuestos e importación.
- Movimientos programados o con fecha futura.
- Conversión entre PEN y USD, saldo consolidado entre monedas y tipos de cambio.
- Saldos negativos, sobregiros, cuentas de crédito, pasivos y ajustes manuales de saldo.
- Paginación, búsqueda, filtros avanzados y reportes.
- Auditoría de versiones o recuperación de movimientos eliminados.

## Contracts and data

- Una migración imperativa versionada en `supabase/migrations/`, creada mediante Supabase CLI, agregará `public.movements` con este contrato:
  - `id bigint generated always as identity primary key`.
  - `user_id uuid not null references auth.users(id) on delete cascade`.
  - `account_id bigint not null`.
  - `type text not null` limitado a `income` y `expense`.
  - `amount numeric(14,2) not null` con restricción `amount > 0`.
  - `occurred_on date not null default current_date`; la validación de escritura impedirá fechas posteriores a `current_date`.
  - `description text null`; cuando exista se persistirá sin espacios exteriores y no podrá quedar vacía.
  - `created_at timestamptz not null default now()`.
- La migración agregará en `public.accounts` una clave candidata sobre `(id, user_id)` y definirá la clave foránea compuesta `(account_id, user_id)` de `public.movements` hacia ella con `on delete restrict`, de modo que ningún movimiento pueda apuntar a una cuenta de otro propietario y una cuenta con historial no pueda eliminarse.
- Índices con prefijos adecuados cubrirán `(user_id, occurred_on desc, id desc)` para RLS y listado, y `(account_id, user_id)` para la relación, agregación y comprobación de eliminaciones.
- `public.movements` tendrá RLS habilitado y políticas separadas de `select`, `insert`, `update` y `delete` para `authenticated`, todas basadas en `(select auth.uid()) = user_id`; `update` incluirá `using` y `with check`. `anon` no tendrá privilegios y `authenticated` recibirá solo los privilegios de tabla y secuencia necesarios.
- La base de datos validará cada mutación de movimientos antes de aplicarla. La validación bloqueará las cuentas afectadas en orden ascendente de `id`, calculará el saldo resultante con aritmética `numeric` y rechazará la operación completa si alguna cuenta quedaría por debajo de cero. Esto cubrirá también cambios de cuenta o tipo y la eliminación de ingresos, evitando carreras entre escrituras concurrentes.
- Una cuenta archivada no aceptará movimientos nuevos ni será destino de un movimiento existente. El archivo no elimina su historial y no impide corregir o eliminar movimientos que ya le pertenecen.
- La base de datos impedirá cambiar `accounts.currency` o `accounts.opening_balance` cuando exista al menos un movimiento para la cuenta. `name`, `type` e `is_archived` conservarán el comportamiento de SPEC 02.
- `public.account_balances` será una vista con `security_invoker = true` que expondrá los datos de cada cuenta junto con `current_balance` y `movement_count`. `current_balance` será `opening_balance + sum(income) - sum(expense)` y valdrá `opening_balance` cuando no haya movimientos. La vista tendrá `select` únicamente para `authenticated` y respetará el RLS de las tablas subyacentes.
- No se agregará una columna persistida `current_balance`; `public.account_balances` será la única proyección del saldo vigente para evitar fuentes de verdad duplicadas.
- `src/lib/accounts/types.ts` incorporará `current_balance` y `movement_count`; `src/lib/accounts/account-service.ts` leerá `public.account_balances` y convertirá valores `numeric` a strings antes de exponerlos a la interfaz.
- `src/lib/movements/types.ts` definirá `Movement`, `MovementType` y las entradas de escritura. `src/lib/movements/movement-service.ts` encapsulará listado y CRUD, obtendrá el usuario autenticado sin aceptar `user_id` desde formularios, normalizará importes y descripciones y traducirá las restricciones de saldo, fecha, archivo e integridad a mensajes comprensibles.
- Los importes aceptarán como máximo dos decimales y nunca se calcularán con punto flotante en TypeScript. Los movimientos se mostrarán por `occurred_on` descendente y, para empates, por `id` descendente.
- Las mutaciones solo modificarán la interfaz y el saldo mostrado después de que Supabase confirme la operación; ante error se conservará el último estado confirmado y se permitirá reintentar.

## Implementation plan

### Phase 1 — Persistencia e invariantes financieros

1. Crear mediante Supabase CLI una migración imperativa bajo `supabase/migrations/` para `public.movements`, sus restricciones, claves foráneas, índices, RLS, políticas y privilegios explícitos para la Data API.
2. Incorporar en la misma migración la validación transaccional de saldo y cuentas archivadas, la protección de moneda y saldo inicial en `public.accounts`, y la vista `public.account_balances` con `security_invoker = true` y privilegios mínimos.
3. Aplicar la migración al entorno Supabase configurado y verificar de forma independiente propiedad, acceso de `anon`, saldo derivado, rechazo de fechas futuras, integridad entre usuario y cuenta, protección de cuentas con historial y serialización de mutaciones que compiten por una cuenta.

### Phase 2 — Servicios y saldo vigente en cuentas

1. Extender `src/lib/accounts/types.ts` y `src/lib/accounts/account-service.ts` para consumir `public.account_balances`, normalizar `current_balance` y distinguir cuentas con historial al editar o eliminar.
2. Crear `src/lib/movements/types.ts` y `src/lib/movements/movement-service.ts` con listado, creación, edición y eliminación, validación local proporcional y traducción de errores de base de datos sin duplicar las garantías financieras.
3. Actualizar `src/routes/(protected)/+page.svelte` para mostrar el saldo vigente, conservar el saldo inicial como base informativa y bloquear moneda, saldo inicial y eliminación cuando `movement_count > 0`, manteniendo disponibles nombre, tipo y archivo.

### Phase 3 — Gestión completa de movimientos

1. Extender `src/routes/(protected)/+layout.svelte` con una cabecera protegida reutilizable, navegación accesible entre `/` y `/movements` y cierre de sesión; retirar de `src/routes/(protected)/+page.svelte` la cabecera duplicada.
2. Crear `src/routes/(protected)/movements/+page.svelte` con carga y reintento, estado vacío, formulario para cuentas activas, listado ordenado y acciones de edición y eliminación mediante confirmación explícita.
3. Ajustar `src/routes/layout.css` únicamente para la navegación, formularios, estados y listado adaptable, y revisar el flujo integrado con teclado, ratón y controles táctiles antes de validar con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración crea `public.movements` y `public.account_balances` con los campos, restricciones, relaciones, índices y privilegios definidos, y puede aplicarse sin errores sobre el esquema implementado por SPEC 02.
- [ ] [Phase 1] Un usuario autenticado solo puede leer y mutar sus propios movimientos y vincularlos a sus propias cuentas; otro usuario y `anon` no pueden acceder a esos datos. (MANUAL)
- [ ] [Phase 1] La vista devuelve por cuenta `opening_balance + ingresos - gastos` con precisión decimal y devuelve `opening_balance` cuando la cuenta no tiene movimientos.
- [ ] [Phase 1] La base de datos rechaza importes no positivos, fechas futuras, destinos archivados, relaciones entre propietarios distintos y toda mutación individual o concurrente que produzca un saldo negativo. (MANUAL para concurrencia)
- [ ] [Phase 1] Una cuenta con movimientos no puede cambiar moneda o saldo inicial ni eliminarse, pero sí puede cambiar nombre, tipo y estado de archivo.
- [ ] [Phase 2] El servicio de movimientos lista y ejecuta creación, edición y eliminación con importes decimales normalizados, descripción opcional recortada y mensajes comprensibles para cada restricción relevante.
- [ ] [Phase 2] En `/`, cada cuenta muestra su moneda y saldo vigente; una cuenta sin movimientos conserva su saldo inicial como saldo vigente.
- [ ] [Phase 2] Al editar una cuenta con historial, moneda y saldo inicial no son modificables y la eliminación permanente no está disponible, mientras nombre, tipo y archivo continúan funcionando.
- [ ] [Phase 3] Al entrar en `/movements`, el usuario ve un estado de carga y luego sus movimientos ordenados o un estado vacío; un fallo de carga muestra un error y permite reintentar.
- [ ] [Phase 3] Se puede crear un ingreso o gasto con cuenta activa, importe positivo, fecha de hoy o pasada y descripción opcional; tras la confirmación de Supabase aparece en el listado y el saldo de la cuenta refleja el cambio.
- [ ] [Phase 3] Una fecha futura, un gasto sin fondos suficientes o una cuenta archivada no generan un movimiento aparente y muestran un error comprensible que permite corregir y reintentar.
- [ ] [Phase 3] Editar un movimiento actualiza su posición y los saldos de todas las cuentas afectadas; si el cambio viola un invariante, se conserva el último estado confirmado.
- [ ] [Phase 3] Confirmar la eliminación borra el movimiento y recalcula el saldo; cancelar no modifica datos, y una eliminación que dejaría saldo negativo es rechazada sin retirar el movimiento de la vista.
- [ ] [Phase 3] Mientras una mutación está pendiente no puede enviarse de nuevo y los controles implicados comunican su estado.
- [ ] [Final] La navegación, formularios, mensajes, confirmación y acciones pueden utilizarse con teclado, ratón y controles táctiles, conservan foco visible y no producen desplazamiento horizontal a 320 px ni en escritorio.
- [ ] [Final] La solución no persiste `current_balance`, no usa aritmética monetaria de punto flotante y no introduce SSR, rutas de servidor, dependencias, transferencias, categorías ni conversión de moneda.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Los movimientos se limitan a ingresos y gastos; una transferencia requiere una operación atómica entre dos cuentas y se diseñará por separado.
- El saldo se expone mediante una vista derivada en lugar de persistirse para que movimientos y saldo inicial sigan siendo las únicas fuentes de verdad.
- Las restricciones financieras se aplican en PostgreSQL y no solo en la interfaz, porque la Data API puede recibir escrituras concurrentes o ajenas al flujo visual.
- Se protege la base financiera de una cuenta con historial para que editar `opening_balance`, cambiar moneda o eliminar la cuenta no reescriba ni invalide movimientos existentes.
- La gestión vive en `/movements` para no seguir ampliando la ruta de cuentas con otra responsabilidad de interfaz; ambas rutas comparten el límite protegido y la navegación.

## Risks

- La validación de saldo en escrituras concurrentes requiere bloquear las cuentas afectadas en un orden estable; un orden inconsistente podría introducir interbloqueos.
- La vista calcula el saldo desde el historial completo. Es adecuada para el alcance actual, pero un volumen elevado deberá medirse antes de considerar agregados persistidos o una estrategia incremental.
- Sin paginación, el listado crecerá con el historial. Se mantiene fuera de alcance hasta que el volumen real justifique definir navegación y filtros.
