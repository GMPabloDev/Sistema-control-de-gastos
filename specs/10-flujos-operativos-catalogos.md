# SPEC 10 — Flujos operativos y catálogos

> **Status:** Implementado
> **Depends on:** SPEC 09
> **Date:** 2026-08-18
> **Objective:** Rediseñar los flujos protegidos de cuentas, movimientos, transferencias y catálogos para que sean consistentes, claros y utilizables en móvil sin alterar las reglas financieras ni los contratos de Supabase.

## Scope

**In:**

- Rediseñar el contenido y las interacciones de `/accounts`, `/movements`, `/transfers`, `/categories` y `/payment-channels` dentro del shell visual de SPEC 08.
- Mantener en cada ruta las operaciones ya implementadas: crear, listar, editar, archivar, reactivar y eliminar cuando el contrato vigente lo permita.
- Unificar jerarquía de encabezados, formularios, agrupación de activos y archivados, tarjetas de historial, acciones y mensajes operativos mediante los primitives existentes de `src/lib/components/ui/`.
- Crear un diálogo de confirmación reutilizable para eliminaciones, con foco, teclado, estado pendiente y acciones explícitas.
- Mostrar estados de carga, vacío, error con reintento, envío, mutación pendiente y error contextual sin presentar cambios no confirmados como persistidos.
- Mantener las restricciones existentes de cuentas, movimientos, categorías, canales de pago y transferencias, incluyendo sus dependencias y protecciones por historial.
- Migrar los textos operativos de estas rutas a español de Perú, conservando `lang="es-PE"` y los formatos financieros ya definidos.
- Verificar la operación con teclado, lectores de pantalla, controles táctiles y anchos de `320px`, `768px`, `1024px` y `1280px`.

**Out of scope:**

- Migraciones, tablas, vistas, RPC, RLS, privilegios, servicios de Supabase o tipos de dominio nuevos.
- Cambios en las URLs, reglas de saldo, atomicidad, categorías obligatorias, canales opcionales, cuentas archivadas o protecciones financieras.
- Rediseño del dashboard de `/`, `/reports`, `/login` o del shell de navegación global.
- Búsqueda, filtros avanzados, paginación, importación, exportación, deshacer, operaciones masivas o persistencia de preferencias.
- Nuevos tipos de cuenta, categorías predefinidas, canales con saldo propio, tarjetas de crédito, recurrencias o fechas futuras.

## Contracts and data

- No se crearán migraciones ni se modificará el esquema de Supabase. Las páginas continuarán consumiendo `account-service.ts`, `movement-service.ts`, `transfer-service.ts`, `category-service.ts` y `payment-channel-service.ts` con sus tipos actuales.
- Las rutas conservarán sus URLs y todos los campos de entrada definidos por SPEC 02, SPEC 03, SPEC 04, SPEC 05 y SPEC 06. La interfaz no aceptará ni enviará nuevos datos de dominio.
- Las mutaciones conservarán el último estado confirmado hasta recibir una respuesta exitosa de Supabase. Un error mostrará el contexto de la operación y permitirá reintentar sin duplicar el envío.
- Las eliminaciones usarán `src/lib/components/operations/ConfirmDialog.svelte`, basado en el elemento `dialog`, con nombre del registro, cancelación, confirmación, cierre con `Escape`, foco visible y bloqueo mientras la mutación esté pendiente.
- Se reutilizarán `Button`, `TextField`, `Surface`, `Alert`, `PageState` y `ToastRegion` de `src/lib/components/ui/`; no se creará un framework genérico de formularios ni una biblioteca de componentes nueva.
- Los movimientos nuevos solo ofrecerán cuentas y canales activos compatibles, mantendrán categorías activas compatibles con el tipo y conservarán identificadas las referencias archivadas válidas durante una edición. Las transferencias nuevas solo ofrecerán extremos activos, distintos y de la misma moneda.

## Implementation plan

### Phase 1 — Flujo operativo de cuentas

1. Crear `src/lib/components/operations/ConfirmDialog.svelte` y aplicar los primitives existentes a `src/routes/(protected)/accounts/+page.svelte`, manteniendo los servicios, campos, acciones y protecciones de cuentas vigentes.
2. Reorganizar `/accounts` como flujo de gestión con encabezado, creación, grupos activo/archivado, tarjetas de saldo vigente y saldo inicial, edición contextual y acciones claramente separadas.
3. Ajustar `src/routes/layout.css` únicamente para las superficies, formularios, tarjetas, acciones, estados y diálogo utilizados por `/accounts`, y validar la ruta con `bun run check`.

### Phase 2 — Catálogos de categorías y canales

1. Rediseñar `src/routes/(protected)/categories/+page.svelte` con el patrón de catálogo de Phase 1, conservando tipo, unicidad, archivo, reactivación, conteo de movimientos y protección de categorías usadas.
2. Rediseñar `src/routes/(protected)/payment-channels/+page.svelte` con el mismo patrón, conservando la selección exclusiva de cuentas bancarias activas, el vínculo histórico, los tipos permitidos y el conteo de movimientos.
3. Integrar el diálogo compartido, estados de carga/vacío/error/envío y mensajes en español de Perú en ambos catálogos; verificar que cada mutación actualice la interfaz solo después de la confirmación del servicio.

