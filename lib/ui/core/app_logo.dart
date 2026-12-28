import 'package:flutter/material.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 128});
  static const assetPath = 'assets/images/app_logo.png';
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    assetPath,
    width: size,
    height: size,
    fit: BoxFit.contain,
    semanticLabel: 'Logo de Monedario',
  );
}
