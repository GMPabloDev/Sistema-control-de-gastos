# SPEC 08 — Base visual y navegación responsive

> **Status:** Aprobado
> **Depends on:** SPEC 07
> **Supersedes:** SPEC 03 (cabecera protegida y navegación superior)
> **Date:** 2026-08-17
> **Objective:** Establecer una base visual oscura, accesible y mobile-first para CashPT mediante identidad propia, componentes reutilizables y navegación responsive, sin cambiar la autenticación ni los contratos financieros.

## Alcance

**Incluye:**

- Definir un sistema visual oscuro para CashPT con tokens semánticos de color, tipografía, espaciado, radios, elevación, foco y movimiento.
- Incluir localmente IBM Plex Sans en formato WOFF2 con su licencia, sin solicitudes externas.
- Sustituir el favicon de Svelte y crear una identidad propia de CashPT basada en un monograma contable.
- Crear únicamente los componentes reutilizables con uso real en el shell y `/login`: marca, iconos, botón, campo, superficie, alerta, estado de página y región de avisos.
- Sustituir la cabecera protegida por un sidebar desde `1024px`, con los seis destinos actuales, estado activo, email y cierre de sesión en una zona secundaria.
- Mostrar por debajo de `1024px` una barra inferior con Inicio, Movimientos, Transferencias, Reportes y Más.
- Implementar Más como una hoja inferior modal accesible con Categorías, Canales de pago, email y cierre de sesión.
- Renombrar únicamente la etiqueta de navegación de `/` de Cuentas a Inicio, sin cambiar la ruta ni su contenido funcional.
- Rediseñar `/login` con composición editorial en escritorio y una sola columna en móvil, conservando email, contraseña, redirección segura y sesión persistente.
- Añadir un control accesible para mostrar u ocultar la contraseña sin modificar su valor ni su comportamiento de autocompletado.
- Mostrar durante la restauración de sesión un estado mínimo de marca sin revelar contenido privado.
- Establecer avisos de éxito descartables que desaparezcan después de cinco segundos y errores persistentes junto a su contexto.
- Unificar idioma y formatos de interfaz en español de Perú, incluido `lang="es-PE"`.
- Cumplir la base aplicable de WCAG 2.2 AA: contraste, semántica, navegación por teclado, foco visible, lector de pantalla, objetivos táctiles, áreas seguras y reducción de movimiento.
- Mantener funcionales y visibles todas las páginas actuales dentro del nuevo shell mientras esperan su rediseño específico.

**Fuera de alcance:**

- Rediseñar el contenido de `/` y `/reports`; corresponderá a la siguiente spec de análisis financiero.
- Rediseñar formularios, listados, tarjetas y diálogos de `/movements`, `/transfers`, `/categories` y `/payment-channels`; corresponderá a la spec de flujos y catálogos.
- Cambiar URLs, modelos de datos, servicios, reglas financieras, Supabase, RLS o autenticación.
- Añadir registro, recuperación de contraseña, OAuth, MFA o nuevas opciones de sesión.
- Crear componentes sin uso inmediato, como badges, diálogos o encabezados de página.
- Añadir tema claro, selector de tema o preferencias visuales persistentes.
- Incorporar gráficos, filtros, búsquedas, paginación, presupuestos o nuevas métricas.
- Añadir dependencias, recursos remotos, SSR, rutas de servidor o una PWA.

## Contratos y datos

Esta spec no introduce datos de dominio, persistencia nueva ni migraciones. Reutiliza el estado de autenticación de SPEC 01 y las rutas implementadas hasta SPEC 07.

### Recursos visuales

- `static/fonts/ibm-plex-sans/IBMPlexSans-Variable.woff2` contendrá IBM Plex Sans variable, con pesos utilizados entre `400` y `700`.
- `static/fonts/ibm-plex-sans/OFL.txt` conservará la licencia de la fuente.
- `src/lib/assets/favicon.svg` reemplazará el recurso de Svelte por el monograma contable de CashPT y será reutilizable por la marca visible.
- No habrá solicitudes a Google Fonts, CDN ni servicios de iconos.

