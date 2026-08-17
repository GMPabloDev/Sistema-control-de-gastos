# SPEC 05 — Transferencias entre cuentas

> **Status:** Implementado
> **Amended by:** SPEC 06 (las cuentas con canales de pago vinculados también protegen su tipo y eliminación)
> **Depends on:** SPEC 04
> **Supersedes:** SPEC 03 (saldo y protección financiera de las cuentas: historial compuesto solo por ingresos y gastos → historial compuesto por movimientos y transferencias)
> **Date:** 2026-08-17
> **Objective:** Permitir crear, listar, editar y eliminar transferencias atómicas entre cuentas activas de la misma moneda, manteniendo saldos no negativos.

## Scope

**In:**

- Registro, listado, edición y eliminación confirmada de transferencias entre dos cuentas distintas del usuario autenticado.
- Transferencias únicamente entre cuentas de la misma moneda, con un solo importe positivo, fecha de hoy o pasada y descripción opcional.
- Débito en la cuenta de origen y crédito por el mismo importe en la cuenta de destino como una única operación atómica.
- Rechazo de cualquier creación, edición o eliminación que deje saldo negativo en alguna cuenta afectada.
- Uso exclusivo de cuentas activas al crear una transferencia o cambiar alguno de sus extremos; una transferencia existente puede conservar cuentas archivadas al corregir importe, fecha o descripción.
- Historial propio en la ruta protegida `/transfers`, sin categorías y sin duplicar la transferencia como movimientos `income` o `expense`.
- Actualización del saldo vigente y de la protección de la base financiera de las cuentas para considerar movimientos y transferencias.
- Estados visibles de carga, vacío, envío y error.

**Out of scope:**

- Transferencias entre PEN y USD, tipos de cambio o importes distintos en origen y destino.
- Comisiones, impuestos, categorías, etiquetas o adjuntos en transferencias.
- Transferencias programadas, recurrentes o con fecha futura.
- Integración de transferencias dentro del historial de `/movements`.
- Saldos negativos, sobregiros, cuentas de crédito, conciliación y reversos distintos de la eliminación.
- Paginación, búsqueda, filtros avanzados, reportes y auditoría de versiones.

## Contracts and data

- Una migración imperativa versionada en `supabase/migrations/`, creada mediante Supabase CLI, agregará `public.transfers` con este contrato:
  - `id bigint generated always as identity primary key`.
  - `user_id uuid not null references auth.users(id) on delete cascade`.
  - `source_account_id bigint not null`.
  - `destination_account_id bigint not null`.
  - `amount numeric(14,2) not null` con restricción `amount > 0`.
  - `occurred_on date not null default current_date`; la validación de escritura impedirá fechas posteriores a `current_date`.
  - `description text null`; cuando exista se persistirá sin espacios exteriores y no podrá quedar vacía.
  - `created_at timestamptz not null default now()`.
  - Una restricción impedirá que origen y destino sean la misma cuenta.
