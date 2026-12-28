import 'package:flutter/material.dart';

import 'app_dependencies.dart';
import 'ui/features/auth/views/auth_gate.dart';
import 'ui/features/auth/view_models/auth_view_model.dart';
import 'ui/core/theme.dart';

export 'ui/core/theme.dart';

class MonedarioApp extends StatefulWidget {
  const MonedarioApp({super.key, required this.dependencies});
  final AppDependencies dependencies;

  @override
  State<MonedarioApp> createState() => _MonedarioAppState();
}

class _MonedarioAppState extends State<MonedarioApp> {
  late final _auth = AuthViewModel(repository: widget.dependencies.auth);

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Monedario',
      debugShowCheckedModeBanner: false,
      theme: monedarioTheme,
      home: AuthGate(model: _auth, dependencies: widget.dependencies),
    );
  }
}