### Tokens globales

`src/routes/layout.css` definirá, como mínimo, estos contratos:

```css
:root {
	--color-canvas: #0b0d0b;
	--color-surface: #121511;
	--color-surface-raised: #191d18;
	--color-border: #343a31;
	--color-text: #f2efe7;
	--color-text-muted: #aaa99f;
	--color-accent: #e3b65d;
	--color-accent-strong: #f0ca78;
	--color-income: #91b99a;
	--color-expense: #df8c7d;
	--color-focus: #f5d58d;

	--space-1: 0.25rem;
	--space-2: 0.5rem;
	--space-3: 0.75rem;
	--space-4: 1rem;
	--space-6: 1.5rem;
	--space-8: 2rem;
	--space-12: 3rem;

	--radius-sm: 0.5rem;
	--radius-md: 0.75rem;
	--radius-lg: 1rem;

	--sidebar-width: 17rem;
	--bottom-nav-height: 4.5rem;
	--touch-target-min: 2.75rem;
}
```

- IBM Plex Sans será la familia principal y los importes utilizarán números tabulares.
- El cambio entre barra inferior y sidebar ocurrirá en `64rem` (`1024px` con el tamaño raíz habitual).
- El contenido móvil reservará `--bottom-nav-height` más `env(safe-area-inset-bottom)`.
- Ingreso, gasto y estado activo nunca se comunicarán únicamente mediante color.
- Las transiciones durarán entre `120ms` y `180ms`; `prefers-reduced-motion: reduce` las eliminará.
- `es-PE` será el locale contractual. Esta spec lo aplicará al documento, shell y login; las specs 09 y 10 migrarán las copias y formatos internos de sus vistas.

### Navegación

`src/lib/components/shell/navigation.ts` expondrá una única lista compartida por sidebar, barra inferior y Más:

```ts
type NavigationItem = {
	href:
		| '/'
		| '/movements'
		| '/transfers'
		| '/reports'
		| '/categories'
		| '/payment-channels';
	label:
		| 'Inicio'
		| 'Movimientos'
		| 'Transferencias'
		| 'Reportes'
		| 'Categorías'
		| 'Canales de pago';
	icon: 'home' | 'movement' | 'transfer' | 'report' | 'category' | 'payment-channel';
	mobilePlacement: 'bar' | 'more';
};
```

- `Inicio`, `Movimientos`, `Transferencias` y `Reportes` usarán `mobilePlacement: 'bar'`.
- `Categorías` y `Canales de pago` usarán `mobilePlacement: 'more'`.
- Más será un control del shell, no una ruta nueva.
- En escritorio se mostrarán los seis destinos, agrupando análisis y gestión sin cambiar sus URLs.

### Componentes

Se crearán estos componentes con props tipadas y snippets de Svelte 5:

- `src/lib/components/ui/AppBrand.svelte`
- `src/lib/components/ui/AppIcon.svelte`
- `src/lib/components/ui/Button.svelte`
- `src/lib/components/ui/TextField.svelte`
- `src/lib/components/ui/Surface.svelte`
- `src/lib/components/ui/Alert.svelte`
- `src/lib/components/ui/PageState.svelte`
- `src/lib/components/ui/ToastRegion.svelte`
- `src/lib/components/ui/toast.svelte.ts`
- `src/lib/components/ui/index.ts`
- `src/lib/components/shell/AppNavigation.svelte`

Los contratos relevantes serán:

```ts
type ToastMessage = {
	id: string;
	message: string;
	kind: 'success';
	timeoutMs: 5000;
};

type ButtonVariant = 'primary' | 'secondary' | 'ghost';

type PageStateKind = 'session' | 'loading';
```

