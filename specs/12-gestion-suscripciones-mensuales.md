# SPEC 12 — Gestión de suscripciones mensuales

> **Status:** Aprobado
> **Depends on:** SPEC 10, SPEC 11
> **Date:** 2026-08-19
> **Objective:** Permitir gestionar suscripciones mensuales que generen gastos automáticamente mediante Supabase Cron, con seguimiento de próximos cobros, fallos e historial en `/subscriptions` e Inicio.

## Scope

**In:**

- Suscripciones mensuales de importe fijo con nombre libre, cuenta, categoría de gasto, canal de pago opcional y primera fecha de cobro desde el día actual.
- Moneda derivada de la cuenta, sin conversión ni consolidación entre PEN y USD.
- Generación automática de gastos mediante Supabase Cron, ejecutado diariamente según `America/Lima`.
- Intento inmediato cuando la primera fecha de cobro sea hoy.
- Ajuste de los días 29, 30 o 31 al último día disponible del mes.
- Recuperación ordenada de períodos vencidos cuando Cron no se haya ejecutado, con protección idempotente contra duplicados.
- Registro independiente de cada período como generado, fallido u omitido, conservando los datos usados durante el intento.
- Fallos aislados por período cuando se incumplan las reglas vigentes de saldo o referencias financieras.
- Reintento manual u omisión confirmada de períodos fallidos, incluso después de cancelar la suscripción.
- Continuidad de los períodos posteriores aunque exista un fallo anterior pendiente.
- Creación, consulta, edición de períodos futuros, cancelación inmediata y eliminación únicamente cuando nunca haya existido un período.
- Cancelación terminal, sin reactivación, que conserva el historial e impide nuevos períodos.
- Bloqueo del archivo de cuentas, categorías o canales usados por suscripciones activas.
- Protección frente a eliminación o cambios de relación cuando existan suscripciones con historial.
- Gestión en `/subscriptions`, mostrando suscripciones activas y canceladas, próximo y último período y todas las excepciones pendientes u omitidas.
- Gastos generados visibles en `/movements` con indicación de su origen, manteniendo las operaciones normales de edición y eliminación.
- Conservación del período después de eliminar su movimiento para impedir que Cron lo regenere.
- Inclusión natural de los gastos generados en saldos, presupuestos y reportes existentes.
- Resumen independiente en Inicio con cobros de los próximos 30 días, fallos pendientes y totales separados por moneda.
- Estados de carga, vacío, error, envío, reintento y confirmación, con presentación accesible y adaptable.
- Persistencia en Supabase con RLS, privilegios mínimos, funciones programadas privadas y limpieza mediante `reset_app_data()`.

**Out of scope:**

- Frecuencias anuales, semanales o intervalos mensuales configurables.
- Importes variables, cobros por consumo o modificación automática de precios.
- Pausa, reanudación o reactivación de suscripciones canceladas.
- Fechas iniciales anteriores al día actual y generación retroactiva deliberada.
- Reintentos automáticos de períodos que ya fallaron.
- Modificación de períodos generados, fallidos u omitidos cuando cambia la plantilla.
- Regeneración de un gasto eliminado.
- Notificaciones push, correo electrónico, SMS o recordatorios fuera de la aplicación.
- Integraciones con bancos, proveedores, tarjetas o plataformas externas para comprobar cobros reales.
- Previsiones de suscripciones en Reportes o Presupuestos; únicamente se contabilizarán los movimientos efectivamente generados.
- Conversión de moneda o consolidación de PEN y USD.
- Edge Functions, SSR, rutas de servidor o nuevas dependencias.

## Data model

### `public.subscriptions`

```sql
id bigint generated always as identity primary key
user_id uuid not null
name text not null
account_id bigint not null
category_id bigint not null
category_type text not null default 'expense'
payment_channel_id bigint null
amount numeric(14,2) not null
billing_day smallint not null
first_charge_on date not null
next_charge_on date null
cancelled_at timestamptz null
created_at timestamptz not null default now()
```

Rules:

