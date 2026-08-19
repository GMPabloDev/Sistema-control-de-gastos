# SPEC 09 — Dashboard, tendencias y reportes visuales

> **Status:** Implementado
> **Depends on:** SPEC 08
> **Date:** 2026-08-18
> **Objective:** Convertir `/` y `/reports` en un dashboard y reporte visual por moneda con comparativas automáticas, rankings por categoría y tendencias mensuales, separando la gestión existente de cuentas en `/accounts` sin rediseñar sus operaciones.

## Alcance

**Incluye:**

- Convertir `/` en un dashboard financiero sin mezclarlo con la gestión operativa de cuentas.
- Mover a la ruta protegida `/accounts` la creación, edición, archivado, eliminación y listado de cuentas sin rediseñar sus formularios, tarjetas, diálogos ni operaciones.
- Mostrar en `/` un acceso visible a `/accounts` con la etiqueta “Gestionar cuentas”.
- Mostrar en `/` el resumen del mes actual por moneda con ingresos, gastos y resultado neto.
- Mostrar en `/` comparativas de esos tres totales frente al período anterior equivalente, con diferencia exacta, porcentaje a un decimal y fechas de ambos períodos.
- Mostrar en `/` rankings del top 5 de ingresos y gastos por categoría para la moneda seleccionada.
- Mostrar en `/` la tendencia mensual del año actual para la moneda seleccionada.
- Rediseñar `/reports` como reporte visual por período, conservando mes actual, mes anterior, año actual y rango personalizado inclusivo.
- Añadir comparativas automáticas de ingresos, gastos y resultado neto al reporte seleccionado.
- Presentar PEN y USD mediante un selector de moneda local a cada vista, uniendo monedas con actividad en cualquiera de los dos períodos y usando cero cuando corresponda.
- Representar categorías mediante barras proporcionales al total y la evolución mediante líneas SVG para ingresos, gastos y neto.
- Mantener una tabla accesible de datos mensuales bajo un control “Ver datos”.
- Mostrar estados independientes de carga, error, vacío y reintento para datos actuales, comparativas y tendencias.
- Reutilizar exclusivamente los datos financieros de SPEC 07 y calcular comparativas con importes decimales exactos, sin punto flotante.
- Crear componentes de reportes reutilizables y lógica separada para períodos, comparativas, porcentajes y presentación.
- Mantener tema oscuro, `es-PE`, separación de monedas, exclusión de transferencias, accesibilidad WCAG 2.2 AA y ausencia de dependencias de gráficos.

**Fuera de alcance (para futuras specs):**

- Cambiar tablas, migraciones, RLS, funciones RPC o reglas financieras existentes.
- Añadir presupuestos, proyecciones, metas, alertas financieras o recomendaciones.
- Comparar categorías individualmente o mostrar líneas comparativas del período anterior.
- Exportar a CSV/PDF, imprimir, compartir o programar reportes.
- Persistir filtros o moneda seleccionada en URL, `localStorage` o Supabase.
- Rediseñar formularios, listados, tarjetas, diálogos o mensajes operativos de cuentas.
- Rediseñar movimientos, transferencias, categorías o canales de pago.
- Añadir conversión de moneda, tipos de cambio o totales consolidados.
- Contabilizar transferencias como ingresos o gastos.
- Añadir una librería externa de gráficos, SSR, rutas de servidor o recursos remotos.

## Modelo de datos

Esta spec no introduce tablas, migraciones, persistencia ni cambios en la RPC de SPEC 07. Reutiliza `FinancialReport`, `FinancialSummary`, `CategoryBreakdown` y `MonthlyTrendPoint`, y añade modelos efímeros para comparar y presentar esos datos.

### Importes y períodos

```ts
type DecimalAmount = string; // Siempre dos decimales, sin punto flotante.

type ComparisonPeriods = {
	current: ReportPeriod;
	previous: ReportPeriod;
};
```

`previous` tendrá la misma cantidad de días inclusivos que `current` y terminará el día anterior. Por ejemplo, `2026-08-01` a `2026-08-18` se comparará con `2026-07-14` a `2026-07-31`.

### Comparativa de métricas