- Los avisos existirán sólo en memoria, no sobrevivirán a una recarga y podrán cerrarse sin mover el foco.
- `TextField` admitirá etiqueta, descripción, error enlazado, `aria-invalid`, autocompletado y una acción final para mostrar u ocultar la contraseña.
- `AppNavigation` será responsable del sidebar, la barra inferior, la hoja Más, el estado activo y la devolución correcta del foco al cerrar el modal.
- El estado de apertura de Más y la visibilidad de la contraseña serán estados locales no persistidos.

### Archivos existentes afectados

- `src/app.html`
- `src/routes/+layout.svelte`
- `src/routes/layout.css`
- `src/routes/login/+page.svelte`
- `src/routes/(protected)/+layout.svelte`
- `src/lib/assets/favicon.svg`

Los servicios de autenticación, las páginas funcionales y los módulos de cuentas, movimientos, transferencias, categorías, canales y reportes no cambiarán en esta spec.

## Plan de implementación

### Fase 1 — Identidad y fundamentos visuales

1. Añadir IBM Plex Sans variable y su licencia bajo `static/fonts/ibm-plex-sans/`, sustituir `src/lib/assets/favicon.svg` por el monograma aprobado y actualizar `src/app.html` a `lang="es-PE"`.
2. Incorporar en `src/routes/layout.css` las declaraciones `@font-face`, los tokens confirmados y las reglas base de tipografía, foco, objetivos táctiles, áreas seguras y movimiento reducido, conservando temporalmente los estilos funcionales de las vistas existentes.
3. Crear `AppIcon.svelte`, `AppBrand.svelte` y `Surface.svelte` con contratos tipados, SVG accesible y variantes suficientes para login y navegación.
4. Crear `Button.svelte` con variantes `primary`, `secondary` y `ghost`, estados deshabilitado/cargando y foco visible sin depender del color.
5. Crear `TextField.svelte` con etiqueta, ayuda, error enlazado, `aria-invalid`, autocompletado y acción final accesible.
6. Crear `Alert.svelte` y `PageState.svelte` para errores contextuales y restauración de sesión sin mostrar contenido privado.
7. Crear `toast.svelte.ts` y `ToastRegion.svelte`, montar una única región global y garantizar avisos de éxito descartables con expiración de cinco segundos.
8. Exportar únicamente estos primitives desde `src/lib/components/ui/index.ts` y ejecutar `bun run check` antes de continuar.

### Fase 2 — Experiencia de acceso

1. Migrar `src/routes/login/+page.svelte` a `AppBrand`, `Surface`, `TextField`, `Button`, `Alert` y `PageState` sin modificar el flujo de Supabase, la prevención de envíos duplicados ni la redirección segura.
2. Añadir el control mostrar/ocultar contraseña conservando el valor, `autocomplete="current-password"` y un nombre accesible que refleje su estado.
3. Implementar la composición editorial de dos áreas en escritorio y una sola columna en móvil, con textos en español de Perú y sin añadir registro ni recuperación.
4. Verificar que la inicialización no muestra transitoriamente el formulario, que los errores permanecen junto al formulario y que un reintento no requiere recargar.
5. Ejecutar `bun run check` y `bun run build` con la ruta de acceso funcional antes de modificar el shell protegido.

### Fase 3 — Shell y navegación responsive

1. Crear `src/lib/components/shell/navigation.ts` con los seis destinos, etiquetas, iconos y ubicación móvil definidos en el contrato.
2. Crear la estructura base de `AppNavigation.svelte` y migrar el escritorio a un sidebar de `17rem` desde `64rem`, mostrando marca, seis destinos, estado activo, email y cierre de sesión.
3. Implementar por debajo de `64rem` la barra inferior con Inicio, Movimientos, Transferencias, Reportes y Más, reservando la altura y el área segura en el contenido.
4. Implementar Más como hoja inferior con `dialog`, Categorías, Canales de pago, email y cierre de sesión, incluyendo trampa de foco nativa, cierre con `Escape`, cierre explícito y devolución del foco al activador.
5. Integrar `AppNavigation`, `PageState`, `Alert` y `ToastRegion` en `src/routes/(protected)/+layout.svelte`, conservando la redirección protegida y el cierre local de sesión de SPEC 01.
6. Ajustar el shell para que el contenido de todas las rutas actuales siga visible, desplazable y operable sin modificar el markup interno de sus páginas.
7. Retirar únicamente los selectores obsoletos de la antigua cabecera y navegación después de confirmar que ya no tienen consumidores.
8. Ejecutar `bun run check` y `bun run build`, y revisar el shell y `/login` a `320px`, `768px` y `1280px` antes de pasar a los criterios de aceptación.