- Dos claves foráneas compuestas, `(source_account_id, user_id)` y `(destination_account_id, user_id)`, referenciarán `accounts (id, user_id)` con `on delete restrict`, garantizando propiedad común y preservando el historial.
- Índices con prefijos adecuados cubrirán `(user_id, occurred_on desc, id desc)`, `(source_account_id, user_id)` y `(destination_account_id, user_id)` para RLS, listado, relaciones y agregación de saldos.
- `public.transfers` tendrá RLS habilitado y políticas separadas de `select`, `insert`, `update` y `delete` para `authenticated`, basadas en `(select auth.uid()) = user_id`; `update` incluirá `using` y `with check`. `anon` no tendrá privilegios y `authenticated` recibirá solo los privilegios de tabla y secuencia necesarios.
- La base de datos validará cada escritura antes de aplicarla. Bloqueará en orden ascendente todas las cuentas afectadas por los extremos anteriores y nuevos, comprobará que origen y destino tengan la misma moneda y calculará con aritmética `numeric` el saldo resultante de cada cuenta. La operación completa será rechazada si falta una cuenta, una cuenta nueva o reasignada está archivada, las monedas difieren o algún saldo queda por debajo de cero.
- Una edición que conserve los mismos extremos podrá corregir importe, fecha o descripción aunque una cuenta haya sido archivada. Cambiar origen o destino exigirá que el nuevo extremo esté activo. La eliminación seguirá permitida siempre que retirar ambos efectos conserve saldos no negativos.
- La validación financiera de `public.movements` y `public.transfers` usará el mismo orden estable de bloqueo y considerará ambas tablas al calcular saldos, de modo que escrituras concurrentes de cualquiera de los dos tipos no puedan producir sobregiros.
- `public.account_balances` seguirá siendo una vista con `security_invoker = true`, pero `current_balance` pasará a calcular `opening_balance + ingresos - gastos - transferencias enviadas + transferencias recibidas`. Expondrá `transfer_count` además de conservar `movement_count` con su significado actual.
- La protección de `accounts.currency`, `accounts.opening_balance` y eliminación permanente se aplicará cuando exista al menos un movimiento o una transferencia vinculada. Nombre, tipo y estado de archivo conservarán su comportamiento vigente.
- `src/lib/accounts/types.ts` incorporará `transfer_count`; `src/lib/accounts/account-service.ts` normalizará el nuevo campo. La ruta de cuentas tratará `movement_count + transfer_count > 0` como historial financiero para bloquear moneda, saldo inicial y eliminación, y presentará esa condición sin afirmar que solo existen movimientos.
- `src/lib/transfers/types.ts` definirá `Transfer`, `TransferInput` y los resultados del servicio. `src/lib/transfers/transfer-service.ts` encapsulará listado y CRUD, obtendrá el usuario autenticado sin aceptar `user_id` desde formularios, normalizará importe y descripción y traducirá las restricciones de saldo, fecha, archivo, moneda e integridad a mensajes comprensibles.
- Los importes aceptarán como máximo dos decimales y nunca se calcularán con punto flotante en TypeScript. Las transferencias se mostrarán por `occurred_on` descendente y, para empates, por `id` descendente.
- Las mutaciones solo modificarán el historial y los saldos mostrados después de que Supabase confirme la operación; ante error se conservará el último estado confirmado y se permitirá reintentar.

## Implementation plan

### Phase 1 — Persistencia y atomicidad financiera

1. Crear mediante Supabase CLI una migración imperativa bajo `supabase/migrations/` para `public.transfers`, incluyendo restricciones, claves foráneas, índices, RLS, políticas y privilegios explícitos para la Data API.
2. Incorporar en la migración la validación transaccional de fechas, actividad, moneda y saldos, coordinando el bloqueo ordenado con la validación vigente de movimientos para cubrir escrituras concurrentes.
3. Reemplazar `public.account_balances` para integrar débitos y créditos de transferencias, agregar `transfer_count` y extender la protección financiera de `public.accounts`; aplicar la migración y verificar aislamiento, atomicidad y rechazo de sobregiros.

### Phase 2 — Servicios y cuentas con historial combinado

1. Crear `src/lib/transfers/types.ts` y `src/lib/transfers/transfer-service.ts` con listado, creación, edición y eliminación, validación local proporcional, normalización decimal y traducción de errores sin duplicar las garantías financieras.
2. Extender `src/lib/accounts/types.ts` y `src/lib/accounts/account-service.ts` para consumir `transfer_count` y actualizar `src/routes/(protected)/+page.svelte` para proteger y describir cuentas con movimientos o transferencias.
3. Verificar que cada mutación del servicio conserve el último estado confirmado ante errores y que una consulta posterior refleje los saldos derivados actualizados.

### Phase 3 — Gestión visual de transferencias