### Phase 3 — Flujos de movimientos y transferencias

1. Rediseñar `src/routes/(protected)/movements/+page.svelte` separando el alta del historial y haciendo explícitas las relaciones entre cuenta, tipo, categoría y canal, sin cambiar las reglas de saldo ni las asignaciones archivadas válidas.
2. Rediseñar `src/routes/(protected)/transfers/+page.svelte` para hacer visible el recorrido origen-destino, la moneda compartida, el importe, la fecha y la descripción, manteniendo la atomicidad y las restricciones del servicio.
3. Completar la integración visual de edición, eliminación confirmada, estados parciales y reintentos en ambos flujos, y validar conjuntamente las cinco rutas operativas con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] `/accounts` presenta creación, cuentas activas y archivadas, saldo vigente, saldo inicial, protecciones y acciones de ciclo de vida en una jerarquía operativa clara sin perder ninguna operación vigente.
- [ ] [Phase 1] Crear, editar, archivar, reactivar y eliminar una cuenta conserva el último estado confirmado ante errores; eliminar exige confirmación explícita y no puede enviarse dos veces mientras está pendiente.
- [ ] [Phase 1] El diálogo reutilizable de eliminación puede abrirse, cancelarse, confirmarse y cerrarse con `Escape`, conserva foco visible y devuelve el foco al control que lo abrió.
- [ ] [Phase 2] `/categories` conserva la separación entre activas y archivadas, impide nuevas combinaciones incompatibles y comunica que una categoría usada no puede cambiar de tipo ni eliminarse.
- [ ] [Phase 2] `/payment-channels` solo permite crear o reasignar canales a cuentas bancarias activas, conserva referencias archivadas de movimientos y comunica las protecciones de canales usados.
- [ ] [Phase 2] Ambos catálogos muestran estados de carga, vacío, error con reintento, envío y error contextual, y sus mutaciones solo reflejan resultados confirmados por el servicio.
- [ ] [Phase 3] `/movements` mantiene cuentas, categorías y canales compatibles en altas y ediciones; una selección de canal fija la cuenta, y una referencia archivada válida permanece identificada sin ofrecerse para nuevas asignaciones.
- [ ] [Phase 3] `/transfers` solo permite altas con cuentas activas, distintas y de la misma moneda, y conserva edición, eliminación, fechas no futuras y rechazo de saldos inválidos mediante el servicio existente.
- [ ] [Phase 3] Los historiales de movimientos y transferencias muestran estados vacíos, errores reintentables, edición contextual y confirmación de eliminación sin retirar ni modificar datos antes de una respuesta exitosa.
- [ ] [Final] Las cinco rutas usan una jerarquía visual y un lenguaje operativo coherentes, con textos y formatos de español de Perú, sin modificar el dashboard, reportes, shell, login, URLs ni contratos de datos.
- [ ] [Final] Formularios, selectores, acciones, diálogos, mensajes y reintentos son operables con teclado y controles táctiles, tienen nombres accesibles, foco visible y no producen desplazamiento horizontal a `320px`, `768px`, `1024px` ni `1280px`. (MANUAL)
- [ ] [Final] La solución no añade dependencias, migraciones, RPC, reglas financieras, operaciones masivas, filtros, paginación, persistencia visual, SSR ni rutas de servidor.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Se reutilizan los primitives de SPEC 08 y se añade únicamente `ConfirmDialog.svelte`, porque las cinco rutas necesitan el mismo patrón de confirmación y no justifican un sistema genérico de formularios.
- Se separan catálogos y flujos transaccionales en fases distintas para revisar primero la presentación y el ciclo de vida de entidades antes de propagar sus selectores a movimientos y transferencias.
- Se conservan las mutaciones confirmadas sin actualización optimista: el saldo, el historial y los conteos no deben comunicar un resultado que PostgreSQL todavía no confirmó.
- Se mantienen las URLs actuales para que el rediseño sea visual y operativo, no una reorganización de navegación ni de arquitectura.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Extraer el diálogo común puede cambiar el foco o el cierre de una ruta existente. | Validar el ciclo de apertura, cancelación, `Escape`, confirmación y retorno de foco en cada ruta antes de reutilizarlo en la siguiente fase. |
| Los formularios con selectores dependientes pueden perder una selección válida al cambiar tipo, cuenta o canal. | Derivar las opciones desde los datos cargados, conservar referencias archivadas solo en edición y bloquear el envío cuando no exista una combinación compatible. |
| El contenido operativo actual usa patrones visuales y textos heredados diferentes entre rutas. | Migrar una fase por vez sobre `src/routes/layout.css`, reutilizar tokens y revisar las cinco rutas antes de retirar selectores obsoletos. |
| Las tarjetas con muchas acciones pueden desbordarse en pantallas pequeñas. | Priorizar una acción principal, permitir que las acciones secundarias ocupen varias líneas y comprobar explícitamente los cuatro anchos definidos. |
