# Transferencias entre cuentas propias

## Uso

- Desde `+` → **Nueva transferencia**, en el inicio o en el historial.
- Requiere dos cuentas bancarias activas diferentes. Si hay menos de dos, se indica que primero deben agregarse.
- Campos: cuenta de origen, cuenta de destino, importe positivo en USD, fecha y descripción opcional de hasta 200 caracteres.
- El importe comienza vacío con `0.00` como hint. Solo admite punto decimal y hasta dos decimales, sin separadores de miles. Se almacena como entero en centavos.
- Confirmar resta el importe del origen y lo suma al destino en una sola transacción. La suma de los saldos no cambia. Se permiten saldos negativos, igual que en los gastos; no se ha definido un bloqueo por fondos insuficientes.
- El administrador puede editar importe, fecha, descripción y ambas cuentas, o eliminar con confirmación. La corrección revierte el efecto anterior y aplica el nuevo conjuntamente, incluso cuando se cambian los dos extremos y hay cuatro cuentas afectadas.
- Si alguna cuenta original está archivada, la transferencia conserva su historial pero no admite edición ni eliminación. Tampoco puede registrarse una transferencia hacia o desde cuentas archivadas.
- El usuario de consulta puede ver las transferencias, sin acciones de escritura.

## Historial y reportes

Las transferencias aparecen una sola vez en el historial general, agrupadas por fecha junto a ingresos y gastos, con icono de intercambio, etiqueta «Transferencia» y descripción. Las cuentas se identifican como «De:» y «A:», cada una con su logo bancario o icono genérico. Los selectores de origen y destino del formulario también muestran esos logos.

Al filtrar por una cuenta se incluyen las transferencias en las que participa: el importe lleva `-` si es origen y `+` si es destino. En el historial general se muestra `↔`. Su color azul las distingue de los ingresos verdes y los gastos rojos.

No tienen categoría y **no se contabilizan como ingreso ni gasto**. Los totales diarios siguen sumando únicamente ingresos menos gastos; los días con transferencias muestran esta aclaración. Un día que solo contiene transferencias tiene total de ingresos menos gastos de `$0.00`, aunque cambien los saldos individuales. No se crean documentos duplicados de movimientos para representar los dos extremos.

## Persistencia

Ruta: `households/shared/transfers/{transferId}`.

| Campo | Tipo | Descripción |
| --- | --- | --- |
| `sourceId` | string | Cuenta de origen |
| `destinationId` | string | Cuenta de destino, distinta del origen |
| `amountCents` | int | Importe positivo hasta 999999999999 centavos |
| `date` | timestamp | Fecha elegida, entre 1900 y 2100 |
| `description` | string | Texto opcional, vacío si se omite |
| `createdAt` | timestamp | Creación en servidor, inmutable |
| `updatedAt` | timestamp | Última modificación en servidor |

La transacción lee primero la transferencia vigente y todas las cuentas afectadas. Para cada una aplica:

`saldo nuevo = saldo actual − efecto anterior de la transferencia + efecto nuevo`

El efecto es negativo para el origen, positivo para el destino y cero para las cuentas que no participan. Las reglas comprueban todos los extremos y rechazan escrituras aisladas, saldos incorrectos, referencias inexistentes, cuentas archivadas, cambios de saldo fuera de límites y modificaciones del usuario de consulta.

Las cuentas guardan `lastTransferId` y `balanceOperation: transfer:<id>` como enlaces de validación. Los movimientos usan `balanceOperation: movement:<id>`. Este marcador exclusivo impide que una actualización de saldo se utilice para respaldar simultáneamente un movimiento y una transferencia. Son metadatos operativos, no una auditoría.

Las cuentas anteriores sin estos campos se siguen leyendo normalmente. Los enlaces se agregan al confirmar una operación nueva. Las reglas actualizadas y esta versión de la aplicación deben utilizarse juntas.

## Conexión y reintentos

Las escrituras necesitan transacciones online y confirmación del servidor. La app no encola transferencias offline ni las muestra como confirmadas antes de recibir respuesta. Se conserva la consulta de la última información de Firestore.

El formulario conserva el identificador de creación mientras permanece abierto. Un reintento con el mismo ID y los mismos datos no vuelve a descontar ni acreditar. Eliminar una transferencia ya eliminada no tiene efecto. Las transacciones concurrentes recalculan desde los saldos vigentes del servidor.

## Activación y pruebas

Publicar las reglas actualizadas:

```bash
firebase deploy --only firestore:rules --project monedario-8110e
```

Verificación manual:

1. Crear cuentas A con `$500.00` y B con `$200.00`.
2. Transferir `$50.25` de A a B: saldos `$449.75` y `$250.25`; total `$700.00`.
3. Consultar el historial general y los filtros de A y B. La transferencia debe aparecer una vez por vista, sin aumentar ingresos ni gastos.
4. Editar el importe a `$60.25`: saldos `$439.75` y `$260.25`.
5. Invertir origen/destino y comprobar la reversión de los efectos anteriores.
6. Cambiar las dos cuentas por otras dos activas: las anteriores recuperan sus saldos y las nuevas reciben el efecto.
7. Eliminar: se restauran los saldos sin conservar auditoría de cambios.
8. Consultar desde el usuario viewer y comprobar que no hay opciones de edición.
9. Desconectar después de sincronizar: se puede consultar, pero no guardar, editar ni eliminar.

Las pruebas automatizadas cubren aritmética exacta y conservación del total, corrección de importe, inversión de dirección, cambio de cuatro cuentas, eliminación, permisos, datos inválidos, archivado, reintentos, exclusión de los totales de ingresos/gastos, validaciones del formulario y rechazo de operaciones financieras parciales o mezcladas.
