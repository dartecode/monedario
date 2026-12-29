# Requisitos de Monedario

**Versión:** 1.0 — borrador consolidado  
**Fecha:** 6 de noviembre de 2026  
**Estado:** alcance funcional definido; propuestas y detalles pendientes identificados al final.

## 1. Objetivo

Crear una aplicación móvil para administrar las finanzas compartidas de un hogar de dos personas. Permitirá gestionar múltiples cuentas bancarias, gastos, ingresos, transferencias, tarjetas de crédito y gastos recurrentes.

Spendee será la referencia de experiencia de uso, especialmente por la organización de cuentas bancarias y los dashboards de gastos e ingresos. La aplicación se personalizará según las necesidades descritas en este documento.

## 2. Plataforma y alcance general

| Aspecto | Requisito |
| --- | --- |
| Tecnología móvil | Flutter |
| Plataformas | Android e iOS |
| País | Ecuador |
| Moneda | Dólar estadounidense, USD |
| Usuarios | Dos usuarios con información financiera compartida |
| Autenticación | Inicio de sesión con Google mediante Firebase Authentication |
| Registro de movimientos | Manual y con conexión a internet |
| Sin conexión | Consulta de la última información sincronizada |
| Historial de cambios | No se conservará una auditoría de ediciones o eliminaciones |

La autenticación utiliza Firebase Authentication. En la implementación de cuentas bancarias se adoptó Cloud Firestore para los perfiles, los datos compartidos y su consulta local; los gastos recurrentes usan avisos locales en Android e iOS.

## 3. Usuarios, acceso y permisos

### 3.1 Roles

| Acción | Administrador | Usuario de consulta |
| --- | --- | --- |
| Ver cuentas, saldos y movimientos | Sí | Sí |
| Ver tarjetas, compras, cuotas y pagos | Sí | Sí |
| Ver dashboards | Sí | Sí |
| Recibir recordatorios | Sí | Sí |
| Registrar, editar y eliminar gastos e ingresos | Sí | No |
| Registrar transferencias y confirmar pagos | Sí | No |
| Administrar cuentas y tarjetas | Sí | No |
| Administrar categorías y gastos recurrentes | Sí | No |

### 3.2 Requisitos de acceso

Cuentas y roles confirmados:

| Cuenta Google | Rol |
| --- | --- |
| darteto@gmail.com | Administrador (`admin`) |
| feergomeez28@gmail.com | Solo consulta (`viewer`) |

Los perfiles se administran manualmente en `users/{uid}` de Firestore. La aplicación no puede crearlos ni modificar sus roles. Ver [configuración de Firebase](configuracion-firebase.md).

- **USR-01:** permitir el acceso de las dos cuentas Google autorizadas.
- **USR-02:** compartir la misma información financiera entre ambos usuarios.
- **USR-03:** impedir que otras cuentas accedan a la información, aunque puedan autenticarse con Google.
- **USR-04:** validar los permisos en el backend, además de reflejarlos en la interfaz.

## 4. Cuentas bancarias

- **CTA-01:** permitir crear múltiples cuentas bancarias.
- **CTA-02:** registrar un nombre y un saldo inicial por cuenta.
- **CTA-03:** mostrar el saldo actual y el historial de movimientos de cada cuenta.
- **CTA-04:** actualizar automáticamente el saldo al confirmar operaciones que lo afecten.
- **CTA-05:** permitir archivar cuentas únicamente cuando su saldo sea cero.
- **CTA-06:** conservar los movimientos y su participación en los reportes históricos al archivar una cuenta.
- **CTA-07:** impedir nuevas operaciones sobre cuentas archivadas.

Solo se gestionarán cuentas bancarias; no se administrará una cuenta de efectivo.

### 4.1 Reglas de saldo

- Un ingreso aumenta el saldo de la cuenta asociada.
- Un gasto pagado disminuye su saldo.
- Un pago de tarjeta disminuye el saldo de la cuenta bancaria utilizada.
- Un gasto pendiente no modifica el saldo.
- El saldo inicial es el punto de partida de la cuenta y no un ingreso del período.

