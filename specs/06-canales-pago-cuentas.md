# SPEC 06 — Canales de pago vinculados a cuentas

> **Status:** Implementado
> **Depends on:** SPEC 05
> **Supersedes:** SPEC 05 (mutabilidad del tipo y eliminación de cuentas: disponibles mientras no exista historial financiero → bloqueadas también mientras exista cualquier canal de pago vinculado)
> **Date:** 2026-08-17
> **Objective:** Permitir gestionar canales de pago personales vinculados a cuentas bancarias y asociarlos opcionalmente a ingresos y gastos sin alterar el cálculo de saldos.

## Scope

**In:**

- Catálogo personal de canales con nombre, tipo `debit_card`, `yape`, `plin` u `other`, una única cuenta bancaria vinculada y estado activo o archivado.
- Creación, listado, edición, archivo, reactivación y eliminación confirmada desde la ruta protegida `/payment-channels`.
- Nombre único por cuenta sin distinguir mayúsculas, minúsculas ni espacios exteriores.
- Asociación opcional de un canal tanto a movimientos `income` como `expense`.
- Cuando un movimiento tiene canal, su cuenta queda determinada por la cuenta vinculada al canal; un movimiento sin canal conserva la selección directa de cuenta.
- Conservación de canales archivados en movimientos existentes, sin permitir nuevas asignaciones a esos canales.
- Protección del vínculo histórico: un canal usado puede cambiar nombre, tipo y estado de archivo, pero no puede cambiar de cuenta ni eliminarse.
- Estados visibles de carga, vacío, envío y error para el catálogo y su integración con movimientos.

**Out of scope:**

- Canales con saldo propio. Un Yape con fondos independientes debe modelarse como cuenta; esta spec cubre Yape cuando opera sobre una cuenta bancaria existente.
- Tarjetas de crédito, deudas, líneas de crédito, cierres, cuotas e intereses.
- Asociación de canales a transferencias entre cuentas.
- Comisiones, comercios, números de tarjeta, redes, credenciales bancarias o integración con proveedores externos.
- Canal obligatorio, múltiples canales por movimiento, filtros, reportes o agregaciones por canal.

## Contracts and data

- Una migración imperativa versionada en `supabase/migrations/`, creada mediante Supabase CLI, agregará `public.payment_channels` con este contrato:
  - `id bigint generated always as identity primary key`.
  - `user_id uuid not null references auth.users(id) on delete cascade`.
  - `account_id bigint not null`.
  - `name text not null`, persistido sin espacios exteriores y no vacío.
  - `type text not null`, limitado a `debit_card`, `yape`, `plin` y `other`.
  - `is_archived boolean not null default false`.
  - `created_at timestamptz not null default now()`.
- La relación compuesta `(account_id, user_id)` referenciará `accounts (id, user_id)` con `on delete restrict`. PostgreSQL permitirá crear o reasignar un canal únicamente a una cuenta propia, activa y de tipo `bank`; editar otros datos conservará una cuenta vinculada que luego haya sido archivada.
- Una clave candidata sobre `(id, user_id, account_id)` permitirá que los movimientos validen en la base de datos la coincidencia entre canal, propietario y cuenta.
- Un índice único sobre `(user_id, account_id, lower(name))` impedirá nombres duplicados dentro de una cuenta, incluso si un canal está archivado. Índices con prefijos adecuados cubrirán RLS, el listado por estado y las relaciones hacia cuentas y movimientos.
- `public.payment_channels` tendrá RLS habilitado y políticas separadas de `select`, `insert`, `update` y `delete` para `authenticated`, basadas en `(select auth.uid()) = user_id`; `update` incluirá `using` y `with check`. `anon` no tendrá privilegios y `authenticated` recibirá solo los privilegios de tabla y secuencia necesarios para la Data API.
- La migración agregará `movements.payment_channel_id bigint null`. La clave foránea compuesta `(payment_channel_id, user_id, account_id)` referenciará `payment_channels (id, user_id, account_id)` con `on delete restrict`; al ser nullable, los movimientos existentes y los nuevos movimientos sin canal conservarán su comportamiento.
- La validación de movimientos rechazará un canal archivado al crear un movimiento o cambiar su canal. Una edición que mantenga el canal y la cuenta actuales podrá conservar un canal archivado mientras modifica otros campos.
- Cambiar `payment_channel_id` fijará `account_id` a la cuenta del canal. La base de datos rechazará cualquier escritura que intente asociar un canal a otra cuenta, aunque no provenga de la interfaz.
- La base de datos impedirá cambiar `payment_channels.account_id` o eliminar el canal cuando tenga movimientos. Nombre, tipo y estado de archivo seguirán siendo editables.
- Una cuenta con cualquier canal vinculado no podrá cambiar de `bank` a `cash` ni eliminarse. Para una cuenta sin movimientos, primero deberán eliminarse sus canales no usados; una cuenta con canales usados conservará además las protecciones financieras existentes.
- `public.payment_channel_usage` será una vista con `security_invoker = true` que expondrá cada canal con `movement_count`; tendrá `select` únicamente para `authenticated` y respetará el RLS de las tablas subyacentes.
- `public.account_balances` conservará su cálculo financiero e incorporará `payment_channel_count` sin considerar los canales como movimientos ni alterar `current_balance`.
- `src/lib/payment-channels/types.ts` definirá `PaymentChannel`, `PaymentChannelType`, `PaymentChannelInput` y los resultados del servicio. `src/lib/payment-channels/payment-channel-service.ts` encapsulará listado y CRUD, obtendrá el usuario autenticado sin aceptar `user_id` desde formularios, normalizará el nombre y traducirá errores de cuenta, unicidad, uso y sesión.
- `src/lib/accounts/types.ts` y `src/lib/accounts/account-service.ts` incorporarán `payment_channel_count`; la ruta de cuentas reflejará las nuevas protecciones de tipo y eliminación sin clasificar los canales como historial financiero.
- `src/lib/movements/types.ts` incorporará `payment_channel_id` y `paymentChannelId`; `src/lib/movements/movement-service.ts` enviará y devolverá el canal opcional y traducirá los rechazos de canal archivado o incompatible.
- En el formulario de movimientos, seleccionar un canal activo establecerá su cuenta vinculada y bloqueará la selección directa de cuenta hasta quitar el canal. Sin canal, la cuenta seguirá siendo obligatoria y seleccionable como hasta ahora.

