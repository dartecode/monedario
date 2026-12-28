# Compras con tarjeta y cuotas

## Uso

En **Cuentas → Tarjetas de crédito → Registrar compra**, el administrador registra:

- Descripción y categoría de gasto activa, incluidas las categorías personalizadas.
- Fecha de compra e importe total en USD.
- Número de cuotas sin intereses, entre 1 y 120; cada cuota debe tener al menos un centavo.
- Mes de vencimiento de la primera cuota del plan original.
- Opcionalmente, cuántas cuotas se pagaron antes de usar Monedario, entre cero y el total.

El próximo corte a partir de la fecha de compra propone el mes del vencimiento
asociado. El día del corte se incluye en ese ciclo. El mes se puede corregir para
coincidir con el estado de cuenta, también para compras del día del corte. Si se
elige manualmente, cambiar la fecha de compra no sobrescribe esa selección.
No puede ser anterior al mes de compra y todo el plan debe quedar entre 1900 y 2100.

En cada tarjeta, las compras se despliegan para consultar categoría, fecha, importe
total, cuotas pagadas y pendientes, siguiente cuota y saldo pendiente. Cada cuota
identifica su número, importe, mes y si es un antecedente ya pagado.
El usuario de consulta tiene acceso a estos datos, también desde la caché local.

## Corregir o eliminar una compra

Al desplegar una compra, el administrador dispone de **Editar compra** y
**Eliminar compra**. El formulario de edición abre con la descripción, importe,
categoría, fecha, cuotas, mes original y antecedentes ya guardados. Permite corregir
esos datos y conserva el mismo identificador y la fecha de creación. La tarjeta
asociada se mantiene. Una categoría desactivada se puede conservar si ya pertenecía
a la compra; al elegir otra, debe ser una categoría de gasto activa.

Guardar revierte la contribución anterior de la compra y aplica la corregida a la
deuda y las cuotas pendientes de la tarjeta. Eliminar pide confirmación y retira
únicamente su contribución vigente, sin alterar las demás compras. Ambas acciones
se confirman en una sola transacción y no modifican saldos bancarios ni gastos
pagados. Una operación fallida conserva la compra y la deuda anterior; reintentar
una eliminación ya confirmada no vuelve a descontar deuda. Editar una compra
eliminada se rechaza, sin recrearla.

Las acciones requieren conexión, perfil confirmado y permisos de administrador.
Las tarjetas archivadas conservan sus compras históricas sin permitir cambios.
Si la compra tiene pagos confirmados en Monedario, primero se anulan sus pagos
desde la tarjeta para habilitar la edición o eliminación.

## Centavos e incorporación de compras anteriores

Todos los cálculos usan enteros en centavos. El importe base es la división entera
del total entre el número de cuotas. Los centavos sobrantes se asignan, de uno en
uno, a las primeras cuotas. La suma siempre coincide con el total.

Ejemplo: USD 100 en tres cuotas produce USD 33.34, USD 33.33 y USD 33.33.
Si una cuota se pagó antes, quedan USD 66.66 y la próxima cuota es la segunda.

Las cuotas anteriores se descuentan únicamente de la deuda pendiente de la compra.
No se generan movimientos ni se vuelven a descontar de los saldos bancarios.
Una compra totalmente pagada se puede incorporar como antecedente sin agregar deuda.

## Persistencia e integridad

Colección: `households/shared/cardPurchases/{purchaseId}`.

| Campo | Contenido |
| --- | --- |
| `cardId` | Identificador de tarjeta activa |
| `description` | Descripción de 1 a 200 caracteres, sin espacios extremos |
| `category` | Identificador de categoría de gasto activa |
| `date` | Fecha de compra, codificada como fecha de calendario UTC |
| `totalCents` | Importe positivo en centavos, hasta `999999999999` |
| `installments` | Número total de cuotas, entre 1 y 120 |
| `firstMonth` | Primer día del mes de la primera cuota, a medianoche UTC |
| `previouslyPaid` | Cuotas pagadas antes de incorporar la compra |
| `paidInstallments` | Mapa opcional de cuota a pago confirmado; solo lo escribe el backend de pagos |
| `createdAt`, `updatedAt` | Marcas de tiempo del servidor |

Las fechas se decodifican conservando su día de calendario, sin desplazamientos
por la zona horaria del dispositivo. Las cuotas se derivan del plan vigente;
no se almacenan documentos individuales en esta etapa.

Una transacción crea la compra y suma únicamente la deuda y las cuotas pendientes
a `creditCards/{cardId}`. El marcador `lastPurchaseId` permite que las reglas
verifiquen ambas escrituras y los efectos de crear, corregir o eliminar la compra. No se escriben
cuentas bancarias, ingresos, gastos ni transferencias. Tampoco cambian los reportes
de gastos pagados. Una tarjeta con deuda o cuotas pendientes no se puede archivar.

El formulario conserva su ID al reintentar. Una creación con los mismos datos y
el mismo ID no duplica deuda. Crear de nuevo un ID con otros datos se rechaza;
la edición explícita revierte los efectos anteriores y aplica los nuevos.
Los permisos de administrador, la tarjeta activa, la categoría y la coherencia
financiera se validan también en el backend. No se permiten modificaciones sin conexión.

## Pagos

El [pago global del período](pagos-de-tarjetas.md) actualiza cuotas y cuentas
bancarias, reconociendo el gasto en la fecha real del pago y distribuyéndolo por
categoría. `previouslyPaid` representa exclusivamente antecedentes; las cuotas
pagadas en Monedario se identifican por separado.

## Verificación y despliegue

```sh
flutter analyze
flutter test
firebase emulators:exec --only firestore --project demo-monedario "npm --prefix tool/firestore_rules test && node --test test/firestore_rules_test.mjs"
```

Las pruebas cubren reparto exacto, calendario, antecedentes, transacciones fallidas,
idempotencia, correcciones, eliminación, categorías, permisos, consulta local,
formularios y texto ampliado.
Las reglas se prueban con Java 21, Firebase CLI y las dependencias de
`tool/firestore_rules` instaladas mediante `npm --prefix tool/firestore_rules ci`.

Para habilitar el módulo en Firebase se deben publicar las reglas actualizadas:

```sh
firebase deploy --only firestore:rules --project monedario-8110e
```