## Criterios de aceptación

- [ ] [Fase 1] IBM Plex Sans se carga desde `static/fonts/ibm-plex-sans/` sin solicitudes de fuentes, iconos o estilos a dominios externos.
- [ ] [Fase 1] El repositorio incluye la licencia de IBM Plex Sans y el favicon muestra el monograma contable de CashPT en lugar del logo de Svelte.
- [ ] [Fase 1] `src/app.html` declara `lang="es-PE"` y el shell, login y mensajes de sesión usan español de Perú.
- [ ] [Fase 1] Los colores, espacios, radios, tamaños táctiles y breakpoints definidos se consumen mediante tokens de `src/routes/layout.css`, sin volver a declarar valores equivalentes en los componentes nuevos.
- [ ] [Fase 1] Texto normal alcanza contraste mínimo `4.5:1`; texto grande, límites de controles y foco alcanzan al menos `3:1` respecto de su fondo. (MANUAL)
- [ ] [Fase 1] Los componentes exportados coinciden con el catálogo aprobado y no se crean badges, diálogos genéricos ni encabezados de página sin uso en esta spec.
- [ ] [Fase 1] Un aviso de éxito se anuncia mediante `role="status"`, no recibe foco automáticamente, puede cerrarse y desaparece a los cinco segundos.
- [ ] [Fase 1] Con `prefers-reduced-motion: reduce`, las transiciones no generan movimiento perceptible ni son necesarias para entender un cambio de estado.
- [ ] [Fase 2] `/login` presenta composición editorial a `1280px` y una sola columna sin desplazamiento horizontal a `320px` y `768px`.
- [ ] [Fase 2] El formulario conserva exclusivamente email y contraseña, sin registro, recuperación, OAuth, MFA ni control redundante para recordar la sesión.
- [ ] [Fase 2] Mostrar u ocultar la contraseña no cambia su valor, conserva `autocomplete="current-password"` y anuncia correctamente la acción disponible.
- [ ] [Fase 2] Durante la restauración de sesión se muestran la marca y “Verificando sesión” sin renderizar el formulario ni contenido privado.
- [ ] [Fase 2] Credenciales inválidas muestran un error genérico enlazado al formulario, permiten reintentar y no revelan si el email existe.
- [ ] [Fase 2] Un acceso válido conserva el destino interno seguro y un usuario ya autenticado que visita `/login` continúa siendo redirigido.
- [ ] [Fase 3] A partir de `1024px` se muestra un sidebar de escritorio y no se muestra la barra inferior.
- [ ] [Fase 3] Por debajo de `1024px` se muestra la barra inferior y no se muestra el sidebar.
- [ ] [Fase 3] El sidebar contiene Inicio, Movimientos, Transferencias, Reportes, Categorías y Canales de pago; el email y Cerrar sesión aparecen en una zona secundaria.
- [ ] [Fase 3] La barra inferior contiene Inicio, Movimientos, Transferencias, Reportes y Más; Categorías, Canales de pago, email y Cerrar sesión aparecen dentro de Más.
- [ ] [Fase 3] Cada destino conserva su URL actual y la ruta activa se identifica mediante texto, tratamiento visual y `aria-current="page"`.
- [ ] [Fase 3] La hoja Más se abre y cierra con teclado y controles táctiles, se cierra con `Escape`, mantiene el foco dentro mientras está abierta y lo devuelve al botón Más al cerrar.
- [ ] [Fase 3] El contenido móvil no queda oculto por la barra inferior y respeta `env(safe-area-inset-bottom)`.
- [ ] [Fase 3] Cerrar sesión conserva el cierre local de Supabase, bloquea envíos duplicados, muestra el estado pendiente y termina en `/login`.
- [ ] [Final] Existe un mecanismo de salto al contenido principal o equivalente que evita recorrer toda la navegación en cada cambio de página.
- [ ] [Final] Shell, login, navegación, formulario, hoja Más y avisos son operables sólo con teclado, mantienen orden de foco lógico y presentan foco visible.
- [ ] [Final] Todos los controles interactivos nuevos tienen un objetivo mínimo de `44 × 44px` y nombre accesible.
- [ ] [Final] A `320px`, `768px` y `1280px` no hay desplazamiento horizontal, solapamientos, contenido inaccesible ni pérdida de acciones. (MANUAL)
- [ ] [Final] Las siete rutas existentes siguen cargando y permiten sus operaciones actuales dentro del nuevo shell, sin cambios en datos, saldos, reglas financieras o autenticación. (MANUAL)
- [ ] [Final] La solución no añade dependencias, recursos remotos, persistencia visual, tema claro, SSR, rutas de servidor ni cambios de Supabase.
- [ ] [Final] `bun run check` y `bun run build` finalizan correctamente.