- `name` tendrá entre 1 y 100 caracteres después de recortar espacios; se permitirán nombres repetidos.
- `amount` será positivo y se transportará como string decimal de dos posiciones.
- `category_type` será siempre `expense`.
- `billing_day` estará entre 1 y 31.
- `first_charge_on` no podrá ser anterior a la fecha vigente en `America/Lima`.
- `next_charge_on` contendrá el siguiente período no intentado y será `null` después de cancelar.
- Una suscripción estará activa cuando `cancelled_at is null`.
- La cuenta y categoría pertenecerán al mismo `user_id`.
- El canal opcional pertenecerá al mismo usuario y cuenta.
- La moneda se derivará de la cuenta y no se almacenará duplicada.
- Las relaciones usarán claves foráneas compuestas con `user_id` e índices para cada acceso real.
- Un índice parcial sobre `(user_id, next_charge_on)` cubrirá únicamente suscripciones activas.

### `public.subscription_periods`

```sql
id bigint generated always as identity primary key
user_id uuid not null
subscription_id bigint not null
period_month date not null
due_on date not null
status text not null
snapshot_name text not null
snapshot_account_id bigint not null
snapshot_category_id bigint not null
snapshot_category_type text not null default 'expense'
snapshot_payment_channel_id bigint null
snapshot_amount numeric(14,2) not null
attempt_count integer not null default 1
failure_code text null
last_attempted_at timestamptz not null
generated_at timestamptz null
resolved_at timestamptz null
created_at timestamptz not null default now()
```

Rules:

- `period_month` será siempre el primer día del mes correspondiente.
- `status` aceptará `generated`, `failed` o `skipped`.
- `(subscription_id, period_month)` será único y constituirá la protección principal contra duplicados.
- Los campos `snapshot_*` conservarán la configuración usada en el primer intento.
- Un reintento usará el snapshot original y aumentará `attempt_count`.
- Un período omitido no podrá reintentarse ni generarse posteriormente.
- Un período generado conservará ese estado aunque su movimiento sea eliminado.
- Las referencias snapshot impedirán eliminar o cambiar relaciones financieras necesarias para interpretar el historial.

### Movement provenance

`public.movements` incorporará:

```sql
subscription_period_id bigint null
```

Rules:

- Tendrá una relación compuesta con `(subscription_period_id, user_id)`.
- Un índice único parcial impedirá más de un movimiento por período.
- El cliente no podrá asignar ni modificar esta columna.
- La generación programada será la única operación autorizada para establecerla.
- Editar el movimiento no modificará la suscripción ni su período.
- Eliminarlo conservará el período como `generated`, evitando su regeneración.

### Scheduled processing

- `private.process_due_subscriptions()` procesará períodos con `next_charge_on` menor o igual a la fecha vigente en Lima.
- Cada suscripción se bloqueará durante su procesamiento para evitar carreras entre Cron, altas y reintentos.
- Los períodos se procesarán por fecha ascendente y los errores se aislarán para no revertir el lote completo.
- Después de cada intento, exitoso o fallido, `next_charge_on` avanzará un mes usando `billing_day`.
- Para días inexistentes se usará el último día del mes sin modificar `billing_day`.
- Un trigger procesará inmediatamente las altas cuyo `first_charge_on` sea hoy.
- Supabase Cron ejecutará el job `cashpt-process-due-subscriptions` diariamente a las `05:05 UTC`, equivalentes a las `00:05` de `America/Lima`.
- `private.validate_movement()` dejará de depender de `auth.uid()` para sumar transferencias durante una ejecución Cron y usará el propietario financiero del movimiento.
- Las funciones privilegiadas estarán fuera del esquema expuesto, usarán `search_path = ''` y tendrán sus permisos revocados a `public`, `anon` y `authenticated`.

### Public operations