### 4.2 Retiros de cajero

- **RET-01:** un retiro de cajero se registra como gasto y disminuye el saldo bancario.
- El efectivo retirado se considera gastado desde ese momento; no se gestiona como un saldo de efectivo separado.
- Registrar posteriormente las compras hechas con ese efectivo como nuevos gastos duplicaría su contabilización; el flujo previsto no requiere ese registro adicional.

## 5. Gastos, ingresos y categorías

- **MOV-01:** permitir el registro manual de gastos e ingresos.
- **MOV-02:** asociar cada movimiento con una cuenta bancaria.
- **MOV-03:** manejar todos los importes en USD.
- **MOV-04:** permitir categorizar los movimientos.
- **MOV-05:** permitir al administrador editar y eliminar movimientos.
- **MOV-06:** recalcular los saldos y datos relacionados cuando se edite o elimine un movimiento.
- **MOV-07:** no conservar un historial de los cambios realizados.
- **CAT-01:** permitir crear y personalizar categorías.

### 5.1 Datos propuestos de un movimiento

| Dato | Uso |
| --- | --- |
| Importe | Valor en USD |
| Fecha | Fecha de la operación; en gastos pagados, fecha real del pago |
| Cuenta bancaria | Cuenta afectada |
| Categoría | Clasificación del ingreso o gasto |
| Descripción | Texto opcional |

Los campos exactos y sus validaciones se detallarán al diseñar los formularios.

## 6. Transferencias entre cuentas propias

- **TRF-01:** permitir transferencias entre cuentas bancarias propias.
- **TRF-02:** disminuir el saldo de la cuenta de origen y aumentar el de destino por el mismo importe.
- **TRF-03:** no contabilizar una transferencia como ingreso ni como gasto.
- **TRF-04:** aplicar ambas modificaciones de saldo de forma conjunta.
- **TRF-05:** al corregir o eliminar una transferencia, recalcular ambas cuentas.

## 7. Tarjetas de crédito

### 7.1 Configuración

- **TAR-01:** permitir administrar tarjetas de crédito.
- **TAR-02:** permitir configurar sus fechas de corte y vencimiento.
- **TAR-03:** permitir archivar una tarjeta únicamente cuando no tenga deuda ni cuotas pendientes.
- **TAR-04:** conservar su información histórica al archivarla e impedir nuevas operaciones.

Los datos mínimos previstos son el nombre identificativo y los días de corte y vencimiento. El límite de crédito no quedó confirmado como parte del alcance inicial.

### 7.2 Compras y cuotas

- **COM-01:** registrar compras con tarjeta e identificar su categoría.
- **COM-02:** registrar importe total, número de cuotas y mes de la primera cuota.
- **COM-03:** manejar compras sin intereses.
- **COM-04:** mostrar cuotas pagadas, pendientes, próxima cuota e importe restante de cada compra.
- **COM-05:** proponer el período de cobro según el corte y permitir corregirlo para coincidir con el estado de cuenta bancario, incluidas las compras del día del corte.
- **COM-06:** registrar una compra sin disminuir el saldo bancario ni contabilizarla todavía como gasto pagado.

Datos previstos de una compra:

- Descripción.
- Categoría.
- Fecha de compra.
- Importe total.
- Número de cuotas.
- Mes de la primera cuota.

### 7.3 Incorporación de compras existentes

- **ANT-01:** permitir incorporar compras cuyo pago comenzó antes de utilizar la aplicación.
- **ANT-02:** permitir indicar cuántas cuotas ya se pagaron.
- **ANT-03:** calcular las cuotas y el importe pendientes a partir de esos datos.
- **ANT-04:** tratar las cuotas anteriores como antecedentes: no volver a descontarlas del saldo inicial ni generar gastos nuevos por ellas.

Ejemplo: una compra de USD 600 en seis cuotas, con dos cuotas ya pagadas, comienza con cuatro cuotas pendientes y USD 400 por pagar. La próxima cuota es la tercera de seis.

