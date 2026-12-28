import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'app_dependencies.dart';
import 'bootstrap_dependencies.dart';
import 'firebase_options.dart';
import 'ui/core/app_splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FirebaseBootstrap());
}

class FirebaseBootstrap extends StatefulWidget {
  const FirebaseBootstrap({super.key, this.initialize});
  final Future<AppDependencies> Function()? initialize;

  @override
  State<FirebaseBootstrap> createState() => _FirebaseBootstrapState();
}

class _FirebaseBootstrapState extends State<FirebaseBootstrap> {
  late Future<AppDependencies> _initialization;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  void _initialize() {
    _initialization = Future<AppDependencies>.sync(
      widget.initialize ?? _initializeFirebase,
    );
  }

  Future<AppDependencies> _initializeFirebase() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    return createFirebaseDependencies();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppDependencies>(
      future: _initialization,
      builder: (context, snapshot) {
        if (snapshot.hasData) return MonedarioApp(dependencies: snapshot.data!);
        return MaterialApp(
          title: 'Monedario',
          debugShowCheckedModeBanner: false,
          theme: monedarioTheme,
          home: AppSplashScreen(
            error:
                snapshot.connectionState == ConnectionState.done &&
                    snapshot.hasError
                ? 'No se pudo conectar con Firebase.'
                : null,
            onRetry: () => setState(_initialize),
          ),
        );
      },
    );
  }
}
