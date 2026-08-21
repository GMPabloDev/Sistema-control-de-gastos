# SPEC 13 — Refinamiento visual y semántica financiera

> **Status:** Aprobado
> **Date:** 2026-08-20
> **Objective:** Refinar toda la interfaz oscura de CashPT para que ingresos, gastos, estados y acciones se reconozcan con rapidez mediante una jerarquía visual coherente, accesible y adaptable.

## Scope

**In:**

- Sustituir la paleta oscura actual por una base grafito cálido con fondos carbón, texto marfil, acciones ámbar, ingresos esmeralda y gastos coral, sin incorporar tema claro ni selector de apariencia.
- Unificar fondo, superficies, bordes, elevación, espaciado, tipografía, encabezados, formularios, botones, tarjetas, badges, estados y diálogos mediante los tokens y primitives existentes.
- Rediseñar todos los botones con radio moderado, altura táctil cómoda, jerarquías primaria, secundaria y ghost, e iconos acompañados por texto cuando haya espacio.
- Reservar la familia verde exclusivamente para ingresos y la familia roja o coral exclusivamente para gastos, con tratamientos suaves de fondo, borde, icono, etiqueta e importe.
- Distinguir ingreso y gasto mediante texto, signo, iconografía y estructura además del color.
- Separar los colores financieros de los estados del sistema: éxito, error, advertencia e información usarán tokens propios y no reutilizarán `--color-income` ni `--color-expense`.
- Mantener neutras las cuentas, transferencias, monedas, saldos, acciones y entidades sin tipo financiero; un saldo positivo no se presentará automáticamente como ingreso ni uno negativo como gasto.
- Aplicar la jerarquía refinada a `/login`, el shell, `/`, `/accounts`, `/movements`, `/transfers`, `/reports`, `/budgets`, `/categories`, `/payment-channels` y `/subscriptions`.
- Conservar el sidebar, la navegación inferior, el menú Más, la separación entre dashboard y cuentas y todas las URLs actuales.
- Reutilizar IBM Plex Sans, el monograma, `AppIcon.svelte`, los SVG inline y los componentes existentes, sin instalar paquetes de iconos ni requerir imágenes externas.
- Mantener estados de carga, vacío, error completo, error parcial, éxito, restricción y reintento comprensibles y consistentes en todas las rutas.
- Consolidar estilos heredados o no aplicados después de migrar sus consumidores, incluida la discrepancia actual entre `.accounts-management-page` y la clase raíz de `/accounts`.
- Conservar accesibilidad WCAG 2.2 AA aplicable, objetivos táctiles de al menos `44 × 44px`, movimiento reducido y comportamiento responsive desde `320px`.

**Out of scope:**

- Cambiar modelos de datos, servicios, Supabase, migraciones, RLS, autenticación, cálculos financieros o reglas de negocio.
- Añadir métricas, gráficos, filtros, búsquedas, paginación, operaciones, rutas o contenido funcional.
- Reorganizar la arquitectura de navegación, mover páginas o convertir `/accounts` en un destino global nuevo.
- Añadir tema claro, selector de tema, preferencias visuales persistentes o personalización por usuario.
- Incorporar fotografías, ilustraciones remotas, CDN, librerías de componentes, paquetes de iconos o librerías de gráficos.
- Sustituir IBM Plex Sans, el monograma de CashPT o los contratos accesibles de los gráficos existentes.
- Añadir animaciones ornamentales; el movimiento seguirá siendo breve, prescindible y desactivable.

## Contracts and data

Esta spec no introduce datos de dominio, persistencia ni contratos de Supabase. Todas las rutas conservarán los servicios, tipos, campos, validaciones, mutaciones confirmadas y estados funcionales vigentes.

### Semántica visual

- `src/routes/layout.css` reemplazará la paleta base actual por estos contratos de grafito cálido:

```css
:root {
	--color-canvas: #100f0e;
	--color-surface: #181614;
	--color-surface-raised: #211e1b;
	--color-border: #403a35;
	--color-border-strong: #74685d;
	--color-text: #f5efe6;
	--color-text-muted: #b8ada1;
	--color-accent: #e8a93e;
	--color-accent-strong: #f3be5e;
	--color-on-accent: #241907;
	--color-income: #58c995;
	--color-expense: #f07a6a;
	--color-status-success: #83b9ff;
	--color-status-error: #d6a2e8;
	--color-status-warning: #e9c46a;
	--color-status-info: #76c7d3;
}
```

- Ingreso y gasto añadirán variantes derivadas de superficie y borde a partir de esmeralda y coral, sin valores hardcodeados repetidos en rutas o componentes.
- Los estados generales tendrán tokens independientes para éxito, error, advertencia e información. `Alert.svelte`, `ToastRegion.svelte`, errores de campos y acciones destructivas dejarán de consumir los tokens financieros.
- El acento ámbar continuará identificando marca, navegación activa, foco y acciones primarias; no representará ingreso ni gasto.
- La dirección de una comparación, como “Subió” o “Bajó”, será neutral respecto del tipo financiero y se comunicará mediante texto y símbolo. El verde o rojo de una tarjeta dependerá de que la métrica sea ingreso o gasto, no de la dirección del cambio.
- Transferencias usarán un tratamiento neutral con origen, flecha y destino explícitos. Presupuestos y suscripciones podrán usar acentos de gasto únicamente en importes o bloques que representen una salida de dinero; sus estados operativos usarán los tokens del sistema.
- Ingresos y gastos conservarán siempre una etiqueta textual y un signo o icono diferenciador; el color nunca será la única señal.

### Componentes y recursos

- `src/lib/components/ui/Surface.svelte` incorporará un tono tipado `neutral | income | expense` sin crear un segundo componente genérico de tarjeta.
- `src/lib/components/ui/Button.svelte` conservará `primary | secondary | ghost`: `primary` usará relleno ámbar, `secondary` fondo neutral y borde fuerte, y `ghost` fondo transparente. Todos tendrán radio moderado, altura mínima de `44px`, foco visible y estados hover, pendiente y deshabilitado distinguibles sin depender solo de opacidad.
- Los botones de crear, guardar, editar, reintentar y navegación contextual mostrarán texto e icono cuando exista un símbolo inequívoco. Solo cerrar, menú y controles compactos universalmente reconocibles podrán usar únicamente icono, siempre con nombre accesible y objetivo de `44 × 44px`.
- Eliminar, cancelar definitivamente y omitir usarán tratamiento neutral diferenciado, verbo e icono explícitos y confirmación; no usarán el coral financiero como color de peligro.
- `src/lib/components/ui/Alert.svelte`, `src/lib/components/ui/ToastRegion.svelte` y `src/lib/components/ui/TextField.svelte` consumirán exclusivamente tokens de interacción y estado para errores y confirmaciones.
- `src/lib/components/ui/AppIcon.svelte` seguirá siendo el catálogo local de iconos. Los iconos nuevos, si una superficie existente realmente los necesita, se añadirán como SVG inline dentro del mismo componente.
- `src/lib/components/reports/MetricComparisonCard.svelte`, `CategoryBarList.svelte` y `TrendChart.svelte` conservarán sus datos y accesibilidad, pero aplicarán la semántica financiera refinada.
- No se necesitan archivos nuevos de imágenes, SVG externos, fuentes ni configuración.

## Implementation plan

### Phase 1 — Fundamentos, acceso y shell

