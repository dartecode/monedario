import 'package:flutter/widgets.dart';

import '../features/catalogs/view_models/catalogs_view_model.dart';

class CatalogScope extends InheritedNotifier<CatalogsViewModel> {
  const CatalogScope({
    super.key,
    required CatalogsViewModel model,
    required super.child,
  }) : super(notifier: model);
  static CatalogsViewModel? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CatalogScope>()?.notifier;
}