### 7.4 Pago global del período

- **PAG-01:** registrar el pago global completo correspondiente al período de una tarjeta.
- **PAG-02:** indicar tarjeta, cuenta bancaria de origen, fecha real, importe y cuotas cubiertas.
- **PAG-03:** mostrar qué cuota de cada compra se está pagando, por ejemplo, cuota 3 de 12.
- **PAG-04:** descontar el importe pagado de la cuenta bancaria seleccionada.
- **PAG-05:** reconocer el gasto en la fecha real del pago, no en la fecha de compra.
- **PAG-06:** distribuir el gasto entre las categorías originales de las compras.
- **PAG-07:** actualizar las cuotas pagadas y pendientes de cada compra.
- **PAG-08:** evitar que el pago global y sus cuotas se cuenten como gastos separados.
- **PAG-09:** asegurar que la suma de los importes distribuidos coincida con el pago global.

La primera versión contempla pagos completos del período. No contempla pagos parciales ni cálculo de intereses.

**Propuesta de interacción:** mostrar las cuotas correspondientes al período y permitir revisar su distribución antes de confirmar el pago.

### 7.5 Ejemplo de pago y categorización

| Compra | Plan | Cuota incluida | Categoría |
| --- | --- | --- | --- |
| Refrigeradora de USD 600 | 6 cuotas de USD 100 | 2 de 6: USD 100 | Hogar |
| Ropa de USD 90 | 3 cuotas de USD 30 | 1 de 3: USD 30 | Ropa |
| **Pago global** | | **USD 130** | |

Al confirmar el pago:

- El saldo bancario disminuye USD 130.
- El gasto total reconocido es USD 130 en la fecha real del pago.
- El dashboard distribuye USD 100 a Hogar y USD 30 a Ropa.
- Quedan cuatro cuotas de la refrigeradora y dos de ropa.

## 8. Gastos recurrentes

- **REC-01:** permitir configurar gastos semanales, mensuales y anuales.
- **REC-02:** mostrar cada vencimiento como pendiente de pago.
- **REC-03:** no afectar saldos ni gastos pagados hasta confirmar el pago.
- **REC-04:** al confirmar, indicar la cuenta bancaria y la fecha real del pago.
- **REC-05:** permitir que la fecha real del pago sea distinta de la prevista.
- **REC-06:** generar los siguientes vencimientos según la frecuencia configurada.

## 9. Recordatorios

- **NOT-01:** enviar recordatorios de gastos recurrentes, tarjetas y créditos de almacén.
- **NOT-02:** enviarlos a ambos usuarios.
- **NOT-03:** programar tres avisos por vencimiento: siete días, tres días y un día antes.
- **NOT-04:** programarlos a las **20:00 de Ecuador continental**, zona horaria `America/Guayaquil` (UTC−5).
- **NOT-05:** al confirmar el pago, cancelar los avisos pendientes de ese vencimiento para ambos usuarios.
- **NOT-06:** reprogramar los avisos cuando cambie el vencimiento.
- **NOT-07:** si una fecha de aviso ya pasó al crear el vencimiento, programar únicamente los avisos futuros.

La recepción de avisos no concede permisos de edición al usuario de consulta.

## 10. Dashboards y referencia visual

Está confirmado que la aplicación debe ofrecer dashboards de gastos e ingresos, inspirados en Spendee, y facilitar la gestión de múltiples cuentas bancarias.

### Contenido propuesto para validación visual

- Saldo total y saldo por cuenta bancaria.
- Ingresos y gastos pagados del período.
- Diferencia entre ingresos y gastos.
- Gastos por categoría.
- Evolución mensual de ingresos y gastos.
- Próximos pagos de tarjetas y gastos recurrentes.
- Filtros por período y cuenta bancaria.

### Reglas de los reportes

- Separar los pagos pendientes de los gastos efectivamente pagados.
- No contar transferencias como ingresos o gastos.
- No contar saldos iniciales como ingresos.
- Distribuir los pagos de tarjeta según las categorías de las compras.
- Conservar la información histórica de cuentas y tarjetas archivadas.