- `public.retry_subscription_period(period_id bigint)` reintentará exclusivamente un período `failed` del usuario autenticado.
- `public.skip_subscription_period(period_id bigint)` marcará como `skipped` exclusivamente un período `failed` propio.
- `public.get_upcoming_subscriptions(window_days integer default 30)` devolverá próximos cobros, fallos abiertos y totales por moneda usando la fecha canónica de Lima.
- Las mutaciones verificarán propiedad mediante `auth.uid()` y no aceptarán un `user_id` proporcionado por la interfaz.

### Usage and protections

Las vistas existentes incorporarán:

```text
subscription_count
active_subscription_count
```

Se aplicará a:

- `public.account_balances`.
- `public.category_usage`.
- `public.payment_channel_usage`.

`active_subscription_count` bloqueará el archivo. `subscription_count` protegerá eliminación y cambios de relación cuando exista historial retenido. Los conteos usarán agregaciones independientes o `count(distinct ...)` para no multiplicar movimientos ni presupuestos.

### TypeScript contracts

`src/lib/subscriptions/types.ts` definirá:

- `Subscription`.
- `SubscriptionInput`.
- `SubscriptionPeriod`.
- `UpcomingSubscription`.
- `UpcomingSubscriptionSummary`.
- `SubscriptionServiceResult<T>`.

`src/lib/movements/types.ts` añadirá `subscription_period_id` a `Movement`, pero no a `MovementInput`.

### Security and cleanup

- `subscriptions` y `subscription_periods` tendrán RLS habilitado y políticas separadas por operación.
- `anon` no tendrá acceso.
- `authenticated` solo accederá a filas propias.
- Los períodos solo podrán cambiar de estado mediante las operaciones controladas.
- `public.reset_app_data()` truncará períodos antes de suscripciones y conservará su ejecución exclusiva para `service_role`.

## Implementation plan

### Phase 1 — Persistencia y generación idempotente

1. Crear mediante Supabase CLI la migración `create_monthly_subscriptions` con `public.subscriptions`, `public.subscription_periods`, restricciones, claves compuestas, índices, RLS y privilegios mínimos.
2. Extender `public.movements` con `subscription_period_id`, su relación compuesta, unicidad parcial y protección para que el cliente no pueda establecer ni modificar la procedencia.
3. Crear la migración `process_due_subscriptions` con el cálculo mensual para días 1–31, snapshots, recuperación de vencidos, bloqueo concurrente y aislamiento de errores por período.
4. Corregir `private.validate_movement()` para validar ejecuciones sin JWT usando el propietario financiero en lugar de depender de `auth.uid()`.
5. Añadir el procesamiento inmediato de altas para hoy, las operaciones controladas de reintento y omisión y el job `cashpt-process-due-subscriptions`.
6. Crear la migración `subscription_usage_and_upcoming` para ampliar las vistas de uso, proteger dependencias, exponer próximos 30 días y actualizar `reset_app_data()`.
7. Añadir `supabase/tests/monthly_subscriptions.sql` para verificar RLS, calendario, recuperación, concurrencia, fallos, reintentos, omisiones y no regeneración.

### Phase 2 — Contratos y servicios

1. Crear `src/lib/subscriptions/types.ts` con los contratos de suscripción, período, próximos cobros, resumen monetario y resultados del servicio.
2. Crear `src/lib/subscriptions/subscription-service.ts` con listado, alta, edición futura, cancelación terminal y eliminación sin períodos.
3. Incorporar al servicio la carga de próximos 30 días, reintento y omisión, normalización decimal y traducción de errores.
4. Extender `src/lib/movements/types.ts` y `movement-service.ts` para leer la procedencia sin aceptarla como entrada de operaciones manuales.
5. Extender los tipos y servicios de cuentas, categorías y canales con `subscription_count` y `active_subscription_count`.
6. Verificar los contratos con `bun test` y `bun run check`.

### Phase 3 — Gestión operativa