1. Crear `src/routes/(protected)/transfers/+page.svelte` con carga conjunta de cuentas y transferencias, reintento, estado vacío y formulario que ofrezca cuentas activas y limite el destino a otra cuenta de la misma moneda.
2. Completar el historial con edición, conservación identificada de extremos archivados válidos y eliminación mediante diálogo de confirmación, refrescando cuentas e historial únicamente tras respuestas exitosas.
3. Extender `src/routes/(protected)/+layout.svelte` con navegación a `/transfers`, ajustar `src/routes/layout.css` reutilizando los patrones visuales existentes y validar el flujo integrado con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración crea `public.transfers` con los campos, restricciones, relaciones, índices y privilegios definidos, y puede aplicarse sin errores sobre el esquema implementado por SPEC 04.
- [ ] [Phase 1] Un usuario autenticado solo puede leer y mutar sus transferencias y vincular sus propias cuentas; otro usuario y `anon` no pueden acceder a esos datos. (MANUAL)
- [ ] [Phase 1] Crear una transferencia debita y acredita el mismo importe de forma atómica, mientras editar o eliminar reemplaza o retira ambos efectos sin estados parciales.
- [ ] [Phase 1] PostgreSQL rechaza origen y destino iguales, monedas distintas, importes no positivos, fechas futuras, extremos nuevos archivados y cualquier escritura individual o concurrente que produzca un saldo negativo. (MANUAL para concurrencia)
- [ ] [Phase 1] `public.account_balances` integra movimientos y transferencias con precisión decimal, informa `movement_count` y `transfer_count` por separado y conserva `opening_balance` cuando no existe actividad.
- [ ] [Phase 1] Una cuenta con al menos un movimiento o transferencia no puede cambiar moneda o saldo inicial ni eliminarse, pero sí puede cambiar nombre, tipo y estado de archivo.
- [ ] [Phase 2] El servicio lista y ejecuta creación, edición y eliminación con importes decimales normalizados, descripción opcional recortada y mensajes comprensibles para cada restricción relevante.
- [ ] [Phase 2] Los tipos y el servicio de cuentas exponen `transfer_count`, y `/` muestra el saldo vigente y protege la base financiera cuando existe cualquier historial financiero.
- [ ] [Phase 2] Tras una mutación confirmada, una nueva consulta devuelve ambos saldos actualizados; ante rechazo se conservan la transferencia y los saldos previamente confirmados.
- [ ] [Phase 3] Al entrar en `/transfers`, el usuario ve carga y luego sus transferencias ordenadas o un estado vacío; un fallo muestra un error y permite reintentar.
- [ ] [Phase 3] Se puede crear una transferencia entre dos cuentas activas, distintas y de la misma moneda con importe positivo, fecha de hoy o pasada y descripción opcional; el historial y ambos saldos reflejan la confirmación de Supabase.
- [ ] [Phase 3] El selector de destino excluye la cuenta de origen y las cuentas de otra moneda; si no existe un destino compatible, el envío queda deshabilitado con una explicación comprensible.
- [ ] [Phase 3] Editar una transferencia actualiza sus extremos, importe, fecha, descripción y saldos; una combinación inválida conserva el último estado confirmado y permite corregir y reintentar.
- [ ] [Phase 3] Una transferencia puede conservar extremos archivados al editar otros datos, pero no puede reasignarse a una cuenta archivada.
- [ ] [Phase 3] Confirmar la eliminación retira la transferencia y recalcula ambos saldos; cancelar no modifica datos y una eliminación que produciría saldo negativo es rechazada sin retirar el registro de la vista.
- [ ] [Final] La navegación, formularios, estados, confirmación y acciones pueden utilizarse con teclado, ratón y controles táctiles, conservan foco visible y no producen desplazamiento horizontal a 320 px ni en escritorio.
- [ ] [Final] La solución no crea movimientos `income` o `expense` para representar transferencias, no exige categorías, no convierte monedas, no usa aritmética monetaria de punto flotante y no introduce SSR, rutas de servidor ni dependencias nuevas.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Una transferencia es una entidad propia y no dos movimientos relacionados: así la operación, su edición y su eliminación permanecen atómicas y no requieren categorías artificiales.
- El alcance inicial exige la misma moneda en ambos extremos, lo que permite un único importe y evita inventar tipos de cambio o reglas de redondeo.
- La gestión vive en `/transfers`; `/movements` conserva únicamente ingresos y gastos categorizados.
- Los conteos de movimientos y transferencias permanecen separados, pero ambos constituyen historial financiero y protegen moneda, saldo inicial y eliminación de la cuenta.
- El saldo continúa derivándose y no se persiste: movimientos, transferencias y saldo inicial siguen siendo las fuentes de verdad.

## Risks

- Movimientos y transferencias pueden competir por las mismas cuentas. Ambas validaciones deben bloquear todos los extremos en orden ascendente antes de calcular saldos para evitar carreras e interbloqueos.
- Eliminar una transferencia también puede generar un sobregiro en la cuenta que recibió fondos y luego los gastó; la misma validación financiera debe cubrir creación, edición y eliminación.
- La vista agrega movimientos y transferencias por cuenta. El volumen actual permite derivar el saldo en lectura, pero deberá medirse antes de introducir agregados persistidos o una estrategia incremental.