### Navegación propuesta

1. Inicio o dashboard.
2. Cuentas bancarias.
3. Tarjetas, compras, cuotas y pagos.
4. Historial de movimientos.
5. Configuración de categorías, recurrencias y preferencias.

La distribución definitiva, colores, gráficos y formularios se definirán en el diseño de pantallas.

## 11. Conexión, sincronización y consulta local

- **OFF-01:** guardar la última información sincronizada para consultarla sin internet.
- **OFF-02:** impedir el registro de movimientos sin conexión.
- **OFF-03:** mostrar el estado de conexión y la fecha de la última sincronización.
- **SYN-01:** reflejar las modificaciones del administrador para ambos usuarios cuando tengan conexión.
- **SYN-02:** informar si una operación no se guardó; no mostrarla como confirmada.

**Propuesta pendiente de confirmación explícita:** exigir conexión también para editar, eliminar y cambiar configuraciones, dejando toda la aplicación en modo de solo consulta sin internet.

## 12. Integridad de datos

Los siguientes requisitos técnicos se derivan de las reglas funcionales:

- **INT-01:** manejar importes con precisión de centavos, evitando errores de aritmética de punto flotante.
- **INT-02:** mantener coherentes los saldos, pagos y cuotas al crear, editar o eliminar operaciones.
- **INT-03:** completar conjuntamente las operaciones relacionadas, como una transferencia o un pago global y sus cuotas.
- **INT-04:** evitar duplicaciones cuando se reintente una operación por problemas de conexión.
- **INT-05:** proteger los datos mediante autorización del lado del backend.
- **INT-06:** conservar el historial financiero necesario para reportes, aunque no se conserve auditoría de cambios.

No conservar auditoría de cambios no significa eliminar el historial de movimientos vigentes ni los datos de entidades archivadas.

## 13. Criterios de aceptación principales

| ID | Caso | Resultado esperado |
| --- | --- | --- |
| AC-01 | Saldo inicial de USD 500 e ingreso de USD 100 | Saldo de USD 600; ingresos del período de USD 100. |
| AC-02 | Transferir USD 50 entre dos cuentas propias | Origen disminuye USD 50; destino aumenta USD 50; ingresos y gastos no cambian. |
| AC-03 | Retirar USD 40 del cajero | El saldo disminuye USD 40 y se registra un gasto de USD 40. |
| AC-04 | Registrar una compra de USD 600 en seis cuotas | Se generan seis cuotas; no cambia el saldo bancario ni el gasto pagado. |
| AC-05 | Pagar en febrero una cuota de USD 100 de una compra de enero | El banco disminuye USD 100 y el gasto se reconoce en febrero. |
| AC-06 | Incorporar una compra de seis cuotas con dos ya pagadas | Quedan cuatro pendientes; las dos anteriores no afectan los saldos ni generan gastos nuevos. |
| AC-07 | Pagar globalmente USD 100 de Hogar y USD 30 de Ropa | El banco disminuye USD 130; el gasto es USD 130 y se distribuye entre ambas categorías. |
| AC-08 | Vencer un gasto recurrente sin confirmar su pago | Permanece pendiente sin afectar el saldo ni el gasto pagado. |
| AC-09 | Confirmar un gasto recurrente | Se registra con la cuenta y fecha real seleccionadas y se descuentan los fondos. |
| AC-10 | El usuario de consulta intenta modificar datos | La operación se rechaza, también desde el backend. |
| AC-11 | Abrir la app sin internet después de haber sincronizado | Se muestra la última información guardada y no se permite registrar movimientos. |
| AC-12 | Editar o eliminar un movimiento | Se recalculan sus efectos sin conservar una auditoría del cambio. |
| AC-13 | Llegar a siete, tres o un día antes de un vencimiento pendiente | Se programa el recordatorio a las 20:00 de Ecuador para ambos usuarios. |
| AC-14 | Confirmar el pago antes de los siguientes recordatorios | Se cancelan los avisos pendientes de ese vencimiento para ambos usuarios. |
| AC-15 | Intentar archivar una cuenta con saldo distinto de cero | La operación se rechaza. |
| AC-16 | Intentar archivar una tarjeta con deuda o cuotas pendientes | La operación se rechaza. |
| AC-17 | Archivar una cuenta o tarjeta que cumple las condiciones | Se conserva su historia y no admite nuevas operaciones. |
| AC-18 | Reintentar un pago ya confirmado por un fallo de comunicación | No se duplica el pago, el gasto ni el descuento bancario. |

