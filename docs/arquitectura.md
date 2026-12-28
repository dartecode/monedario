# Arquitectura de Monedario

## Estructura

```text
lib/
├── data/
│   ├── models/           # Registros y adaptación de datos externos
│   ├── repositories/     # Contratos e implementaciones de repositorios
│   └── services/         # Firebase Auth, Google Sign-In y Firestore
├── domain/
│   ├── models/           # Entidades, resultados y reglas financieras
│   └── use_cases/        # Cálculos que requieren procesamiento específico
├── ui/
│   ├── core/             # Tema, CatalogScope y componentes compartidos
│   └── features/
│       └── <feature>/
│           ├── view_models/
│           └── views/
├── app_dependencies.dart
├── bootstrap_dependencies.dart
├── app.dart
└── main.dart
```

## Responsabilidades

- **Vistas:** componen widgets, formularios, gráficos y rutas. Escuchan los
  ViewModels mediante `ListenableBuilder` y ejecutan sus comandos.
- **ViewModels:** administran carga, errores, selección, permisos y operaciones.
  Su estado se consulta mediante getters de solo lectura; las colecciones
  expuestas son inmutables. `AuthViewModel` publica un `AuthState` inmutable.
- **Dominio:** contiene entidades con campos finales, rangos, distribución de
  importes y reglas de saldos. No importa Flutter ni los SDK de Firebase.
  `CalculateIncomeTrend` agrupa ingresos por fecha y calcula su acumulado;
  el widget transforma esos resultados únicamente en coordenadas gráficas.
- **Repositorios:** convierten registros en modelos de dominio y conservan las
  reglas de negocio y consistencia al guardar. Combinan valores predeterminados
  y catálogos guardados e identifican los datos recibidos desde caché.
- **Servicios:** encapsulan los SDK externos. `FirestoreService` implementa
  `DocumentStore`, convierte fechas y marcas de tiempo y adapta las transacciones.
  `FirebaseAuthService` encapsula Firebase Authentication y Google Sign-In.
  Los errores de plataforma se traducen a `DataFailure`.

El historial agrupa y filtra los movimientos y las transferencias en
`HistoryViewModel`, apoyándose en `MovementDayGroup` del dominio. La vista recibe
los grupos calculados.

## Inyección y ciclo de vida

`main.dart` inicializa Firebase y llama a `createFirebaseDependencies()` una vez
por arranque correcto. La factoría crea el servicio de Firestore compartido,
los repositorios y el servicio de autenticación. `AppDependencies` contiene sus
contratos y se pasa por constructor.

`MonedarioApp` crea y libera `AuthViewModel`. La vista de acceso recibe ese
ViewModel; no consulta Firebase. Al autorizar una sesión, la pantalla principal
recibe los repositorios y mantiene sus ViewModels durante la sesión. Al cambiar
de usuario o rol se crea una nueva sesión y se liberan las suscripciones anteriores.

La inyección es explícita mediante constructores; no hay búsquedas de singletons
de Firebase en widgets. Los SDK se instancian en el arranque de la aplicación.

## Transacciones y consulta local

`DocumentStore.runTransaction` conserva las transacciones de servidor de
Firestore: las lecturas preceden a las escrituras y los saldos y operaciones se
confirman juntos. No se convierten las operaciones financieras en escrituras
offline ni en actualizaciones independientes.

Los pagos globales se confirman y anulan en `FirebaseCardPaymentsRepository`
mediante transacciones de Firestore ejecutadas desde el cliente. La transacción
recalcula todas las cuotas pendientes del período con lecturas previas y las
reglas impiden las escrituras equivalentes desde cualquier otro cliente.
`MovementsRepository` integra la distribución de pagos confirmados
como gastos de consulta, sin duplicar el encabezado ni guardar otro débito bancario.

Los repositorios conservan las rutas, los campos, los marcadores de saldo y los
identificadores idempotentes existentes. La reorganización no requiere migrar
documentos ni cambiar las reglas de Firestore. Las instantáneas siguen incluyendo
la procedencia de caché para mantener las restricciones de escritura de la UI.

## Verificación

```sh
dart format lib test
flutter analyze
flutter test
```

- Las pruebas existentes cubren formularios, navegación, sincronización,
  permisos, centavos e historial.
- `repositories_test.dart` prueba las implementaciones reales de repositorio
  contra `MemoryDocumentStore`, que conserva escrituras hasta el commit,
  exige lecturas antes de escrituras y permite simular fallos y reintentos.
- `auth_view_model_test.dart` comprueba autorización, caché, cambio de identidad,
  cierre de sesión, errores, reintentos y bloqueo de comandos duplicados.
- `dashboard_test.dart` verifica también el acumulado de ingresos y sus filtros.
- `architecture_test.dart` evita dependencias de Flutter/Firebase en el dominio
  y acceso directo a los SDK desde la UI o los repositorios.

Las pruebas del almacén en memoria verifican el comportamiento del repositorio;
las reglas de autorización y la integración de los SDK se comprueban con
Firebase o sus emuladores siguiendo la documentación de configuración.