1. Sustituir en `src/routes/layout.css` la paleta actual por el contrato grafito cálido y ordenar los tokens de canvas, superficies, texto, bordes, foco, ingreso, gasto y estados del sistema; incorporar los tokens faltantes realmente consumidos y mantener temporalmente solo los selectores heredados que aún tengan consumidores.
2. Extender `src/lib/components/ui/Surface.svelte` con los tonos `neutral`, `income` y `expense`, y migrar `Alert.svelte`, `ToastRegion.svelte` y `TextField.svelte` para que éxito y error no reutilicen colores financieros.
3. Rediseñar `Button.svelte` con radio moderado, jerarquías ámbar/borde/ghost, icono más texto, foco, pendiente y deshabilitado; aplicar el mismo contrato a enlaces con apariencia de botón y mantener las acciones destructivas neutrales con confirmación.
4. Refinar `src/routes/login/+page.svelte`, `src/lib/components/shell/AppNavigation.svelte`, `src/routes/(protected)/+layout.svelte`, `AppBrand.svelte` y `AppIcon.svelte` con una jerarquía oscura consistente, estados activos claros y recursos exclusivamente locales.
5. Verificar `/login` y el shell protegido con teclado, movimiento reducido y anchos de `320px`, `768px`, `1024px` y `1280px`, y ejecutar `bun run check` y `bun run build` antes de propagar el sistema visual.

### Phase 2 — Lectura financiera inmediata

1. Aplicar tarjetas de ingreso verdes, tarjetas de gasto rojas o coral y resultado neto neutral en `src/routes/(protected)/+page.svelte`, `src/routes/(protected)/reports/+page.svelte` y los componentes de `src/lib/components/reports/`, manteniendo valores, filtros, gráficos, tablas y cargas independientes.
2. Refinar `src/routes/(protected)/movements/+page.svelte` para que cada movimiento identifique tipo, signo, icono, categoría, cuenta e importe de forma escaneable en lectura y edición, sin cambiar las opciones ni reglas del formulario.
3. Aplicar la misma semántica a los tipos de `src/routes/(protected)/categories/+page.svelte`, evitando que categorías de ingreso y gasto compartan un badge visual indistinguible.
4. Refinar `src/routes/(protected)/budgets/+page.svelte`, `src/lib/components/budgets/BudgetProgressList.svelte`, `src/routes/(protected)/subscriptions/+page.svelte` y `src/lib/components/subscriptions/UpcomingSubscriptionsList.svelte`, separando salidas de dinero, progreso y estados operativos.
5. Verificar en estas cinco superficies los estados de carga, vacío, error total, error parcial, reintento y datos disponibles, además de `bun run check` y `bun run build`.

### Phase 3 — Flujos operativos y consolidación responsive

1. Aplicar el sistema neutral de superficies, formularios, metadatos y acciones a `src/routes/(protected)/accounts/+page.svelte`, corrigiendo su clase raíz para que consuma el estilo vigente en vez de conservar la capa azul heredada.
2. Refinar `src/routes/(protected)/transfers/+page.svelte` y `src/routes/(protected)/payment-channels/+page.svelte` con tarjetas neutrales, relaciones explícitas y acciones consistentes, sin representar transferencias o canales como ingreso o gasto.
3. Unificar confirmaciones, acciones destructivas, estados archivado/cancelado, restricciones y edición inline mediante `src/lib/components/operations/ConfirmDialog.svelte` y los primitives de Phase 1, sin alterar el momento en que una mutación se refleja en pantalla.
4. Retirar de `src/routes/layout.css` colores hardcodeados, selectores obsoletos y duplicaciones únicamente después de comprobar que todas las rutas migraron; conservar tablas o regiones amplias dentro de scroll contenido en móvil.
5. Recorrer `/login` y las nueve rutas protegidas a `320px`, `768px`, `1024px` y `1280px`, validar teclado, foco, contraste y movimiento reducido, y finalizar con `bun run check` y `bun run build`.

## Acceptance criteria

