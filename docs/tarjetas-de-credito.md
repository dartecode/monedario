# Tarjetas y créditos de almacén

## Acceso y alcance

En **Cuentas → Tarjetas y créditos** ambos usuarios pueden consultar las tarjetas.
El administrador puede crearlas, editar su nombre y días de corte/vencimiento,
y archivarlas únicamente si no tienen deuda ni cuotas pendientes.

La sección se integra en el mismo Scaffold y conserva la navegación inferior.
Atrás vuelve a las cuentas bancarias. El acceso **Ver cuentas** de Inicio abre
las cuentas bancarias, aunque se haya visitado antes la sección de tarjetas.

Esta etapa implementa TAR-01 a TAR-04 en cuanto a configuración, consulta y
archivo. También están implementadas las [compras con tarjeta y cuotas](compras-con-tarjeta.md),
incluidas compras anteriores, y el [pago global del período con anulación](pagos-de-tarjetas.md).

## Créditos de almacén

En **Cuentas → Tarjetas y créditos → Agregar crédito de almacén**, indica el
nombre del almacén y el día de vencimiento mensual. **Guardar y agregar cuotas**
guarda el almacén y abre el formulario de compra. Si lo cierras, puedes volver a
abrirlo desde **Registrar compra** en ese almacén.

Ingresa la suma de todas las cuotas del plan, incluidos los intereses pactados.
La aplicación reparte el total en cuotas mensuales y asigna los centavos
sobrantes a las primeras. Verifica el mes de la primera cuota original y marca
cuántas ya pagaste. Por ejemplo, para 12 cuotas de $50 con 3 ya pagadas,
registra $600 y 3 cuotas pagadas. Quedarán 9 cuotas y $450 de deuda.

**Pagar cuotas** reúne las cuotas pendientes de las compras del mismo almacén
para el mes elegido. Al confirmar, se descuenta el total de la cuenta bancaria
seleccionada. La fecha visible en el almacén corresponde a la cuota pendiente
más antigua, incluso si ya venció.

Antes de usar esta versión, publica las reglas de Firestore actualizadas.
Las tarjetas existentes conservan su día de corte y no requieren migración.

## Datos

Colección: `households/shared/creditCards/{cardId}`.

| Campo | Tipo | Regla |
| --- | --- | --- |
| `name` | string | Nombre identificativo, entre 1 y 60 caracteres; se guarda sin espacios en los extremos |
| `closingDay` | int o null | Día de corte de la tarjeta entre 1 y 31. Un crédito de almacén guarda `null`. El tipo de crédito es permanente. |
| `dueDay` | int | Día de vencimiento, entre 1 y 31 |
| `currency` | string | Siempre `USD` |
| `debtCents` | int | Deuda pendiente en centavos, inicia en cero |
| `pendingInstallments` | int | Cuotas pendientes, inicia en cero |
| `archived` | bool | Inicia en `false` |
| `createdAt` | timestamp | Fecha de creación del servidor, inmutable |
| `updatedAt` | timestamp | Última modificación del servidor |
| `lastPurchaseId` | string opcional | Marcador de la última compra creada atómicamente con su deuda y cuotas pendientes |

La configuración no permite editar deuda ni cuotas. Crear una tarjeta no
escribe en cuentas bancarias, movimientos o transferencias. La deuda de tarjetas
se presenta separada del saldo actual del hogar y no se resta dos veces.

Cada formulario conserva el mismo ID al reintentar. Las creaciones repetidas
con el mismo ID y configuración son idempotentes. Editar o archivar utiliza una
transacción que consulta primero la tarjeta vigente y evita sobrescribir los
campos financieros.

Una tarjeta archivada conserva sus datos y se muestra en **Archivo**.
No se permite eliminarla, reactivarla ni modificar su configuración.

## Calendario

`CreditCardCalendar` calcula el próximo corte y el vencimiento asociado a ese
corte, como fechas de calendario locales:

1. El día del corte se incluye si corresponde a hoy; la hora actual no lo excluye.
2. Si ya pasó, se utiliza el corte del mes siguiente.
3. Un día que no existe se ajusta al último día de ese mes.
4. El vencimiento debe quedar después de la fecha de corte. Se toma el día
   configurado del mismo mes si es posterior; en caso contrario, el mes siguiente.

Ejemplos:

- Corte 31 y vencimiento 5, en febrero de 2026: corte el 28 de febrero y
  vencimiento el 5 de marzo.
- La misma configuración en febrero de 2024: corte el 29 de febrero.
- Corte 5 y vencimiento 20: ambas fechas corresponden al mismo mes.
- Corte 28 y vencimiento 30, en febrero de 2026: ambas fechas se ajustarían al
  28; el vencimiento se desplaza al 30 de marzo para quedar después del corte.

La pantalla identifica estos datos como el **calendario del próximo corte**.
No representan una factura pendiente ni una confirmación de pago. Cada compra
conserva la selección de su primer período de cuota para ajustarla al estado
de cuenta bancario, independientemente de futuras ediciones del calendario.

## Arquitectura

- Dominio: `credit_card.dart` y `credit_card_calendar.dart`.
- Datos: `credit_card_record.dart` y `credit_cards_repository.dart`.
- Presentación: `ui/features/credit_cards/view_models/` y `views/`.
- Inyección: `AppDependencies` y `bootstrap_dependencies.dart`.

El ViewModel publica estado de solo lectura, conserva los últimos datos recibidos
y bloquea comandos duplicados. El usuario de consulta, los datos procedentes de
caché y un perfil aún sin confirmar no habilitan escrituras. Un fallo inicial
se muestra con un guion, no como deuda cero confirmada.

## Publicar las reglas

El backend debe utilizar la versión actualizada de `firestore.rules` para
permitir guardar tarjetas. Desde la raíz del proyecto:

```sh
firebase deploy --only firestore:rules --project monedario-8110e
```

Las reglas validan identidad y rol, tipos de datos, días, moneda, metadatos,
deuda inicial cero, protección de campos financieros y restricciones de archivo.

## Verificación

```sh
flutter analyze
flutter test
```

`test/credit_cards_test.dart` cubre calendario, años bisiestos, idempotencia,
conservación de saldos bancarios, bloqueo de archivo, errores, consulta local,
permisos, formularios, reintentos, texto ampliado y navegación desde Cuentas.

Para comprobar las reglas en un proyecto local de emulación:

```sh
npm --prefix tool/firestore_rules ci
firebase emulators:exec --only firestore --project demo-monedario "npm --prefix tool/firestore_rules test"
```

Se requiere Firebase CLI y Java 21. Las pruebas usan un proyecto `demo-` y no
modifican la base de datos de producción. Comprueban lecturas autorizadas,
rechazo de escrituras del usuario de consulta, datos inválidos, protección de
deuda/cuotas y archivo de tarjetas.
