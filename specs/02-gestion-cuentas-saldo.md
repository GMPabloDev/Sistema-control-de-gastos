# SPEC 02 — Gestión básica de cuentas con saldo

> **Status:** Implementado
> **Amended by:** SPEC 03 (el saldo pasa a derivarse de movimientos y las cuentas con historial protegen su base financiera)
> **Depends on:** SPEC 01
> **Date:** 2026-08-17
> **Objective:** Permitir que el usuario autenticado administre cuentas `cash` y `bank` en PEN o USD con un saldo inicial persistente y aislado mediante RLS.

## Scope

**In:**

- Listado de cuentas activas y archivadas del usuario autenticado.
- Creación y edición de cuentas con nombre, tipo `cash` o `bank`, moneda `PEN` o `USD` y saldo inicial mayor o igual a cero.
- Archivado y reactivación sin perder los datos de la cuenta.
- Eliminación permanente con confirmación explícita.
- Visualización del saldo de cada cuenta; mientras no existan movimientos, coincide con su saldo inicial.
- Estados visibles de carga, vacío, envío y error para las operaciones de cuentas.
- Persistencia en Supabase con propiedad por usuario, RLS y acceso exclusivo mediante el rol `authenticated`.
- Interfaz protegida y adaptable a escritorio y pantallas móviles desde 320 px.

**Out of scope:**

- Movimientos, transferencias, ajustes y cálculo automático del saldo a partir de operaciones.
- Saldos negativos, sobregiros, cuentas de crédito y pasivos.
- Conversión entre PEN y USD o un saldo total consolidado entre monedas.
- Canales de pago vinculados a una cuenta existente.
- Clasificación de Yape: una cuenta Yape con saldo independiente podrá modelarse en una spec futura, mientras que un Yape vinculado a una cuenta bancaria será un canal de pago.
- Instituciones financieras, números de cuenta, tarjetas, límites, intereses y conciliación.
- Ordenamiento manual, búsqueda, filtros avanzados e importación de cuentas.

## Contracts and data

- Una migración versionada en `supabase/migrations/` creará `public.accounts` con este contrato:
  - `id bigint generated always as identity primary key`.
  - `user_id uuid not null references auth.users(id) on delete cascade`.
  - `name text not null`, validado después de eliminar espacios al inicio y al final para impedir nombres vacíos.
  - `type text not null` limitado a `cash` y `bank`.
  - `currency text not null` limitado a `PEN` y `USD`.
  - `opening_balance numeric(14,2) not null` con restricción `opening_balance >= 0`.
  - `is_archived boolean not null default false`.
  - `created_at timestamptz not null default now()`.
- No se almacenará un campo `current_balance`: durante esta spec, el saldo mostrado será `opening_balance`. Una futura spec de movimientos definirá cómo se obtiene el saldo vigente sin mantener dos fuentes de verdad.
- Un índice cuyo primer campo sea `user_id` cubrirá el predicado de RLS y el listado por estado de archivo.
- Un índice único llamado `accounts_user_name_currency_unique_idx` sobre `(user_id, lower(name), currency)` impedirá cuentas duplicadas del mismo usuario y moneda, ignorando mayúsculas y minúsculas, tanto activas como archivadas.
- `public.accounts` tendrá RLS habilitado y políticas separadas de `select`, `insert`, `update` y `delete` para `authenticated`. Todas compararán `user_id` con `(select auth.uid())`; `update` incluirá tanto `using` como `with check`.
- La migración concederá a `authenticated` únicamente los privilegios de tabla y secuencia requeridos por esas operaciones. `anon` no tendrá acceso a la tabla.
- El cliente nunca aceptará `user_id` desde el formulario; al crear una cuenta usará el identificador del usuario autenticado y la base de datos volverá a validarlo mediante RLS.
- `src/lib/accounts/types.ts` definirá los tipos de cuenta, moneda, entidad y entradas de escritura. `src/lib/accounts/account-service.ts` encapsulará las consultas y mutaciones de Supabase para mantenerlas fuera de la ruta.
- El servicio convertirá el conflicto de unicidad de nombre y moneda en un mensaje comprensible y no presentará la cuenta como creada.
- El nombre se persistirá sin espacios exteriores. El saldo inicial aceptará como máximo dos decimales y se enviará como valor decimal, nunca mediante aritmética de punto flotante para cálculos monetarios.
- Las cuentas activas y archivadas se presentarán por separado. Archivar solo cambiará `is_archived`; reactivar lo devolverá a `false`.
- La eliminación será física. La interfaz abrirá un diálogo accesible con el nombre de la cuenta y las acciones `Cancelar` y `Eliminar cuenta`; solo la confirmación ejecutará la mutación y la cuenta no se retirará de la vista hasta que Supabase confirme la operación.

## Implementation plan

### Phase 1 — Persistencia y aislamiento de cuentas

1. Crear mediante Supabase CLI la migración imperativa bajo `supabase/migrations/` para `public.accounts`, incluyendo restricciones, clave foránea, índices normal y único, RLS, políticas y privilegios explícitos para la Data API.
2. Aplicar la migración en el entorno Supabase configurado y verificar por separado el acceso del propietario, el rechazo de filas con otro `user_id` y la ausencia de acceso para `anon`.

### Phase 2 — Listado y creación de cuentas