- [ ] [Phase 1] `layout.css` define familias separadas para semántica financiera y estados del sistema, y ningún componente de alerta, toast, error de campo o acción destructiva consume `--color-income` ni `--color-expense`.
- [ ] [Phase 1] Canvas, superficies, texto, acento, ingreso, gasto y estados usan los valores del contrato grafito cálido; la paleta oliva y los azules heredados dejan de aparecer en `/login` y el shell.
- [ ] [Phase 1] `Surface.svelte` acepta los tonos tipados `neutral`, `income` y `expense`, y cada tono conserva contenido, semántica y atributos accesibles del elemento solicitado.
- [ ] [Phase 1] Los botones primarios son ámbar sólido, los secundarios usan borde fuerte y los ghost permanecen transparentes; todos comparten radio moderado, altura mínima de `44px` y estados hover, foco, pendiente y deshabilitado perceptibles.
- [ ] [Phase 1] Crear, guardar, editar, reintentar y acciones contextuales muestran texto e icono cuando corresponde; cualquier botón de solo icono tiene nombre accesible y objetivo mínimo de `44 × 44px`.
- [ ] [Phase 1] Eliminar, cancelar definitivamente y omitir usan verbo, icono, tratamiento neutral y confirmación explícita sin reutilizar el coral reservado para gastos.
- [ ] [Phase 1] `/login`, sidebar, navegación inferior y menú Más comparten fondo, superficies, bordes, tipografía, foco y acciones del sistema refinado sin modificar autenticación, destinos ni cierre de sesión.
- [ ] [Phase 1] La aplicación carga fuente, marca e iconos únicamente desde el repositorio y no realiza solicitudes a proveedores visuales externos.
- [ ] [Phase 1] `/login` y el shell no tienen solapamientos ni desplazamiento horizontal a `320px`, `768px`, `1024px` y `1280px`. (MANUAL)
- [ ] [Phase 2] En Inicio y Reportes, ingreso usa tratamiento verde, gasto usa tratamiento rojo o coral y neto permanece neutral; texto, título, signo o icono permiten reconocer cada métrica sin color.
- [ ] [Phase 2] “Subió” y “Bajó” se presentan de forma neutral y no cambian a verde o rojo por dirección; la familia financiera de la tarjeta depende exclusivamente de `income` o `expense`.
- [ ] [Phase 2] Cada tarjeta de `/movements` permite identificar ingreso o gasto por etiqueta, signo o icono e importe, y las categorías muestran su tipo con texto y tratamiento visual correspondiente.
- [ ] [Phase 2] Presupuestos y Suscripciones usan rojo o coral solo donde se representa gasto, mientras disponible, excedido, fallo, omisión, cancelación, éxito y reintento conservan señales textuales y tokens de estado independientes.
- [ ] [Phase 2] Los estados de carga, vacío, error total, error parcial y reintento no ocultan datos válidos ni cambian el comportamiento funcional existente.
- [ ] [Phase 3] Cuentas, transferencias y canales de pago usan superficies neutrales y no adquieren tratamiento de ingreso o gasto por saldo, dirección o vínculo.
- [ ] [Phase 3] `/accounts` consume los estilos refinados previstos para su página y deja de depender de reglas inactivas por la diferencia entre `.accounts-page` y `.accounts-management-page`.
- [ ] [Phase 3] Formularios, edición inline, diálogos y acciones de ciclo de vida comparten jerarquía visual y mantienen todas las restricciones, confirmaciones y mutaciones confirmadas vigentes.
- [ ] [Phase 3] `layout.css` no conserva la paleta azul heredada ni selectores visuales sin consumidores comprobados, y los valores repetidos de color, espacio, radio y elevación se resuelven mediante tokens.
- [ ] [Final] `/login` y las nueve rutas protegidas presentan una identidad oscura coherente y permiten distinguir en menos de una lectura cada ingreso, gasto, transferencia, estado y acción principal. (MANUAL)
- [ ] [Final] Texto normal alcanza contraste mínimo `4.5:1`; texto grande, bordes relevantes y foco alcanzan al menos `3:1`, incluidos los tratamientos suaves verdes y rojos. (MANUAL)
- [ ] [Final] Toda información comunicada con verde o rojo también dispone de texto, signo, icono, patrón o estructura equivalente, y los estados del sistema no dependen únicamente de color.
- [ ] [Final] Controles, enlaces de acción, navegación y diálogos son operables con teclado, tienen foco visible y objetivos táctiles mínimos de `44 × 44px`; `prefers-reduced-motion: reduce` elimina movimiento no esencial. (MANUAL)
- [ ] [Final] A `320px`, `768px`, `1024px` y `1280px` no existen solapamientos, contenido inaccesible ni desplazamiento horizontal de página; tablas extensas quedan contenidas en su propia región. (MANUAL)
- [ ] [Final] No cambian datos, saldos, cálculos, servicios, campos, validaciones, mutaciones, URLs, navegación, autenticación ni contratos de Supabase.
- [ ] [Final] La solución no añade dependencias, imágenes externas, fuentes, migraciones, SSR, rutas de servidor, tema claro ni preferencias persistentes.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisions

