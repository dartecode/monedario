# Configuración del acceso a Monedario

## Estado implementado

- Arranque con Firebase y reintento si falla la inicialización.
- Ingreso con Google, persistencia de sesión de Firebase y cierre de sesión.
- Verificación de un perfil de autorización en `users/{uid}`.
- Roles: `darteto@gmail.com` es `admin`; `feergomeez28@gmail.com` es `viewer`.
- Pantallas de cuenta no autorizada, autorización pendiente y cuentas bancarias con rol.
- Reglas de Firestore que impiden modificar roles desde la aplicación.
- Configuración del esquema de retorno de Google para iOS.

La pantalla inicial muestra el [dashboard del hogar](dashboard.md), con ingresos/gastos por período y cuenta. La barra inferior da acceso a [cuentas bancarias](cuentas-bancarias.md), movimientos y catálogos según el rol. Ver [navegación y áreas seguras](navegacion-y-areas-seguras.md).
Desde allí se accede al [historial y registro de ingresos y gastos](movimientos.md).
El menú `+` también permite registrar [transferencias entre cuentas propias](transferencias.md), con actualización conjunta de los saldos.
El administrador también dispone de [catálogos de bancos y categorías con emojis](catalogos.md). Tras publicar las reglas actualizadas, los elementos originales se inicializan automáticamente al sincronizar con el administrador sin sobrescribir personalizaciones.
Los [pagos de tarjetas](pagos-de-tarjetas.md) requieren publicar también las funciones
`confirmPayment` y `cancelPayment` del codebase `payments`, en `us-central1`.
Las reglas por sí solas habilitan la consulta, pero no la confirmación ni la anulación.

## 1. Publicar las reglas

Desde la raíz del proyecto:

```bash
firebase deploy --only firestore:rules --project monedario-8110e
```

Alternativamente, copiar `firestore.rules` en Firebase Console → Firestore Database → Reglas y publicar.

Este paso requiere acceso administrativo al proyecto. No se ejecuta automáticamente al iniciar Flutter. Las reglas permiten consultar datos compartidos a miembros autorizados y administrar cuentas bancarias, movimientos, transferencias y catálogos al administrador. Validan los esquemas y la actualización atómica de saldos. Las escrituras de los demás módulos siguen bloqueadas. Publicar las reglas actualizadas es necesario para guardar con esta versión de la aplicación.

## 2. Ejecutar en Android

El identificador Android es `com.darteto.monedario`. Debe coincidir en `android/app/build.gradle.kts`, el cliente de `google-services.json` y la aplicación seleccionada por FlutterFire. La app de Firebase Android correspondiente tiene ID `1:33943153813:android:49736d1e0d1bcc6c98ff9c`.

La huella SHA-1 del certificado debug local está registrada en ese cliente. No seleccionar el antiguo cliente `com.example.monedario` al reconfigurar Android. El identificador de iOS sigue siendo independiente (`com.example.monedario`).

Con un dispositivo o emulador Android con Google Play Services:

```bash
flutter run
```

Ingresar una vez con cada cuenta. Firebase Authentication registra su UID; la aplicación mostrará acceso pendiente mientras falte su perfil. Una tercera cuenta puede autenticarse en Google, pero no obtiene autorización para leer los datos.

## 3. Crear los perfiles manualmente

En Firebase Console → Authentication → Usuarios, copiar el UID de cada cuenta. También se muestra en la pantalla de acceso pendiente.

En Firestore Database → Datos, crear la colección `users`. Crear estos documentos, usando el UID real como identificador, no el correo:

### Documento `users/<UID de darteto@gmail.com>`

| Campo | Tipo | Valor |
| --- | --- | --- |
| email | string | darteto@gmail.com |
| role | string | admin |
| active | boolean | true |

### Documento `users/<UID de feergomeez28@gmail.com>`

| Campo | Tipo | Valor |
| --- | --- | --- |
| email | string | feergomeez28@gmail.com |
| role | string | viewer |
| active | boolean | true |

El campo `active` es booleano, no el texto `"true"`. La aplicación escucha los documentos y actualizará la pantalla al recibir el perfil válido. Para revocar acceso, cambiar `active` a `false` desde la consola.

## 4. Verificación manual

1. Cancelar el selector Google: vuelve al ingreso sin mostrar un fallo.
2. Entrar con cada cuenta antes de crear su documento: muestra acceso pendiente, sin datos financieros.
3. Crear los perfiles: cada cuenta ve su rol correcto.
4. Cerrar y abrir la aplicación: se recupera la sesión.
5. Cerrar sesión y cambiar de cuenta: no se conserva en pantalla el rol anterior.
6. Entrar con otra cuenta: muestra cuenta no autorizada.
7. Cambiar `active` a `false`: deja de mostrar la bienvenida autorizada al recibir la actualización.
8. Comprobar con el simulador de reglas de Firebase que ningún usuario puede modificar `users/{uid}` y que una tercera cuenta no puede consultar los datos compartidos.

La autorización guardada localmente puede mostrarse sin conexión; no concede acceso remoto ni permite eludir las reglas del servidor. La pantalla indica cuando utiliza el perfil almacenado en caché.

## Comprobaciones automatizadas

```bash
flutter analyze
flutter test
flutter build apk --debug
firebase emulators:exec --only firestore --project demo-monedario "node --test test/firestore_rules_test.mjs"
```

Las pruebas de reglas usan un proyecto de demostración y el emulador local, nunca la base de producción. Requieren Firebase CLI, Node.js y una versión de Java compatible con el emulador. Comprueban lectura de miembros autorizados, perfiles pendientes, cuentas ajenas, correos no verificados, roles inválidos, revocación y bloqueo de cambios de roles. Las pruebas Dart validan la política de autorización de la interfaz.

El ingreso real con Google y la cancelación de su selector requieren verificación en un dispositivo o emulador compatible.

## iOS

En macOS con Xcode, verificar el bundle ID `com.example.monedario` contra el registrado en Firebase y ejecutar la app. `Info.plist` incluye el client ID de iOS y su URL scheme de retorno. Si cambia la aplicación registrada o el client ID, actualizar estos valores junto con `firebase_options.dart`.

La compilación y el acceso real de iOS deben verificarse en macOS; no se pueden validar desde Linux.