1. Crear `src/routes/(protected)/subscriptions/+page.svelte` con carga, formulario, suscripciones activas y canceladas, próximo y último período.
2. Implementar edición de configuración futura, cancelación confirmada y eliminación solo cuando no exista ningún período.
3. Añadir la gestión de fallos con reintento y omisión confirmada, conservando el último estado confirmado durante cada mutación.
4. Actualizar `/accounts`, `/categories` y `/payment-channels` para mostrar dependencias y aplicar las protecciones definidas.
5. Actualizar `/movements` para identificar gastos generados por suscripción sin restringir su edición o eliminación.
6. Añadir `/subscriptions` a `navigation.ts`, incorporar su icono en `AppIcon.svelte` y ubicarla dentro de “Más” en móvil.
7. Ajustar `src/routes/layout.css` reutilizando los primitives y patrones operativos existentes.

### Phase 4 — Próximos cobros en Inicio

1. Crear `src/lib/components/subscriptions/UpcomingSubscriptionsList.svelte` para presentar próximos cobros, fallos y totales separados por moneda.
2. Integrar la carga independiente en `src/routes/(protected)/+page.svelte`, con error y reintento propios que no oculten dashboard ni presupuestos.
3. Añadir acceso a `/subscriptions` desde el resumen y completar estados vacíos, etiquetas de procedencia y fechas de Lima.
4. Verificar teclado, lector de pantalla, foco, controles táctiles y ausencia de desplazamiento horizontal a `320px`, `768px`, `1024px` y `1280px`.
5. Ejecutar `bunx supabase test db`, `bun run check`, `bun test` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] `subscriptions` y `subscription_periods` aplican propiedad por usuario, importes positivos, categoría `expense`, fechas válidas y relaciones compatibles con cuenta, categoría y canal.
- [ ] [Phase 1] Un usuario autenticado solo puede consultar y mutar sus suscripciones; otro usuario y `anon` no pueden acceder a ellas ni a sus períodos. (MANUAL)
- [ ] [Phase 1] Crear una suscripción con primera fecha hoy intenta el cobro inmediatamente; una fecha posterior no genera ningún movimiento antes de su vencimiento.
- [ ] [Phase 1] Una recurrencia configurada para los días 29, 30 o 31 usa el último día disponible y recupera el día original en meses que sí lo contienen.
- [ ] [Phase 1] Cron procesa todos los períodos vencidos en orden después de una interrupción y la unicidad por suscripción y mes impide duplicados incluso ante ejecuciones concurrentes.
- [ ] [Phase 1] Cada intento conserva nombre, importe, cuenta, categoría, canal y fecha en su snapshot y una edición posterior de la suscripción no cambia ese período.
- [ ] [Phase 1] Un gasto automático respeta las mismas reglas de saldo, cuenta, categoría y canal que un movimiento manual, incluyendo los saldos derivados de transferencias.
- [ ] [Phase 1] Un fallo registra su causa sin revertir otros períodos del lote ni impedir que los meses siguientes sean intentados.
- [ ] [Phase 1] Reintentar un período fallido usa su snapshot, aumenta el contador de intentos y crea como máximo un movimiento.
- [ ] [Phase 1] Omitir un período fallido exige confirmación y evita cualquier reintento o generación posterior.
- [ ] [Phase 1] Editar o eliminar un movimiento generado no modifica la suscripción; eliminarlo conserva el período y Cron no lo vuelve a crear.
- [ ] [Phase 1] Una suscripción activa bloquea el archivo de su cuenta, categoría o canal; cualquier suscripción con historial retenido protege esas referencias frente a eliminación o cambios incompatibles.
- [ ] [Phase 1] `reset_app_data()` elimina movimientos, períodos y suscripciones en orden seguro y continúa siendo ejecutable únicamente por `service_role`.
- [ ] [Phase 2] El servicio no acepta `user_id` desde la interfaz, transporta importes como strings de dos decimales y traduce errores de sesión, validación, dependencia, saldo, concurrencia y estado.
- [ ] [Phase 2] `Movement` expone `subscription_period_id`, pero `MovementInput` no permite establecer ni modificar esa procedencia.
- [ ] [Phase 2] Los servicios de cuentas, categorías y canales exponen conteos totales y activos sin multiplicar sus conteos actuales de movimientos, transferencias o presupuestos.
- [ ] [Phase 3] `/subscriptions` muestra por separado suscripciones activas y canceladas, con próximo cobro, último período y estados de carga, vacío y error reintentable.
- [ ] [Phase 3] El alta exige nombre, importe positivo, primera fecha desde hoy, cuenta activa y categoría de gasto activa; el canal es opcional y, si se elige, pertenece a la cuenta.
- [ ] [Phase 3] Editar una suscripción afecta únicamente períodos todavía no intentados y conserva los snapshots generados, fallidos u omitidos.
- [ ] [Phase 3] Cancelar exige confirmación, elimina `next_charge_on`, conserva el historial y no impide resolver fallos anteriores.
- [ ] [Phase 3] Una suscripción solo puede eliminarse cuando nunca tuvo períodos y una suscripción cancelada no puede reactivarse.
- [ ] [Phase 3] Los fallos abiertos pueden reintentarse u omitirse con confirmación, estado pendiente y protección contra envíos duplicados.
- [ ] [Phase 3] Cuentas, categorías y canales comunican las dependencias de suscripciones y no ofrecen acciones que PostgreSQL rechazará.
- [ ] [Phase 3] Los gastos automáticos muestran “Generado por suscripción” en `/movements` y conservan las acciones normales de edición y eliminación.
- [ ] [Phase 3] `/subscriptions` está disponible en escritorio y dentro de “Más” en móvil sin desplazar los cuatro destinos principales.
- [ ] [Phase 4] Inicio muestra cobros activos con vencimiento entre hoy y los próximos 30 días usando la fecha canónica de `America/Lima`.
- [ ] [Phase 4] Inicio muestra fallos abiertos y totales independientes para PEN y USD sin convertir ni consolidar monedas.
- [ ] [Phase 4] Un fallo al cargar suscripciones no oculta el dashboard, presupuestos ni reportes disponibles y ofrece un reintento independiente.
- [ ] [Final] Los movimientos generados actualizan saldos y se incluyen naturalmente en presupuestos y reportes como gastos confirmados, sin incorporar previsiones.
- [ ] [Final] La solución no añade frecuencias adicionales, importes variables, reactivación, notificaciones, integración con proveedores, Edge Functions, SSR, rutas de servidor ni dependencias.
- [ ] [Final] Formularios, confirmaciones, reintentos, navegación y estados son operables con teclado, lector de pantalla y controles táctiles, mantienen foco visible y no desbordan a `320px`, `768px`, `1024px` ni `1280px`. (MANUAL)
- [ ] [Final] `bunx supabase test db`, `bun run check`, `bun test` y `bun run build` finalizan correctamente.