1. Crear `src/lib/accounts/types.ts` y `src/lib/accounts/account-service.ts` con las operaciones de listado y creación, normalización de entradas, detección del conflicto de unicidad y resultados de error consumibles por la interfaz.
2. Reemplazar la vista provisional de `src/routes/(protected)/+page.svelte` por la gestión inicial de cuentas en `/`, conservando el cierre de sesión e incorporando carga, estado vacío, listado separado por archivo y formulario de creación.
3. Ajustar `src/routes/layout.css` solo con los estilos necesarios para formularios, estados y presentación adaptable de las cuentas.

### Phase 3 — Ciclo de vida completo

1. Extender `src/lib/accounts/account-service.ts` con edición, archivado, reactivación y eliminación permanente, actualizando la interfaz únicamente después de respuestas exitosas de Supabase.
2. Completar `src/routes/(protected)/+page.svelte` con las acciones de edición, archivo, reactivación y confirmación mediante diálogo accesible de eliminación, incluyendo bloqueo de envíos duplicados y recuperación tras errores.
3. Revisar el flujo integrado, la accesibilidad mediante teclado y controles táctiles, y validar el proyecto con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] La migración crea `public.accounts` con todos los campos, valores permitidos y restricciones definidos, y puede aplicarse sin errores sobre el esquema actual.
- [ ] [Phase 1] Un usuario autenticado puede operar únicamente sus propias cuentas; no puede leer ni mutar cuentas con otro `user_id`, y `anon` no puede acceder a la tabla. (MANUAL)
- [ ] [Phase 1] La propiedad no puede reasignarse mediante una actualización y las consultas por usuario y estado de archivo disponen de un índice aplicable.
- [ ] [Phase 1] No se puede persistir más de una cuenta del mismo usuario con el mismo nombre normalizado y moneda, aunque una de ellas esté archivada.
- [ ] [Phase 2] Al entrar en `/`, el usuario ve un estado de carga y luego sus cuentas activas y archivadas por separado o un estado vacío, sin datos de otros usuarios.
- [ ] [Phase 2] Se puede crear una cuenta con nombre no vacío, tipo `cash` o `bank`, moneda `PEN` o `USD` y saldo inicial no negativo de hasta dos decimales; el resultado persiste tras recargar.
- [ ] [Phase 2] Valores inválidos permanecen en el formulario con una indicación comprensible y un fallo de Supabase permite reintentar sin crear una cuenta aparente.
- [ ] [Phase 2] Intentar crear otra cuenta con el mismo nombre normalizado y moneda muestra un error comprensible, conserva la cuenta existente y permite reintentar.
- [ ] [Phase 3] Editar una cuenta actualiza y persiste sus datos válidos sin permitir cambiar su propietario.
- [ ] [Phase 3] Archivar retira la cuenta del grupo activo sin eliminarla y reactivarla la devuelve al grupo activo con sus datos intactos.
- [ ] [Phase 3] Confirmar la eliminación mediante un diálogo accesible borra permanentemente la cuenta; cancelar el diálogo no modifica los datos.
- [ ] [Phase 3] Mientras una mutación está pendiente no puede enviarse de nuevo; si falla, la cuenta conserva su último estado confirmado y la acción puede reintentarse.
- [ ] [Final] Cada saldo se muestra en la moneda de su cuenta y coincide con `opening_balance`; no se calcula conversión ni total combinado entre PEN y USD.
- [ ] [Final] La gestión completa y el cierre de sesión pueden utilizarse con teclado, ratón y controles táctiles, conservan foco visible y no producen desplazamiento horizontal a 320 px ni en escritorio.
- [ ] [Final] La solución no introduce SSR, rutas de servidor, dependencias nuevas, movimientos, canales de pago ni tipos de cuenta adicionales.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- `cash` y `bank` son los únicos tipos iniciales porque ambos representan fondos mantenidos por la cuenta. Los canales de pago se modelarán por separado cuando estén vinculados a una cuenta existente.
- Una futura cuenta Yape independiente requerirá decidir su tipo en otra spec; esta spec no la fuerza a ser `cash`, `bank` ni canal de pago.
- PEN y USD se almacenan por cuenta sin conversión para evitar inventar tasas o mezclar importes no comparables.
- El saldo inicial es no negativo. Sobregiros y deudas se posponen hasta que exista una necesidad y un contrato específico.
- Se ofrecen archivo reversible y eliminación permanente: el archivo conserva historial conceptual, mientras que la eliminación permite corregir cuentas creadas por error antes de que existan movimientos.
- El saldo actual no se persiste por separado para evitar inconsistencias cuando una futura spec introduzca movimientos.
- Los nombres son únicos por usuario y moneda, sin distinguir mayúsculas/minúsculas y aplicando la regla a cuentas activas y archivadas; así se permite el mismo nombre en PEN y USD sin duplicar una cuenta dentro de una moneda.
- Se usa un diálogo propio y no `window.confirm` para que la confirmación de eliminación muestre el nombre de la cuenta, sea consistente con la interfaz y tenga acciones accesibles.

## Risks

- La eliminación es irreversible. La confirmación explícita reduce errores; cuando existan movimientos, su spec deberá restringir o redefinir la eliminación para preservar integridad financiera.
- Editar `opening_balance` es seguro mientras no existan movimientos. La futura spec que los introduzca deberá decidir si lo bloquea, lo transforma en un ajuste o recalcula el saldo.
- La configuración actual no expone automáticamente tablas nuevas a la Data API; omitir privilegios explícitos haría que operaciones válidas fallen aun con políticas RLS correctas.