## Implementation plan

### Phase 1 — Persistencia y consistencia relacional

1. Crear mediante Supabase CLI una migración imperativa bajo `supabase/migrations/` para `public.payment_channels`, incluyendo restricciones, relaciones compuestas, índices, RLS, políticas y privilegios explícitos para la Data API.
2. Agregar en la misma migración `movements.payment_channel_id`, las validaciones para cuenta bancaria activa, canal archivado y coincidencia entre canal y cuenta, y las protecciones de eliminación, reasignación y cambio de tipo de cuenta.
3. Crear `public.payment_channel_usage` con `security_invoker = true`, extender `public.account_balances` con `payment_channel_count` sin modificar el saldo y aplicar la migración verificando aislamiento, relaciones opcionales y preservación de movimientos existentes.

### Phase 2 — Catálogo y ciclo de vida de canales

1. Crear `src/lib/payment-channels/types.ts` y `src/lib/payment-channels/payment-channel-service.ts` con listado y operaciones de creación, edición, archivo, reactivación y eliminación, incluyendo normalización y traducción de errores.
2. Crear `src/routes/(protected)/payment-channels/+page.svelte` con carga y reintento, estado vacío, formulario limitado a cuentas bancarias activas, separación entre canales activos y archivados, edición y eliminación confirmada.
3. Extender `src/lib/accounts/types.ts`, `src/lib/accounts/account-service.ts` y `src/routes/(protected)/+page.svelte` con `payment_channel_count` y las protecciones asociadas; agregar la navegación en `src/routes/(protected)/+layout.svelte` y reutilizar en `src/routes/layout.css` los patrones visuales existentes.

### Phase 3 — Canal opcional en movimientos

