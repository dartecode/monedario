# Dashboard de ingresos y gastos

## Acceso y contenido

La pestaña **Resumen**, disponible para ambos usuarios, muestra los dashboards. También se abre desde **Ver resumen** en Inicio:

- Ingresos, gastos pagados y diferencia del período.
- Distribución por categoría en dos tarjetas de dona: gastos e ingresos, con emoji, nombre, importe y porcentaje.
- Evolución mensual de ingresos y gastos con barras, meses sin operaciones y desplazamiento horizontal. Tocar una barra muestra su importe exacto.
- Acciones para reintentar si hay errores. El estado de sincronización se consulta en Inicio.
- Ingresos acumulados del período. El botón `+` y la navegación inferior continúan disponibles.

## Filtros

- **Mes:** mes calendario seleccionado; es el filtro inicial, usando el mes actual al abrir la sesión.
- **6 meses:** seis meses calendario, terminando en el mes seleccionado.
- **Año:** año calendario seleccionado.
- **Personalizado:** rango de fechas elegido en el calendario, con ambos extremos incluidos.

Las flechas retroceden/avanzan un mes para Mes/6 meses, o un año para Año. En Personalizado se usa el calendario para cambiar las fechas. Tocar el texto central del período también abre el calendario. Los límites son 1900–2100, iguales a los del registro de movimientos.

El filtro de cuenta permite elegir todas o una concreta, incluidas las archivadas. Afecta a los importes, categorías y barras mensuales. Los filtros se conservan al cambiar de módulo durante la sesión. La evolución mensual respeta el mismo período; no mezcla meses externos al rango. Un rango parcial solo considera las fechas elegidas dentro de cada mes.

## Reglas de cálculo

Los importes se suman como enteros en centavos:

`diferencia = ingresos del período − gastos pagados del período`

Se usan los movimientos vigentes de `households/shared/movements` y la distribución
por cuota de pagos confirmados de `households/shared/cardPayments`. El pago global
no se cuenta como un gasto adicional. La **fecha de operación** determina el período;
en tarjetas es la fecha real del pago, no la fecha de compra ni el mes de vencimiento.
Anular un pago elimina sus contribuciones del resumen.

- Los saldos iniciales no generan movimientos ni se reconocen como ingresos.
- Las transferencias tienen su propia colección y no entran como ingresos o gastos.
- Los movimientos de cuentas archivadas siguen formando parte de los reportes históricos.
- Los movimientos de categorías desactivadas se conservan. La agrupación usa el ID de categoría, por lo que cambiar su nombre o emoji no divide los totales.
- Los nombres y emojis se resuelven con el catálogo compartido actualizado.
- Las ediciones y eliminaciones recalculan el resumen desde el estado vigente, sin acumular duplicados.
- Los porcentajes y alturas de barras son representaciones visuales; los valores monetarios se mantienen exactos en centavos.

### Saldo actual frente a resultado del período

La tarjeta de saldo del hogar está en **Inicio** y suma los saldos actuales de todas las cuentas activas. No depende del período ni de la cuenta elegidos en Resumen. Los saldos individuales se consultan en **Cuentas**.

Ese saldo sí refleja saldos iniciales y transferencias, mientras que los totales de ingresos/gastos no los incluyen. Por eso se etiqueta explícitamente como **saldo actual**, independiente del período, y la diferencia no se presenta como saldo bancario.

## Arquitectura y sincronización

El dashboard se organiza por capas:

- `lib/domain/models/dashboard_report.dart`: rangos de calendario y resultados inmutables; cálculo puro de totales, categorías y meses.
- `lib/domain/use_cases/calculate_income_trend.dart`: acumulado de ingresos por fecha, período y cuenta, independiente de los widgets.
- `lib/ui/features/dashboard/view_models/dashboard_view_model.dart`: filtros, selección de cuenta y recomputación al recibir cambios de los ViewModels de cuentas/movimientos.
- `lib/ui/features/dashboard/views/`: filtros, tarjetas, donas de gastos e ingresos y visualizaciones adaptadas a móvil.

Se reutilizan las suscripciones y repositorios de la sesión. No se escriben documentos agregados ni se abren consultas financieras adicionales para el dashboard. El cálculo es de consulta para administrador y viewer.

Sin conexión se utiliza la última información recibida de Firestore y se indica el estado local. Un fallo inicial no se presenta como un total cero confirmado: se muestran guiones hasta tener datos; si ya había movimientos recibidos, se conservan sus cálculos con el aviso de error/local. Cambiar filtros no actualiza artificialmente la hora de sincronización.

## Verificación

Ejemplo con saldo inicial de `$500.00`:

1. Registrar ingreso de `$100.00` y gasto de `$40.25` en noviembre.
2. En noviembre, la cuenta debe mostrar ingresos `$100.00`, gastos `$40.25` y diferencia `$59.75`. Su saldo actual será `$559.75` si no tiene más operaciones.
3. Transferir `$50.00` a otra cuenta: el saldo de la primera baja, pero sus ingresos/gastos/diferencia no cambian. El saldo total del hogar se conserva.
4. Cambiar a un mes vacío: ingresos y gastos deben ser cero; el saldo actual continúa mostrando el saldo bancario vigente.
5. Probar 6 meses, año y un rango personalizado. Una operación del último día está incluida; la del día siguiente, excluida.
6. Archivar una cuenta con saldo cero y comprobar que sus movimientos siguen apareciendo en períodos históricos y en su filtro.
7. Cambiar el nombre/emoji de una categoría y comprobar que la distribución conserva sus importes.

Las pruebas automatizadas cubren centavos, fechas límite, años bisiestos, cambios de año, meses vacíos, rangos parciales, cuentas archivadas, actualización en vivo, caché, errores, selección de filtros, emojis y gráficos en una pantalla estrecha con texto ampliado.

## Siguiente etapa

La [configuración de tarjetas](tarjetas-de-credito.md), las compras, cuotas y
[pagos globales del período](pagos-de-tarjetas.md) están implementados en Cuentas.
Inicio muestra el primer [gasto recurrente](gastos-recurrentes.md) pendiente. Queda pendiente la vista conjunta de próximos vencimientos.
