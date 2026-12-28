# Logo, iconos y pantalla de inicio

## Imagen original

`assets/images/app_logo.png` es el logo original de Monedario: PNG cuadrado de
512 × 512 con transparencia. Flutter lo utiliza en el arranque, el acceso y la
cabecera de Inicio.

## Recursos nativos

`tool/generate_branding.dart` prepara tres imágenes a partir del logo:

- `assets/branding/app_icon.png`: icono sobre fondo opaco `#FCFCFD`, con margen,
  para los iconos clásicos de Android y los tamaños de iOS.
- `assets/branding/app_icon_foreground.png`: capa transparente del icono adaptativo,
  con margen adicional para las máscaras del launcher de Android.
- `assets/branding/app_splash_android12.png`: logo centrado en el área segura
  de la pantalla de arranque de Android 12 o superior.

Los generadores utilizan `flutter_launcher_icons.yaml` y
`flutter_native_splash.yaml`. El fondo se mantiene claro también cuando el sistema
está en modo oscuro, acorde con el tema de la aplicación.

## Regenerar después de cambiar el logo

Desde la raíz del proyecto:

```sh
flutter pub get
dart run tool/generate_branding.dart
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

Los resultados de Android se guardan en `android/app/src/main/res/` y los de iOS
en `ios/Runner/Assets.xcassets/` y `ios/Runner/Base.lproj/LaunchScreen.storyboard`.

## Flujo de arranque

1. El sistema operativo muestra el splash nativo con el logo centrado.
2. Flutter muestra `AppSplashScreen` con el mismo fondo y logo mientras se
   inicializan Firebase y la sesión del usuario.
3. Al terminar, se abre el acceso o Inicio según la sesión autorizada.
4. Si Firebase falla, se muestra el error y **Reintentar** inicia un nuevo intento.

No hay esperas artificiales: la pantalla permanece mientras existe trabajo
de inicialización pendiente. El error es desplazable para mantener accesible el
reintento en horizontal o con texto ampliado.

## Verificación

```sh
flutter analyze
flutter test
flutter build apk --debug
```

Los cambios nativos de icono y splash requieren recompilar y reinstalar la app;
no se aplican mediante hot reload. La compilación y ejecución de iOS requieren
macOS con Xcode.