1. Extender `src/lib/movements/types.ts` y `src/lib/movements/movement-service.ts` para listar y persistir `payment_channel_id` nullable, validar entradas y traducir los nuevos errores sin duplicar las garantías de PostgreSQL.
2. Actualizar `src/routes/(protected)/movements/+page.svelte` para cargar canales, permitir su selección opcional en ingresos y gastos, fijar la cuenta correspondiente y conservar identificados los canales archivados de movimientos existentes.
3. Mostrar el canal en el historial cuando exista, conservar el flujo actual para movimientos sin canal y validar el conjunto con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración crea `public.payment_channels`, `public.payment_channel_usage` y `movements.payment_channel_id` con los campos, restricciones, relaciones, índices y privilegios definidos, y puede aplicarse sobre el esquema implementado por SPEC 05.
- [ ] [Phase 1] Un usuario autenticado solo puede leer y mutar sus canales y vincularlos a sus propias cuentas; otro usuario y `anon` no pueden acceder a esos datos. (MANUAL)
- [ ] [Phase 1] PostgreSQL solo permite crear o reasignar canales a cuentas `bank` activas y rechaza nombres duplicados dentro de una misma cuenta ignorando mayúsculas, minúsculas y espacios exteriores.
- [ ] [Phase 1] `payment_channel_id` puede ser nulo; cuando tiene valor, PostgreSQL exige que canal, cuenta y propietario coincidan y rechaza una asignación nueva a un canal archivado.
- [ ] [Phase 1] Un canal usado no puede cambiar de cuenta ni eliminarse, pero puede cambiar nombre, tipo y estado de archivo; un canal sin movimientos conserva todas esas operaciones.
- [ ] [Phase 1] Una cuenta con canales vinculados no puede cambiar a tipo `cash` ni eliminarse, y `payment_channel_count` no modifica el saldo derivado ni los conteos de movimientos y transferencias.
- [ ] [Phase 2] `/payment-channels` muestra carga y luego los canales activos y archivados o un estado vacío; un fallo muestra un error y permite reintentar.
- [ ] [Phase 2] El usuario puede crear un canal con nombre no vacío, tipo permitido y cuenta bancaria activa, y el resultado persiste tras recargar.
- [ ] [Phase 2] El usuario puede editar, archivar y reactivar un canal; la eliminación permanente requiere confirmación y solo está disponible sin movimientos asociados.
- [ ] [Phase 2] La cuenta vinculada puede cambiarse mientras el canal no tenga movimientos y solo ofrece cuentas bancarias activas; con movimientos, queda visible pero no editable.
- [ ] [Phase 2] La ruta de cuentas informa los canales vinculados y no ofrece cambiar el tipo a `cash` ni eliminar una cuenta mientras `payment_channel_count > 0`.
- [ ] [Phase 3] Crear o editar un ingreso o gasto permite dejar el canal vacío y conserva entonces la selección directa de cuenta y todo el comportamiento vigente.
- [ ] [Phase 3] Seleccionar un canal activo establece su cuenta bancaria, impide elegir una cuenta distinta y persiste la relación únicamente después de la confirmación de Supabase.
- [ ] [Phase 3] Al editar otros datos, un movimiento puede conservar su canal archivado actual, identificado como archivado, pero no puede asignarlo a otro movimiento ni reemplazar otro canal por él.
- [ ] [Phase 3] El historial muestra el nombre del canal cuando existe y distingue correctamente los movimientos sin canal; archivar o renombrar el canal no elimina ni duplica movimientos.
- [ ] [Final] Los canales no generan débitos, créditos ni transferencias adicionales: `current_balance` continúa derivándose exclusivamente del saldo inicial, movimientos y transferencias.
- [ ] [Final] Un retiro desde BCP hacia Efectivo se registra como transferencia entre cuentas y el gasto posterior desde Efectivo permanece como movimiento sin canal bancario.
- [ ] [Final] La navegación, formularios, estados y confirmaciones pueden utilizarse con teclado, ratón y controles táctiles, conservan foco visible y no producen desplazamiento horizontal a 320 px ni en escritorio.
- [ ] [Final] La solución no introduce SSR, rutas de servidor, dependencias nuevas, tarjetas de crédito, canales con saldo propio ni canales en transferencias.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Los canales son instrumentos sobre una cuenta bancaria y no cuentas ni fuentes de saldo independientes. Esto evita duplicar fondos para Yape, Plin o una tarjeta de débito vinculados al banco.
- El canal es opcional tanto en ingresos como en gastos para representar pagos enviados o recibidos sin forzar datos artificiales en operaciones que no pasan por un canal.
- Seleccionar el canal determina la cuenta para que una sola escritura no pueda afirmar que el instrumento pertenece a una cuenta mientras afecta otra.
- `debit_card`, `yape`, `plin` y `other` forman el catálogo inicial; las tarjetas de crédito quedan excluidas hasta que exista un modelo de pasivos.
- Archivar impide nuevas asignaciones sin borrar historial. La cuenta vinculada y la eliminación se protegen después del primer uso, mientras nombre y tipo continúan editables para corregir o actualizar la identificación del canal.

## Risks

- La consistencia depende de validar conjuntamente `payment_channel_id`, `user_id` y `account_id`; una clave foránea simple al canal no impediría movimientos cargados contra otra cuenta.
- Incorporar conteos de canales directamente a las agregaciones de movimientos y transferencias podría multiplicar filas y alterar saldos. `public.account_balances` deberá agregar cada fuente por separado antes de combinarlas.
- Renombrar o cambiar el tipo de un canal usado actualizará cómo se identifica en todo el historial porque no se guardan snapshots; se acepta para mantener un catálogo corregible y se excluye la auditoría de versiones.