```ts
type ComparisonDirection = 'up' | 'down' | 'same' | 'unavailable';

type MetricComparison = {
	current: DecimalAmount;
	previous: DecimalAmount;
	difference: DecimalAmount;
	percentage: string | null; // Porcentaje con un decimal; null si la base es cero.
	direction: ComparisonDirection;
};

type CurrencyComparison = {
	currency: Currency;
	metrics: Record<ReportMetric, MetricComparison>;
};

type FinancialReportComparison = {
	periods: ComparisonPeriods;
	currencies: CurrencyComparison[];
};
```

`currencies` será la unión de las monedas con actividad en el período actual o en el período de referencia. Las cantidades ausentes se representarán como `0.00`.

Las diferencias monetarias y porcentajes se calcularán mediante aritmética exacta con enteros decimales. El modelo no guardará resultados en Supabase ni en el navegador.

### Modelo visual de categorías

```ts
type CategoryBarItem = {
	categoryId: number;
	categoryName: string;
	metric: CategoryReportMetric;
	amount: DecimalAmount;
	share: string; // Porcentaje con un decimal.
	rank: number;
};
```

`CategoryBarItem` admitirá todas las categorías del período. `/reports` mostrará el desglose completo y `/` aplicará un límite de cinco elementos por tipo (`income` y `expense`) para la moneda seleccionada. `share` representará la participación respecto del total del mismo tipo y moneda.

### Modelo visual de tendencia

```ts
type TrendChartModel = {
	currency: Currency;
	points: MonthlyTrendPoint[];
	series: {
		metric: ReportMetric;
		label: string;
	}[];
};
```

El gráfico siempre tendrá las series `income`, `expense` y `net`. La tabla accesible reutilizará `points` y no tendrá un contrato de datos separado.

### Estado efímero de interfaz

```ts
type ReportViewState = {
	selectedCurrency: Currency | null;
	showTrendData: boolean;
};
```

`selectedCurrency` y `showTrendData` vivirán únicamente durante la vista actual y se reiniciarán al recargar o abandonar la página.

## Plan de implementación

1. Extender `src/lib/reports/report-period.ts` con el cálculo determinista del período anterior equivalente, respetando fechas locales e inclusividad, y crear pruebas focalizadas en `src/lib/reports/report-period.test.ts`.
2. Añadir a `src/lib/reports/types.ts` los contratos de comparativa y modelos visuales, y crear `src/lib/reports/report-comparison.ts` con aritmética exacta mediante enteros decimales, diferencias, porcentajes a un decimal, dirección neutral y unión de monedas.
3. Crear `src/lib/reports/report-comparison.test.ts` para cubrir importes positivos y negativos, base cero, diferencias cero, redondeo, monedas presentes en un solo período y resultado neto negativo.
4. Ampliar `src/lib/reports/report-service.ts` con cargas coordinadas para período actual, período de referencia y tendencia anual, preservando resultados parciales y errores independientes sin duplicar la validación de sesión ni del rango.
5. Crear los componentes compartidos bajo `src/lib/components/reports/`:
   - `CurrencySelector.svelte` para PEN/USD.
   - `MetricComparisonCard.svelte` para ingresos, gastos y resultado neto.
   - `CategoryBarList.svelte` para rankings y porcentajes.
   - `TrendChart.svelte` para las tres líneas SVG.
   - `TrendDataTable.svelte` para “Ver datos” y valores exactos accesibles.
6. Integrar los componentes compartidos en `src/routes/(protected)/reports/+page.svelte`, conservando los cuatro filtros existentes, mostrando las fechas del período de referencia, selector efímero de moneda, comparativas sólo de totales, barras por categoría, tendencia mensual y estados independientes.
7. Integrar el dashboard en `src/routes/(protected)/+page.svelte`, dejando `/` dedicado al análisis y añadiendo un acceso visible a `/accounts` sin modificar los contratos de cuentas.
8. Crear `src/routes/(protected)/accounts/+page.svelte` moviendo el flujo existente de cuentas desde `/` sin rediseñar formularios, tarjetas, diálogos, servicios ni operaciones.
9. Ajustar `src/routes/layout.css` para la nueva jerarquía visual, barras, SVG, selector, comparativas, tabla desplegable y estados responsive, usando los tokens de SPEC 08 y verificando `320px`, `768px`, `1024px` y `1280px`.
10. Migrar a español de Perú el contenido financiero nuevo y de `/reports`, mantener intactos los textos operativos de cuentas y conservar títulos, navegación, foco visible, semántica y reducción de movimiento.
11. Integrar los estados de moneda sin actividad, períodos vacíos, errores parciales y reintentos independientes, eliminando únicamente el markup y CSS de reportes que haya quedado reemplazado y conservando funcional la sección de cuentas en `/accounts`.

