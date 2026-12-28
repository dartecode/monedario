# Cuentas bancarias

## Implementado

- Pantalla principal después de autenticar y validar el perfil.
- Cuentas compartidas entre los dos miembros, saldo por cuenta y total de cuentas activas en USD.
- Creación con selección obligatoria de banco, nombre personalizado de hasta 60 caracteres y saldo inicial, y edición del nombre.
- Selector y tarjetas con los logos locales de los ocho bancos originales: Pichincha, Guayaquil, Pacífico, Produbanco, Austro, Bolivariano, Internacional y Solidario. Los recursos están en `assets/images/` y se muestran sin recortar ni deformar sobre fondo blanco. Los bancos nuevos de [Administración](catalogos.md) se muestran con icono genérico.
- Importes almacenados como enteros en centavos. El formulario acepta únicamente punto decimal, hasta dos decimales, sin separadores de miles. Admite saldos iniciales negativos. El campo comienza vacío con `0.00` como hint; el saldo es obligatorio y debe escribirse `0` para una cuenta sin fondos.
- El saldo inicial no genera un ingreso ni un movimiento.
- Archivo solo con saldo cero. Conserva el documento; las cuentas archivadas son de consulta y no pueden modificarse, borrarse ni reactivarse desde la app.
- El usuario `viewer` solo consulta. Las reglas verifican la identidad, el perfil, el rol y los datos escritos.
- Consulta de la caché de Firestore con indicador de datos locales. La última recepción del servidor se muestra con fecha y hora durante la sesión; no es un detector independiente de conectividad.
- Escrituras mediante transacciones que necesitan conexión y confirmación del servidor. La interfaz no confirma éxito antes de recibirla ni encola escrituras offline. El formulario conserva el identificador de creación para reintentar sin duplicar la cuenta mientras permanezca abierto.

## Modelo

Ruta: `households/shared/accounts/{accountId}`. Los identificadores son automáticos y las fechas se generan en el servidor.

| Campo | Tipo | Descripción |
| --- | --- | --- |
| `name` | string | Nombre visible |
| `bankId` | string | Identificador del banco del catálogo; obligatorio en cuentas nuevas |
| `currency` | string | Siempre `USD` |
| `initialBalanceCents` | int | Saldo inicial; inmutable en este módulo |
| `balanceCents` | int | Saldo actual; comienza igual al inicial |
| `archived` | bool | Inicialmente `false` |
| `createdAt` | timestamp | Fecha de creación |
| `updatedAt` | timestamp | Última modificación |
| `lastMovementId` | string opcional | Enlace interno a la última operación de saldo validada |
| `lastTransferId` | string opcional | Enlace interno a la última transferencia validada |
| `balanceOperation` | string opcional | Marcador exclusivo `movement:<id>` o `transfer:<id>` de la operación de saldo |

Los saldos admitidos por cuenta van de −999999999999 a 999999999999 centavos. La modificación directa del saldo está bloqueada: solo puede cambiar mediante la validación atómica de [movimientos](movimientos.md) o [transferencias](transferencias.md).

Las cuentas anteriores sin `bankId` continúan visibles como «Banco sin asignar». El administrador puede asignarlo al editar una cuenta activa. Una vez asignado, no puede cambiarse ni eliminarse; las cuentas archivadas permanecen inmutables. Los bancos originales conservan identificadores que coinciden con el nombre del archivo de su logo sin la extensión `.png`; los nuevos usan IDs automáticos del catálogo y un icono genérico.

El módulo separa modelos en `lib/domain/models/`, repositorios en `lib/data/repositories/` y ViewModel/vistas en `lib/ui/features/accounts/`. El repositorio recibe `DocumentStore`; `FirestoreService` encapsula el SDK y las transacciones. Ver [arquitectura](arquitectura.md).

## Verificación en dispositivo

1. Publicar las reglas como indica `configuracion-firebase.md`.
2. Con el administrador, abrir el formulario: el saldo debe estar vacío con `0.00` como hint. Elegir un banco y crear una cuenta con saldo `500.25`: debe mostrar su logo, nombre de banco y `$500.25` sin generar ingresos. Comprobar que no se puede guardar sin banco, sin saldo ni con coma decimal.
3. Abrir con el usuario de consulta: debe ver los mismos datos sin acciones de edición.
4. Cambiar el nombre con el administrador y comprobar que se sincroniza en el otro dispositivo.
5. Crear otra cuenta con saldo cero y archivarla: aparece en «Archivadas» y no admite cambios. Una cuenta con saldo distinto de cero no permite archivar.
6. Tras sincronizar, desconectar internet: permite consultar datos locales. Al detectarse la caché se deshabilitan acciones; una transacción iniciada antes de detectarlo tampoco se guarda offline.
7. Reconectar y comprobar la recuperación de la sincronización.

## Movimientos

El registro de ingresos y gastos, su edición/eliminación y el historial por cuenta ya están implementados con actualización atómica de saldos. Tocar una cuenta abre su historial; **Movimientos** de la barra inferior permite consultar el historial general o cambiar su filtro. Ver [movimientos](movimientos.md) y [navegación](navegacion-y-areas-seguras.md). Los [dashboards de Resumen](dashboard.md) permiten consultar ingresos y gastos por período y cuenta, incluidas cuentas archivadas en los reportes históricos.
