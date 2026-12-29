# Gastos recurrentes

En **Inicio → Gastos recurrentes → Nuevo gasto**, el administrador elige nombre, categoría de gasto, frecuencia y primer vencimiento. Puede dejar un importe fijo, por ejemplo USD 30 para internet, o marcar **Importe variable** para ingresar el valor de la factura al pagar.

## Calendario y pagos

- Una recurrencia semanal conserva el día de la semana. Las mensuales y anuales conservan la fecha original y usan el último día del mes cuando falta ese día. Una serie del 31 de enero puede vencer el 28 de febrero y el 31 de marzo.
- Se muestran los vencimientos sin pagar hasta hoy y el siguiente de cada serie activa. El orden permite revisar primero los más antiguos.
- **Pagar** permite elegir la cuenta activa, el valor de ese pago y la fecha real. Solo la confirmación genera un movimiento de gasto y descuenta el saldo. El historial y el resumen usan esa fecha y categoría.
- Editar el movimiento conserva el vínculo con el vencimiento. Eliminarlo revierte el saldo y vuelve a mostrar el pendiente si la serie está activa.
- **Pausar** oculta los pendientes y suspende los avisos. **Reanudar** recupera los vencimientos sin pagar, incluidos los del intervalo pausado. **Finalizar** retira la serie y sus pendientes de forma permanente. Los movimientos ya pagados se conservan.
- El usuario de consulta puede revisar vencimientos y permitir avisos. Los cambios requieren permisos de administrador y conexión.

## Avisos locales

Cada usuario permite notificaciones en su dispositivo Android o iOS desde **Gastos recurrentes** o **Tarjetas y créditos** con **Permitir avisos en este dispositivo**. El permiso cubre los tres tipos de pago. Se programan los próximos 60 avisos en conjunto a las 20:00 de Ecuador continental, 7, 3 y 1 día antes. El sistema operativo puede retrasarlos. La app recalcula al sincronizar, volver al primer plano o cambiar de día y cancela sus avisos al cerrar sesión.

Cada tarjeta o crédito de almacén genera un vencimiento por mes con cuotas pendientes, aunque haya varias compras. Se usa el día de pago configurado y, si el mes es más corto, su último día. Pagar el período cancela los avisos restantes. Anular el pago o cambiar el día de vencimiento vuelve a calcular solo los avisos futuros.

Si otra persona paga mientras la app está cerrada o sin conexión, el dispositivo puede conservar el aviso hasta sincronizar. No hay entrega remota ni avisos del sistema en la versión web.

## Datos y publicación

Las series se almacenan en `households/shared/recurringExpenses`. El primer vencimiento se guarda a medianoche UTC y se lee como fecha de calendario. Los pendientes se calculan sin generar escrituras periódicas. El identificador `rec_<serie>_<AAAAMMDD>` vincula cada pago con su vencimiento original y permite reintentar la transacción sin repetir el descuento.

Antes de usar el módulo con el proyecto real, publicar las reglas de Firestore con `firebase deploy --only firestore:rules --project monedario-8110e`. Las pruebas locales están en `test/recurring_test.dart` y en la suite del emulador de Firestore.