Cada paso debe dejar la aplicación compilable y verificable con `bun test`, `bun run check` o `bun run build` según corresponda; no se añadirá una librería externa de gráficos.

## Criterios de aceptación

- [ ] `getPreviousEquivalentPeriod` produce un rango inclusivo con igual número de días que termina el día anterior; del `2026-08-01` al `2026-08-18` genera como referencia del `2026-07-14` al `2026-07-31`.
- [ ] Las diferencias monetarias se calculan con enteros decimales exactos y se conservan como strings de dos decimales, sin usar punto flotante para sumar o restar dinero.
- [ ] Los porcentajes se muestran con un decimal y usan el valor absoluto del período anterior como base.
- [ ] Si el valor anterior es cero, la diferencia monetaria sigue visible y el porcentaje se sustituye por “Sin referencia”.
- [ ] Una variación indica mediante texto e iconografía si subió, bajó o no cambió, sin calificar el resultado como bueno o malo ni depender únicamente del color.
- [ ] PEN o USD aparecen si tienen actividad en cualquiera de los dos períodos; una cantidad ausente se trata como `0.00`.
- [ ] Las pruebas de períodos, decimales, redondeo, base cero, valores negativos y unión de monedas finalizan correctamente con `bun test`.
- [ ] `/reports` carga inicialmente el mes actual y conserva los presets mes actual, mes anterior, año actual y rango personalizado inclusivo.
- [ ] Cambiar el preset o aplicar fechas válidas carga el período solicitado y su referencia automática sin mostrar un segundo selector comparativo.
- [ ] La vista muestra las fechas exactas del período consultado y del período anterior equivalente.
- [ ] El selector de moneda controla métricas, categorías, tendencia y tabla; elige PEN por defecto cuando está disponible y, en caso contrario, la primera moneda con datos.
- [ ] La moneda seleccionada y la apertura de “Ver datos” son estados locales que se reinician al recargar o abandonar la vista.
- [ ] Cada moneda muestra ingresos, gastos y resultado neto actuales, valor anterior, diferencia monetaria y porcentaje o “Sin referencia”.
- [ ] `/reports` muestra todas las categorías del período separadas entre ingresos y gastos, ordenadas por importe y acompañadas por una barra y participación porcentual sobre el total correspondiente.
- [ ] La evolución mensual presenta siempre las series ingreso, gasto y neto, mantiene orden cronológico e incluye meses sin actividad con valor cero.
- [ ] “Ver datos” expone una tabla con mes e importes exactos de las tres series y puede abrirse y cerrarse con teclado.
- [ ] Si el período actual no tiene actividad pero la referencia sí, el reporte muestra valores actuales en cero y sus variaciones; si ambos están vacíos, muestra un estado vacío.
- [ ] Durante una nueva carga no se presentan datos del período anterior como si pertenecieran al nuevo filtro.
- [ ] Si falla la referencia pero el período actual carga, los datos actuales permanecen visibles, la comparación indica que no está disponible y puede reintentarse sin recargar todo el reporte.
- [ ] `/` presenta únicamente el dashboard financiero y no contiene formularios, listados ni diálogos de cuentas.
- [ ] `/accounts` contiene la gestión de cuentas protegida y conserva sus operaciones existentes.
- [ ] El dashboard muestra por moneda ingresos, gastos y resultado neto del mes actual y los compara con el período anterior equivalente.
- [ ] El dashboard muestra para la moneda seleccionada las cinco principales categorías de ingresos y las cinco de gastos del mes actual, con importe y participación sobre su total.
- [ ] El dashboard muestra desde enero hasta el mes actual la tendencia mensual de ingreso, gasto y neto para la moneda seleccionada.
- [ ] Un fallo de la referencia o de la tendencia anual no oculta el resumen mensual ni los rankings disponibles, y cada módulo fallido ofrece reintento independiente.
- [ ] Crear, editar, archivar, reactivar y eliminar cuentas conserva el comportamiento implementado antes de SPEC 09.
- [ ] Los formularios, tarjetas, diálogos, servicios y mensajes operativos de cuentas no se rediseñan ni se migran de idioma en esta spec.
- [ ] El dashboard ofrece accesos visibles a `/reports` y `/accounts`.
- [ ] Barras y líneas tienen etiquetas, valores y leyendas textuales; el SVG no es la única fuente para interpretar los datos.
- [ ] Ingreso, gasto, neto, dirección comparativa y moneda no se distinguen únicamente mediante color.
- [ ] Selector de moneda, filtros, “Ver datos” y reintentos son operables con teclado, tienen nombre accesible, foco visible y objetivos táctiles mínimos de `44 × 44px`.
- [ ] Con `prefers-reduced-motion: reduce`, los gráficos y cambios de estado no dependen de animaciones.
- [ ] A `320px`, `768px`, `1024px` y `1280px` no hay solapamientos ni desplazamiento horizontal de la página; cualquier tabla extensa queda contenida dentro de su región.
- [ ] El contenido financiero nuevo y `/reports` usan formatos y textos de español de Perú.
- [ ] La solución no añade migraciones, RPC, persistencia de filtros, conversión de moneda, transferencias en métricas, SSR, rutas de servidor, recursos remotos ni librerías de gráficos.
- [ ] `bun test`, `bun run check` y `bun run build` finalizan correctamente.