## 14. Alcance excluido de la primera versión

- Registro de movimientos sin conexión.
- Pagos parciales de tarjetas.
- Cálculo de intereses de tarjetas.
- Gestión de saldos de efectivo.
- Monedas distintas de USD.
- Auditoría de ediciones y eliminaciones.

No se han solicitado como parte de esta versión la conexión automática con bancos, importación de archivos, lectura de comprobantes, presupuestos ni metas de ahorro.

## 15. Detalles pendientes antes de implementar

Estos puntos no cambian el alcance principal, pero requieren definición durante el diseño:

1. **Diseño visual:** validar el contenido exacto de los dashboards y las pantallas, usando Spendee como referencia.
2. **Modo sin conexión:** confirmar el bloqueo de todas las modificaciones, además del registro de movimientos ya acordado.
3. **Cuotas y centavos resuelto:** los centavos sobrantes se distribuyen de uno en uno entre las primeras cuotas, conservando exactamente el total. Ver [compras con tarjeta](compras-con-tarjeta.md).
4. **Calendario:** los gastos recurrentes usan el último día del mes si el día original no existe.
5. **Notificaciones:** concretar permisos y comportamiento cuando el dispositivo esté sin conexión; los horarios descritos son la programación requerida, no una garantía de entrega del sistema operativo.
6. **Archivo:** decidir si se permitirá reactivar cuentas y tarjetas archivadas.
7. **Configuración inicial resuelta:** autorizar manualmente los dos UID mediante documentos `users/{uid}` con correo, rol y estado activo. El procedimiento está en `configuracion-firebase.md`.
8. **Arquitectura:** código organizado en dominio, datos y presentación MVVM, con servicios inyectables y estado de solo lectura. Cuentas bancarias, movimientos y transferencias usan transacciones de Cloud Firestore con validación atómica de saldos. Los pagos globales se confirman y anulan mediante transacciones de Firestore ejecutadas desde el cliente, validadas por reglas de seguridad. Ver [arquitectura](arquitectura.md) y [pagos de tarjetas](pagos-de-tarjetas.md). Los avisos de recurrencias se actualizan en cada dispositivo al sincronizar.

## 16. Siguiente etapa

El acceso, las cuentas bancarias y el registro, edición y eliminación de ingresos, gastos y transferencias ya están implementados, con historial agrupado por fecha y actualización atómica de saldos. También están implementados los catálogos compartidos y el dashboard de ingresos y gastos. Las tarjetas permiten configurar sus fechas, registrar y corregir compras nuevas o anteriores, consultar cuotas y archivar sin deuda ni cuotas pendientes. El pago global del período permite revisar todas sus cuotas, confirmar el descuento bancario y distribuir el gasto en las categorías originales usando la fecha real. Incluye anulación atómica para corregir pagos y protección contra duplicaciones. Ver [cuentas bancarias](cuentas-bancarias.md), [movimientos](movimientos.md), [transferencias](transferencias.md), [catálogos](catalogos.md), [dashboard](dashboard.md), [tarjetas](tarjetas-de-credito.md), [compras con tarjeta](compras-con-tarjeta.md) y [pagos de tarjetas](pagos-de-tarjetas.md) para el alcance, modelo y verificación. Los [gastos recurrentes](gastos-recurrentes.md) incluyen pagos y avisos locales. Las tarjetas y los créditos de almacén comparten los avisos locales por período pendiente. La vista de [vencimientos](vencimientos.md) reúne los pagos pendientes en una agenda y un calendario mensual desde Inicio.
