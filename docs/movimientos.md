# Ingresos, gastos e historial

## Uso

- Desde el inicio, `+` → **Nuevo movimiento** permite registrar un ingreso o gasto. El destino **Movimientos** de la barra inferior abre el historial. Tocar una cuenta en **Cuentas** abre su historial filtrado. Los selectores y el historial muestran el logo del banco junto a la cuenta, o un icono genérico si no tiene imagen.
- El filtro permite consultar todas las cuentas o una concreta, incluidas las archivadas. El historial está agrupado por día en orden descendente, con fecha en español, total neto diario y filas con emoji, categoría, descripción, cuenta e importe. Los ingresos aparecen en verde y los gastos en rojo, con sus signos.
- El administrador puede registrar un movimiento con tipo (ingreso o gasto), cuenta activa, importe positivo en USD, fecha, categoría y descripción opcional de hasta 200 caracteres.
- El importe empieza vacío con `0.00` como hint. Solo admite punto decimal, hasta dos decimales y sin separadores de miles. Se guarda como entero en centavos.
- Los gastos de este módulo son **pagados**: disminuyen el saldo inmediatamente al confirmarse. Los ingresos lo aumentan. Se permiten saldos negativos; no se ha definido una restricción por fondos insuficientes.
- «Retiro de cajero» es una categoría de gasto y no crea un saldo de efectivo separado.
- El menú de cada movimiento permite editarlo o eliminarlo con confirmación. Cambiar el importe, tipo o cuenta revierte el efecto anterior y aplica el nuevo en una sola transacción. La fecha, categoría y descripción también son editables.
- El usuario de consulta ve la misma información sin acciones de escritura.
- Las cuentas archivadas conservan su historial, pero no admiten nuevos movimientos ni la modificación o eliminación de los existentes.

## Categorías iniciales

Ingresos: Sueldo, Otros ingresos.

Gastos: Alimentación, Hogar, Transporte, Salud, Ocio, Retiro de cajero y Otros gastos.

Al cambiar el tipo en el formulario hay que seleccionar de nuevo una categoría compatible. Las categorías iniciales se complementan con las personalizadas de **Administración**; cada una incluye un emoji. Ver [catálogos](catalogos.md). Una categoría desactivada puede conservarse en sus movimientos anteriores, pero no elegirse para nuevos registros.

## Persistencia e integridad

Ruta: `households/shared/movements/{movementId}`.

| Campo | Tipo | Descripción |
| --- | --- | --- |
| `accountId` | string | ID de cuenta bancaria |
| `type` | string | `income` o `expense` |
| `amountCents` | int | Importe positivo, hasta 999999999999 centavos |
| `date` | timestamp | Fecha de operación; el selector usa días del calendario local entre 1900 y 2100 |
| `category` | string | Identificador de categoría compatible con el tipo |
| `description` | string | Texto opcional; vacío si no se indica |
| `createdAt` | timestamp | Creación en el servidor, inmutable |
| `updatedAt` | timestamp | Última modificación en el servidor |

El saldo inicial de una cuenta no genera un documento de movimiento ni se cuenta como ingreso. Las [transferencias](transferencias.md) se guardan por separado y no se cuentan como ingresos ni gastos.

Cada guardado lee el movimiento anterior y las cuentas afectadas antes de escribir. La transacción aplica:

`saldo nuevo = saldo anterior − efecto anterior del movimiento + efecto nuevo del movimiento`

Las reglas de Firestore comprueban ambos lados: el movimiento debe estar acompañado de las actualizaciones exactas de sus cuentas. Un cambio de cuenta debe actualizar ambas. Los campos internos `lastMovementId` y `balanceOperation: movement:<id>` enlazan la operación para esta comprobación y la diferencian de una transferencia; no son una auditoría. Solo se conserva el estado vigente de los movimientos.

Las transacciones requieren conexión al servidor. No se encolan escrituras financieras offline ni se muestra éxito antes de la confirmación. El formulario retiene el ID para que un reintento de creación no duplique el movimiento mientras siga abierto; eliminar un movimiento ya eliminado es una operación sin efecto. Las transacciones concurrentes recalculan desde los datos vigentes del servidor.

## Publicación y verificación

Publicar las reglas actualizadas antes de usar el módulo:

```bash
firebase deploy --only firestore:rules --project monedario-8110e
```

Verificación manual con dos dispositivos o sesiones:

1. Crear una cuenta con saldo inicial `$500.00`. Su historial debe estar vacío.
2. Registrar ingreso de `$100.00`: saldo `$600.00`.
3. Registrar gasto de `$40.25`: saldo `$559.75`.
4. Editar ese gasto a `$50.25`: saldo `$549.75`.
5. Cambiar el gasto a otra cuenta activa: la primera recupera `$600.00` y la segunda disminuye `$50.25`.
6. Eliminar el gasto: se revierte su efecto en la segunda cuenta.
7. Comprobar que el usuario de consulta ve las modificaciones sin poder realizarlas.
8. Desconectar internet después de sincronizar: el historial local sigue consultable y no se puede confirmar ningún registro, edición o eliminación.
9. Crear una cuenta con saldo cero, archivarla y comprobar que su historial continúa accesible sin acciones de escritura.

Las pruebas automatizadas cubren aritmética exacta, cambios de tipo/cuenta, reversión al eliminar, errores y permisos del ViewModel, validaciones e interacción del formulario, y la integridad de las operaciones desde el backend con el emulador de Firestore.

## Integraciones

Los [gastos recurrentes](gastos-recurrentes.md) y [pagos de tarjetas](pagos-de-tarjetas.md) aparecen en el historial al confirmar el pago. El [dashboard por período y cuenta](dashboard.md) ya está disponible en Inicio y se actualiza al registrar, editar o eliminar movimientos.