## Decisiones

- **Sí:** dividir el rediseño de UI/UX en tres specs coordinadas. Esta spec establece la base; las siguientes cubrirán análisis financiero y flujos operativos.
- **No:** rediseñar toda la aplicación en una sola spec. Mezclar shell, reportes y cuatro flujos CRUD produciría fases demasiado grandes y difíciles de verificar.
- **Sí:** permitir cambios en navegación, composición e interacción sin modificar datos, rutas ni reglas de negocio.
- **Sí:** usar un lenguaje visual de estudio financiero oscuro con fondos tinta, acento ámbar y colores salvia/coral para semántica financiera.
- **No:** añadir tema claro o selector de tema. Duplicaría diseño y pruebas antes de validar la nueva base oscura.
- **Sí:** diseñar mobile-first y cambiar a sidebar desde `1024px`.
- **No:** conservar las seis pestañas superiores. Se congestionan en anchos intermedios y no ofrecen una solución móvil clara.
- **Sí:** mostrar cinco destinos en la barra inferior y trasladar Categorías, Canales de pago y sesión a Más.
- **No:** crear una ruta para Más. Es una acción del shell y no representa contenido navegable independiente.
- **Sí:** implementar Más como hoja inferior modal mediante `dialog`, con gestión accesible de foco.
- **Sí:** etiquetar `/` como Inicio. La ruta ya combina cuentas y resumen financiero y debe poder evolucionar como dashboard.
- **No:** cambiar la URL `/` o separar todavía cuentas y resumen. Esa decisión excede una base visual.
- **Sí:** conservar CashPT y refinar su identidad mediante un monograma contable.
- **No:** usar un icono genérico de billetera o banco. No diferencia el producto ni representa por sí solo entradas, salidas y balance.
- **Sí:** incluir IBM Plex Sans localmente con su licencia. Aporta legibilidad técnica sin depender de red.
- **No:** usar Google Fonts, CDN, paquetes de iconos o una biblioteca de componentes. Introducirían recursos externos o dependencias innecesarias.
- **Sí:** crear primitives Svelte 5 propias sólo cuando esta spec las consume o monta.
- **No:** anticipar badge, diálogo genérico o encabezado de página. Las specs 09 y 10 los definirán cuando existan casos reales.
- **Sí:** usar avisos temporales para éxitos y errores persistentes junto a su contexto.
- **No:** incorporar deshacer. Requiere reglas específicas por mutación y pertenece a la spec de flujos operativos.
- **Sí:** mantener los avisos de éxito durante cinco segundos, permitir cerrarlos y evitar que roben foco.
- **Sí:** mantener `/login` limitado a email y contraseña y añadir únicamente la mejora de mostrar u ocultar la contraseña.
- **No:** añadir registro, recuperación, OAuth o MFA. Son cambios funcionales de autenticación, no UI/UX.
- **Sí:** usar español de Perú como contrato de idioma y formato.
- **Sí:** aplicar `es-PE` al documento, shell y login ahora, y migrar el contenido interno de las vistas en sus specs correspondientes.
- **Sí:** exigir una base verificable de WCAG 2.2 AA, incluidos contraste, foco, teclado, lector de pantalla, objetivos táctiles y movimiento reducido.
- **Sí, reversión de SPEC 03:** sustituir la cabecera protegida y navegación superior por sidebar y barra inferior responsive. Las decisiones financieras y de movimientos de SPEC 03 permanecen vigentes.

