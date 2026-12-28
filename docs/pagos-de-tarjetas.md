# Pagos globales de tarjetas

## Flujo

En **Cuentas → Tarjetas de crédito → Pagar período**, el administrador:

1. Elige un mes de vencimiento con cuotas pendientes. Se propone el más antiguo.
2. Elige una cuenta bancaria activa y la fecha real del pago.
3. Revisa las compras, el número de cuota de cada una, los importes y la distribución
   por categoría.
4. Confirma el pago completo del período.

El importe se calcula a partir de todas las cuotas pendientes de ese mes. No hay
pagos parciales, intereses ni una segunda entrada manual del total. Los períodos
con cuotas históricas o ya pagadas las excluyen. Los meses de otras cuotas no se
mezclan con el período seleccionado.

Al confirmar, una sola transacción descuenta el total del banco, disminuye la deuda
y las cuotas pendientes de la tarjeta, marca las cuotas cubiertas y guarda el pago.
Las categorías proceden de las compras, aunque después se hayan desactivado.
La fecha de compra y el mes de vencimiento no sustituyen la fecha real del pago.

Ejemplo: cuota de Refrigeradora de USD 100 (Hogar) más cuota de Ropa de USD 30
(Ocio) produce un único pago de USD 130. El banco disminuye USD 130, el resumen
reconoce USD 100 en Hogar y USD 30 en Ocio, y esas cuotas quedan pagadas.

## Consulta y correcciones

Los dos usuarios pueden desplegar los pagos de cada tarjeta para consultar su
período, fecha real, cuenta, total y cuotas. La última información sincronizada se
puede consultar sin conexión. Solo el administrador con perfil y datos confirmados
en línea puede pagar o anular.

**Anular pago** pide confirmación, devuelve el total a la cuenta de origen, restaura
la deuda y deja sus cuotas pendientes. El registro queda identificado como anulado
y deja de contribuir a los gastos. Se puede confirmar otro pago con la cuenta o
fecha correctas. Reintentar una anulación no devuelve el dinero dos veces.
La cuenta y la tarjeta deben seguir activas para anular.

Se puede anular un período anterior aunque haya pagos posteriores: cada cuota
identifica su pago y solo se revierten las cuotas de la operación elegida.
Mientras una compra tenga pagos confirmados, no se permite editarla ni eliminarla.
Se anulan primero esos pagos para corregirla sin dejar saldos o reportes incoherentes.
Las cuotas pagadas antes de Monedario continúan siendo antecedentes independientes.

## Backend y modelo

Confirmar y anular se ejecutan con una transacción de Firestore desde el cliente
(`FirebaseCardPaymentsRepository.confirm` y `cancel`), sin Cloud Functions ni plan
Blaze. La transacción:

- `confirm`: reconsulta la tarjeta, la cuenta y las compras del período, recalcula
  las cuotas pendientes y exige que coincidan exactamente con la revisión enviada.
  Usa `CreditCard.lastPurchaseId` como testigo de concurrencia: si otra escritura
  cambió las cuotas, se rechaza con un error que pide revisar el período. Un
  `fingerprint` normalizado hace idempotente el reintento con el mismo ID.
- `cancel`: reconsulta el pago y revierte exactamente sus referencias (saldo,
  deuda, cuotas marcadas), sin borrar pagos posteriores de una misma compra.

Las reglas de Firestore validan cada escritura en el servidor: permisos de rol,
recalculan la suma de `items`, exigen la correspondencia de cuotas pagadas y
solo permiten `confirmed → cancelled`. El cliente no puede escribir pagos ni
modificar saldos o compras fuera de estos flujos. Como las reglas no ejecutan
consultas, el ViewModel envía los `purchaseIds` del período a la transacción.

Colección `households/shared/cardPayments/{id}`:

| Campo | Contenido |
| --- | --- |
| `cardId`, `accountId` | Tarjeta y cuenta de origen |
| `date` | Fecha real de calendario, codificada a medianoche UTC |
| `period` | Mes de vencimiento `AAAA-MM` |
| `totalCents` | Suma exacta de las cuotas cubiertas |
| `items` | Mapa de compra a número de cuota, centavos, categoría y descripción originales |
| `status` | `confirmed` o `cancelled` |
| `fingerprint` | Solicitud normalizada para reintentos con el mismo ID |
| `createdAt`, `updatedAt`, `cancelledAt` | Tiempos del servidor; el último solo si se anula |

Cada compra incorpora opcionalmente `paidInstallments`, un mapa de número de cuota
a ID del pago, y `lastPaymentId`, el pago que la marcó por última vez. Las compras
existentes sin estos campos no necesitan migración.
La deuda pendiente se calcula descontando antecedentes y cuotas pagadas en la app.
El próximo pendiente busca la primera cuota sin pagar, incluso tras una anulación
de un período antiguo. Cada pago nuevo admite hasta 10 compras. Las reglas validan
explícitamente cada posición y la suma porque Firestore no permite recursión.
Si el período supera ese límite, la app rechaza el pago completo. Las anulaciones
conservan los importes y las cuotas originales, incluso en pagos anteriores
de hasta 400 compras.

El formulario conserva el ID y las cuotas enviadas si la respuesta se pierde.
Reintentar un pago confirmado con la misma solicitud no vuelve a descontar dinero.
Solicitudes concurrentes, incluso con IDs distintos, no pueden pagar dos veces las
mismas cuotas. Un ID anulado no se reutiliza para una nueva confirmación.

## Reportes e historial bancario

`FirestoreMovementsRepository` combina movimientos manuales y la distribución de
pagos confirmados. Genera una vista de gasto por cuota con la fecha real y la cuenta
del pago. No guarda movimientos duplicados y no suma el encabezado global como un
segundo gasto. El filtro por cuenta y los gráficos por período usan esta misma fuente.
Los pagos anulados no generan gastos en esa vista.

Las líneas de gasto de tarjeta son de consulta: se corrigen anulando el pago en
Tarjetas, no editando o eliminando una cuota desde el historial bancario.

## Desarrollo y pruebas

Desde la raíz, con Java 21 y Firebase CLI:

```sh
flutter pub get
npm --prefix tool/firestore_rules ci
flutter analyze
flutter test
firebase emulators:exec --only firestore --project demo-monedario "npm --prefix tool/firestore_rules test && node --test test/firestore_rules_test.mjs"
```

Las pruebas de reglas exigen `FIRESTORE_EMULATOR_HOST` y un proyecto `demo-`.
Cubren autorización, transacciones reales, centavos, concurrencia, duplicaciones,
anulación, períodos anteriores, cuentas archivadas y errores.
Las pruebas Flutter cubren revisión, permisos, reintentos, consulta local, fechas,
distribución del gasto y accesibilidad con teclado y texto ampliado.

## Publicar

Publicar solo las reglas de Firestore antes de usar pagos desde la app. No hace
falta plan Blaze ni desplegar Cloud Functions:

```sh
firebase deploy --only firestore:rules --project monedario-8110e
```

El despliegue no se realiza al ejecutar Flutter. No se necesitan índices compuestos
para la consulta de compras por `cardId`. Las fechas preservan el día de calendario
al decodificarse en la zona horaria del dispositivo.
