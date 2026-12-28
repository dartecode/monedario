import 'package:flutter/material.dart';

/// Modal sheets protect top/side insets at route level, but not the bottom.
/// Keep system navigation outside the content and make keyboard-obscured
/// actions reachable by scrolling, using the device's actual insets.
class SafeSheetBody extends StatelessWidget {
  const SafeSheetBody({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: padding.copyWith(
        bottom: padding.bottom + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: child,
    ),
  );
}