## Decisiones

- **Sí:** reutilizar `get_financial_report` de SPEC 07 para el período actual, la referencia y la tendencia anual. Los datos necesarios ya existen y no justifican otra RPC o migración.
- **No:** añadir métricas, tablas o agregaciones persistidas en Supabase. Esta spec transforma y compara contratos existentes.
- **Sí:** comparar automáticamente con un rango de igual duración situado inmediatamente antes del período consultado.
- **No:** añadir un segundo selector de fechas comparativas. Aumentaría controles y permitiría comparaciones difíciles de interpretar.
- **Sí:** limitar la comparación a ingresos, gastos y resultado neto.
- **No:** comparar categorías o superponer la serie temporal anterior. Añadiría densidad visual y contratos que no son necesarios para esta iteración.
- **Sí:** calcular diferencias mediante enteros decimales exactos y mantener los importes como strings de dos decimales.
- **No:** usar `number` para aritmética monetaria. Introduciría errores de punto flotante y rompería el contrato de SPEC 07.
- **Sí:** mostrar porcentajes con un decimal, dividir el cambio del neto entre el valor absoluto anterior y usar “Sin referencia” cuando la base sea cero.
- **Sí:** describir las variaciones de forma neutral como subida, bajada o ausencia de cambio.
- **No:** decidir visualmente que una subida es buena o mala. El producto no conoce objetivos ni contexto suficiente para emitir ese juicio.
- **Sí:** unir las monedas presentes en cualquiera de los dos períodos y completar con `0.00` la moneda ausente.
- **No:** consolidar PEN y USD ni convertir importes. No existe una moneda base ni contrato de tipo de cambio.
- **Sí:** usar un selector de moneda compartido por cada bloque de análisis, con PEN como primera opción cuando tenga datos.
- **No:** apilar todos los gráficos por moneda. Duplicaría la longitud de Inicio y Reportes.
- **No:** persistir la moneda o los filtros. Son estados efímeros y cada entrada comienza desde el mes actual.
- **Sí:** dedicar `/` al dashboard y mover toda la gestión existente a `/accounts` para separar análisis y operaciones.
- **No:** añadir una entrada nueva a la navegación global. El acceso a `/accounts` será un botón visible dentro del dashboard.
- **No:** rediseñar las operaciones de cuentas. El movimiento de pantalla conserva sus formularios, tarjetas, diálogos, servicios y reglas.
- **Sí:** mostrar en Inicio el top 5 de ingresos y gastos del mes y la tendencia del año actual.
- **Sí:** mostrar en Reportes todas las categorías del período seleccionado.
- **Sí:** representar categorías con barras proporcionales a su total y tendencias con SVG propio más una tabla desplegable accesible.
- **No:** usar donas. Comparan peor categorías de tamaños próximos y dependen más del color.
- **No:** instalar una librería de gráficos. Dos visualizaciones acotadas no compensan el peso, la API externa ni el trabajo adicional de accesibilidad.
- **Sí:** mantener siempre visibles ingreso, gasto y neto en el gráfico, diferenciados por texto, color y trazo.
- **Sí:** conservar datos válidos cuando falle una carga secundaria y ofrecer reintentos independientes.
- **No:** fallar todo el dashboard o reporte por no disponer de la referencia o de la tendencia anual.
- **Sí:** crear componentes compartidos en `src/lib/components/reports/` y aislar la aritmética en `src/lib/reports/report-comparison.ts`.
- **Sí:** añadir pruebas focalizadas con el runner integrado de Bun, sin incorporar una dependencia de testing.
- **Sí:** aplicar `es-PE` al contenido financiero nuevo y a `/reports`.
- **No:** migrar en esta spec los textos operativos heredados de cuentas. Se resolverán junto con su rediseño en SPEC 10.