## Decisions

- **Sí:** suscripciones únicamente mensuales y de importe fijo, porque cubren el alcance inicial sin convertir el módulo en un motor genérico de recurrencias.
- **No:** frecuencias semanales, anuales o intervalos configurables; requieren reglas de calendario propias y quedan para otra spec.
- **Sí:** Supabase Cron con una función privada de PostgreSQL, porque debe funcionar aunque la aplicación esté cerrada.
- **No:** generación al abrir la aplicación, porque perdería su carácter automático.
- **No:** Edge Function programada, porque añade despliegue y secretos sin aportar valor para una operación íntegramente transaccional.
- **Sí:** fecha canónica de `America/Lima` y ejecución diaria a las `00:05`, evitando depender de la zona del navegador o de la sesión PostgreSQL.
- **Sí:** primera fecha exacta desde hoy e intento inmediato cuando sea hoy, para eliminar ambigüedad sobre el primer período.
- **Sí:** conservar el día 1–31 y ajustar únicamente los meses cortos a su último día, evitando que febrero desplace permanentemente la recurrencia.
- **Sí:** separar `subscriptions` y `subscription_periods`, porque la plantilla mutable y el historial inmutable tienen ciclos distintos.
- **Sí:** snapshots por período, para que cambios futuros de importe o referencias no reescriban intentos anteriores.
- **Sí:** unicidad por suscripción y mes como garantía de idempotencia, en lugar de comprobar si todavía existe un movimiento.
- **Sí:** períodos independientes; un fallo no bloquea los meses siguientes.
- **Sí:** reintento u omisión manual de fallos.
- **No:** reintentos automáticos de períodos fallidos, porque podrían registrar gastos inesperados después de cambiar el saldo.
- **Sí:** movimientos generados editables y eliminables como cualquier gasto confirmado.
- **Sí:** conservar el marcador del período después de eliminar su movimiento, para impedir la regeneración.
- **Sí:** cuenta y categoría de gasto obligatorias, canal de pago opcional y moneda derivada de la cuenta.
- **Sí:** cancelación inmediata y terminal, conservando historial y fallos anteriores.
- **No:** pausa, reanudación o reactivación, porque añaden estados y reglas de calendario fuera del alcance mensual inicial.
- **Sí:** eliminación solo cuando nunca existieron períodos, para no perder trazabilidad.
- **Sí:** suscripciones activas bloquean el archivo de sus dependencias; cualquier historial retenido protege su eliminación o cambio de relación.
- **Sí:** gestión completa en `/subscriptions` y resumen de próximos 30 días en Inicio.
- **No:** previsiones en Reportes o Presupuestos; esos módulos solo contabilizan movimientos efectivamente generados.
- **No:** notificaciones externas o integración con proveedores de cobro.
- **Sí:** carga de suscripciones independiente del dashboard y presupuestos, para que un fallo parcial no oculte información financiera válida.
- **Sí:** cambio aditivo sin `Supersedes`, porque no reemplaza ninguna regla implementada por specs anteriores.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Cron no dispone de `auth.uid()` y el validador actual podría ignorar transferencias al calcular el saldo. | Usar el propietario financiero del movimiento dentro de `private.validate_movement()` y probar movimientos manuales y programados. |
| Cron, el alta inmediata y un reintento manual podrían procesar simultáneamente el mismo período. | Aplicar unicidad por suscripción y mes, bloqueo de filas y operaciones transaccionales idempotentes. |
| Una interrupción prolongada podría acumular varios períodos vencidos. | Recuperarlos en orden cronológico, aislar cada error y verificar que el job permanezca dentro del límite operativo de Supabase Cron. |
| Un gasto automático puede incumplir saldo o referencias financieras. | Registrar un período `failed` sin debilitar invariantes ni revertir otros cobros y exigir resolución manual. |
| Usar la zona del navegador o `current_date` directamente puede cambiar el día efectivo cerca de medianoche. | Calcular fechas canónicas con `clock_timestamp() at time zone 'America/Lima'`. |
| Ajustar el 31 a febrero podría desplazar permanentemente la recurrencia al día 28. | Conservar `billing_day` y calcular cada vencimiento contra el mes objetivo. |
| Eliminar un movimiento podría hacerlo parecer pendiente y provocar su regeneración. | Usar el período durable como marcador de procesamiento, independientemente de que el movimiento siga existiendo. |
| Ampliar las vistas de uso con nuevas relaciones puede multiplicar conteos actuales. | Usar agregaciones independientes o `count(distinct ...)` y cubrir movimientos, transferencias, presupuestos y suscripciones con pruebas SQL. |
| Las funciones programadas privilegiadas podrían exponer operaciones entre usuarios. | Mantenerlas en esquema privado, fijar `search_path = ''`, revocar ejecución y validar propiedad en cada operación pública. |
| Una edición podría alterar silenciosamente un cobro fallido anterior. | Reintentar siempre con el snapshot del primer intento y aplicar ediciones solo a períodos no intentados. |
| Añadir otro destino puede desbordar la navegación lateral en pantallas de poca altura. | Mantener Suscripciones dentro de “Más” en móvil y validar anchuras y alturas reducidas. |
| Un proyecto Supabase pausado no ejecutará Cron mientras permanezca inactivo. | Recuperar todos los períodos vencidos al reanudarse la base de datos sin generar duplicados. |