- Se conserva el tema oscuro y la identidad de CashPT porque el objetivo es mejorar legibilidad y coherencia, no reemplazar marca, fuente o arquitectura de navegación.
- Verde y rojo se reservan para semántica monetaria. Reutilizarlos también para éxito y error haría ambiguo si una tarjeta describe dinero o el estado de una operación.
- La paleta anterior se reemplaza por grafito cálido: carbón y marfil reducen el tinte verdoso del fondo, mientras ámbar, esmeralda y coral crean una jerarquía más limpia y legible.
- Las superficies financieras usarán acentos suaves en fondo o borde y no bloques saturados completos, para mantener lectura prolongada y contraste en el tema oscuro.
- Las entidades sin tipo financiero permanecerán neutrales. Inferir ingreso o gasto desde un saldo, una transferencia o un canal produciría una clasificación falsa.
- Se extiende `Surface.svelte` en lugar de crear otro componente genérico de tarjeta; las rutas ya disponen de estructura semántica y necesitan compartir tono, no un nuevo framework de composición.
- Los botones usan radio moderado y tres jerarquías estables: ámbar sólido para la acción principal, borde para la secundaria y ghost para la terciaria. Esto evita que todas las acciones compitan con el mismo peso.
- Los iconos acompañan al texto y no lo reemplazan salvo en controles universales y compactos. Las acciones destructivas permanecen neutrales y dependen de texto, icono y confirmación para no confundir peligro con gasto.
- Se reutilizan `AppIcon.svelte` y los SVG inline actuales. El rediseño no necesita imágenes ni paquetes externos para comunicar conceptos financieros conocidos.
- La migración avanza desde fundamentos hacia superficies financieras y luego operaciones neutrales para poder revisar la semántica visual antes de propagarla a toda la aplicación.

## Risks

- Los tonos suaves rojos y verdes pueden perder contraste sobre superficies oscuras. Se mitigará validando texto, bordes y foco por separado y conservando etiquetas e iconos redundantes.
- Separar colores financieros de éxito y error puede debilitar convenciones habituales. Se mitigará con iconos, títulos y mensajes explícitos, manteniendo consistencia en todas las rutas.
- Una acción destructiva neutral puede parecer menos importante que una acción roja convencional. Se mitigará con verbo explícito, icono, posición consistente y diálogo de confirmación antes de ejecutar el cambio.
- La limpieza de `layout.css` puede retirar reglas todavía consumidas por una ruta menos frecuente. Se mitigará migrando por fases y eliminando cada selector solo después del recorrido completo de sus consumidores.
- Aplicar tonos financieros a Presupuestos y Suscripciones puede hacer que estados como excedido o fallido parezcan otro gasto. Se mitigará limitando el rojo financiero al importe o bloque de salida y usando tokens de estado para el resultado operativo.
- Tarjetas con borde, icono, badge y metadatos pueden aumentar densidad en móvil. Se mitigará priorizando tipo e importe, permitiendo reflujo y verificando cada ruta desde `320px`.