## Riesgos

| Riesgo | Mitigación |
| --- | --- |
| El cálculo del período anterior puede desplazarse un día por mezclar fechas locales y UTC. | Operar con fechas de calendario, mantener entradas `YYYY-MM-DD` y cubrir límites de mes, año y años bisiestos mediante pruebas. |
| Diferencias, porcentajes o participaciones pueden perder precisión o fallar con netos negativos. | Parsear importes como enteros decimales, usar el valor absoluto de la referencia como denominador y probar cero, negativos, redondeo y magnitudes grandes. |
| Cargar período actual, referencia y tendencia anual aumenta el número de RPC y puede producir respuestas fuera de orden. | Ejecutar solicitudes independientes en paralelo, versionar cada carga, descartar respuestas obsoletas y conservar módulos válidos ante fallos parciales. |
| Una referencia sin historial puede interpretarse como error cuando realmente representa ausencia de actividad. | Normalizar cantidades ausentes a `0.00` y reservar “Comparación no disponible” para errores de carga, no para períodos vacíos. |
| Un porcentaje muy grande puede romper tarjetas estrechas cuando la referencia es pequeña. | Permitir ajuste de línea, usar números tabulares y probar valores de varios dígitos a `320px`. |
| Rangos personalizados extensos pueden producir gráficos con demasiados meses y etiquetas superpuestas. | Mantener todos los puntos, reducir adaptativamente las etiquetas visibles del eje y ofrecer los valores completos en la tabla desplegable. |
| Ingreso, gasto y neto pueden compartir valores próximos o cruzar cero, dificultando la lectura del SVG. | Usar escala común con eje cero, trazos diferenciados, marcadores, leyenda textual y tabla exacta. |
| Las barras top 5 de Inicio pueden parecer que suman 100 % aunque existan categorías omitidas. | Calcular cada participación sobre el total completo y etiquetar el bloque como “Principales 5”, sin renormalizar sólo los elementos visibles. |
| El selector de moneda puede quedar apuntando a una moneda que desaparece después de cambiar el período. | Revalidar la selección tras cada carga y elegir PEN si está disponible o la primera moneda resultante. |
| El nuevo dashboard puede introducir regresiones en la extensa página que también gestiona cuentas. | Encapsular las visualizaciones en componentes compartidos, mantener aislados sus estados y verificar todas las operaciones de cuentas antes del cierre. |
| Los estilos heredados de reportes pueden competir con los tokens y componentes de SPEC 08. | Sustituir únicamente los selectores consumidos por `/` y `/reports`, usar tokens semánticos y comprobar ambas vistas en la matriz responsive. |
| Un SVG propio concentra en el proyecto la responsabilidad de escalado y accesibilidad. | Mantener el contrato visual pequeño, acompañarlo siempre con texto y tabla, y verificar teclado, lector de pantalla, contraste y movimiento reducido. |

## Qué **no** incluye esta spec

- Nuevas métricas financieras, presupuestos, metas, proyecciones, alertas o recomendaciones.
- Cambios en Supabase, migraciones, RLS, RPC o reglas financieras.
- Comparativas por categoría o series históricas superpuestas con el período anterior.
- Conversión o consolidación de PEN y USD.
- Transferencias contabilizadas como ingresos o gastos.
- Persistencia o enlaces compartibles de filtros y moneda seleccionada.
- Exportación, impresión, envío o programación de reportes.
- Librerías externas de gráficos, recursos remotos, SSR o rutas de servidor.
- Rediseño operativo de cuentas, movimientos, transferencias, categorías o canales de pago.
- Migración de los textos operativos de cuentas a `es-PE`.

El rediseño de flujos, formularios, historiales, tarjetas, catálogos y diálogos permanece reservado para SPEC 10.