## Riesgos

| Riesgo | Mitigación |
| --- | --- |
| La nueva base visual convivirá temporalmente con vistas que aún usan selectores heredados. | Mantener los estilos funcionales actuales, limitar los nuevos componentes al shell y login, y retirar sólo selectores sin consumidores comprobados. |
| Cambiar reglas globales puede degradar formularios, tarjetas o tablas existentes. | Basar la nueva apariencia en tokens, evitar selectores globales invasivos y recorrer las siete rutas en la matriz manual antes de cerrar la spec. |
| La barra inferior puede ocultar acciones o contenido en móviles con área segura. | Reservar su altura más `env(safe-area-inset-bottom)` y comprobar inicio y final de cada ruta a `320px`. |
| El cambio exacto en `1024px` puede mostrar ambas navegaciones o ninguna. | Usar media queries mutuamente excluyentes y verificar `1023px` y `1024px`, además de la matriz general. |
| La hoja Más puede perder el foco o dejar el fondo operable. | Usar `dialog`, restaurar el foco al activador y probar apertura, recorrido, `Escape` y cierre explícito sólo con teclado. |
| La fuente local puede retrasar el primer render o aumentar el bundle estático. | Incluir un único WOFF2 variable, declarar `font-display: swap` y conservar un stack de sistema compatible. |
| Los avisos con temporizador pueden desaparecer antes de que algunos usuarios los revisen visualmente. | Limitar su contenido a confirmaciones no esenciales, anunciarlas con `role="status"` y permitir cerrarlas sin impedir que el resultado permanezca reflejado en la vista. |
| Una declaración genérica de WCAG 2.2 AA puede ocultar fallos concretos. | Verificar ratios de contraste, foco, semántica, teclado, lector de pantalla, objetivos táctiles y movimiento reducido mediante criterios separados. |
| Un sistema propio de iconos y navegación concentra responsabilidad de accesibilidad en el proyecto. | Mantener un catálogo pequeño, ocultar SVG decorativos, acompañar cada icono con texto y no usar iconos como único nombre accesible. |

## Qué **no** incluye esta spec

- Rediseño detallado del dashboard, cuentas o reportes.
- Rediseño de formularios, historiales, tarjetas, catálogos o diálogos de operaciones.
- Nuevas métricas, gráficos, filtros, búsquedas, presupuestos o comparativas.
- Cambios de rutas, modelos de datos, Supabase, RLS o reglas financieras.
- Registro, recuperación de contraseña, OAuth, MFA o nuevas políticas de sesión.
- Tema claro, selector de tema o preferencias visuales persistentes.
- Dependencias de UI, iconos o gráficos y recursos cargados desde terceros.
- SSR, rutas de servidor, PWA o cambios de arquitectura.
- Componentes anticipados que no use el shell o `/login`.

El dashboard y los reportes se definirán en SPEC 09. Los flujos operativos y catálogos se definirán en SPEC 10.
