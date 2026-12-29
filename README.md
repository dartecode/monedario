# Monedario

Aplicación Flutter para administrar las finanzas compartidas del hogar en USD.
Utiliza Firebase Authentication y Cloud Firestore, con acceso de administrador y
solo consulta, sincronización en vivo y consulta local.

## Desarrollo

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

La configuración de las cuentas autorizadas y las reglas del backend se describen
en [Configuración de Firebase](docs/configuracion-firebase.md).

## Web y Firebase Hosting

Desde la raíz del proyecto, con Flutter, Node.js y Firebase CLI en el PATH,
inicia sesión con una cuenta que tenga acceso a `monedario-8110e`.

```sh
firebase login
node tool/web.mjs run
```

El script consulta las apps web del proyecto. Si todavía no existe ninguna,
registra **Monedario Web**. Si hay varias, ejecuta `firebase apps:list WEB`
y define `FIREBASE_WEB_APP_ID` con el ID elegido. El script pasa la
configuración a Flutter al compilar. Usa `node tool/web.mjs build` para
generar `build/web` sin publicar.

Para probar el acceso con Google, verifica en Firebase Authentication que
Google esté habilitado y que los dominios autorizados incluyan el dominio
de Hosting y, para desarrollo local, `localhost`. Permite las ventanas
emergentes en el navegador. Comprueba el acceso, la recarga de la página
y el cierre de sesión con las cuentas ya configuradas.

Para compilar y publicar únicamente Hosting, ejecuta

```sh
node tool/web.mjs deploy
```

La CLI mostrará la URL del sitio. La publicación usa el sitio predeterminado
del proyecto y conserva las reglas de Firestore. La lista local de acceso
usa SHA-256 del correo exacto en UTF-8 para evitar incluir las direcciones
en texto plano en el JavaScript. Firestore sigue controlando los permisos.

## Código

- `lib/domain/`: modelos inmutables y cálculos financieros independientes de Flutter.
- `lib/data/`: adaptación de datos, repositorios y servicios de Firebase.
- `lib/ui/`: componentes compartidos y funcionalidades con vistas y ViewModels.
- `lib/bootstrap_dependencies.dart`: creación de los servicios y repositorios.
- `firestore.rules`: reglas de seguridad, incluida la validación de pagos de tarjetas.

Consultar [Arquitectura](docs/arquitectura.md) para las responsabilidades,
la inyección de dependencias y la estrategia de pruebas.

El logo y los iconos nativos se regeneran siguiendo [Logo y splash](docs/logo-y-splash.md).

## Alcance

Implementados: acceso con Google, cuentas bancarias, ingresos/gastos,
transferencias, catálogos, dashboards, perfil,
[configuración de tarjetas de crédito](docs/tarjetas-de-credito.md) y
[compras con tarjeta y cuotas](docs/compras-con-tarjeta.md), con edición,
eliminación e incorporación de compras anteriores, y
[pagos globales de tarjetas](docs/pagos-de-tarjetas.md), con anulación y gastos por categoría.

Desde Inicio se gestionan los [gastos recurrentes](docs/gastos-recurrentes.md) y sus avisos locales.
Los requisitos están en [Requisitos de Monedario](docs/requisitos.md).
