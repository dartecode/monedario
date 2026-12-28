import 'package:flutter/foundation.dart';

import 'package:monedario/domain/models/account.dart';
import 'package:monedario/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:monedario/ui/features/movements/view_models/movements_view_model.dart';
import 'package:monedario/domain/models/dashboard_report.dart';
import 'package:monedario/domain/models/income_trend.dart';
import 'package:monedario/domain/use_cases/calculate_income_trend.dart';

enum DashboardPeriod {
  month('Mes'),
  sixMonths('6 meses'),
  year('Año'),
  custom('Personalizado');

  const DashboardPeriod(this.label);
  final String label;
}

class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({
    required this.accountsModel,
    required this.movementsModel,
    DateTime? today,
    this._calculateIncomeTrend = const CalculateIncomeTrend(),
  }) : _anchor = today ?? DateTime.now() {
    _range = DashboardRange.month(_anchor);
    _updateSyncTime();
    _refresh(notify: false);
    accountsModel.addListener(_onDataChanged);
    movementsModel.addListener(_onDataChanged);
  }

  final AccountsViewModel accountsModel;
  final MovementsViewModel movementsModel;
  DateTime _anchor;
  DashboardPeriod _period = DashboardPeriod.month;
  String? _accountId;
  late DashboardRange _range;
  late DashboardReport _report;
  final CalculateIncomeTrend _calculateIncomeTrend;
  late IncomeTrendData _incomeTrend;
  DateTime? _lastServerUpdate;
  Object? _lastAccounts;
  Object? _lastMovements;
  bool _wasLocal = true;
  DashboardPeriod get period => _period;
  String? get accountId => _accountId;
  DashboardRange get range => _range;
  DashboardReport get report => _report;
  IncomeTrendData get incomeTrend => _incomeTrend;
  List<BankAccount> get accounts => accountsModel.accounts;
  BankAccount? get selectedAccount =>
      accounts.where((a) => a.id == _accountId).firstOrNull;
  bool get loading => accountsModel.loading || movementsModel.loading;
  bool get fromCache => accountsModel.fromCache || movementsModel.fromCache;
  DateTime? get lastServerUpdate => _lastServerUpdate;
  bool get canShowReport =>
      !movementsModel.loading &&
      (movementsModel.error == null || movementsModel.movements.isNotEmpty);
  int? get currentBalanceCents {
    if (accountsModel.loading ||
        (accountsModel.error != null && accounts.isEmpty)) {
      return null;
    }
    return _accountId == null
        ? accountsModel.totalCents
        : selectedAccount?.balanceCents;
  }

  void selectAccount(String? id) {
    _accountId = id;
    _refresh();
  }

  void selectPeriod(DashboardPeriod period) {
    _period = period;
    if (period != DashboardPeriod.custom) _range = _rangeFor(period, _anchor);
    _refresh();
  }

  void selectCustomRange(DateTime start, DateTime endInclusive) {
    if (start.year < 1900 || endInclusive.year > 2100) {
      throw ArgumentError('Fecha fuera del intervalo permitido.');
    }
    _range = DashboardRange.inclusive(start, endInclusive);
    _anchor = _range.endInclusive;
    _period = DashboardPeriod.custom;
    _refresh();
  }

  DashboardRange _rangeFor(DashboardPeriod period, DateTime anchor) =>
      switch (period) {
        DashboardPeriod.month => DashboardRange.month(anchor),
        DashboardPeriod.sixMonths => DashboardRange.sixMonths(anchor),
        DashboardPeriod.year => DashboardRange.year(anchor),
        DashboardPeriod.custom => _range,
      };

  bool canShift(int direction) {
    if (_period == DashboardPeriod.custom) return false;
    final next = _shiftedAnchor(direction);
    return next.year >= 1900 && next.year <= 2100;
  }

  DateTime _shiftedAnchor(int direction) => _period == DashboardPeriod.year
      ? DateTime(_anchor.year + direction, _anchor.month)
      : DateTime(_anchor.year, _anchor.month + direction);

  void shift(int direction) {
    if (!canShift(direction)) return;
    _anchor = _shiftedAnchor(direction);
    _range = _rangeFor(_period, _anchor);
    _refresh();
  }

  void _updateSyncTime() {
    final changed =
        !identical(_lastAccounts, accounts) ||
        !identical(_lastMovements, movementsModel.movements) ||
        _wasLocal != fromCache;
    if (changed &&
        !loading &&
        !fromCache &&
        accountsModel.error == null &&
        movementsModel.error == null) {
      _lastServerUpdate = DateTime.now();
    }
    _lastAccounts = accounts;
    _lastMovements = movementsModel.movements;
    _wasLocal = fromCache;
  }

  void _onDataChanged() {
    _updateSyncTime();
    _refresh();
  }

  void _refresh({bool notify = true}) {
    _report = DashboardReport.calculate(
      movements: movementsModel.movements,
      range: _range,
      accountId: _accountId,
    );
    _incomeTrend = _calculateIncomeTrend(
      movements: movementsModel.movements,
      range: _range,
      accountId: _accountId,
    );
    if (notify) notifyListeners();
  }

  @override
  void dispose() {
    accountsModel.removeListener(_onDataChanged);
    movementsModel.removeListener(_onDataChanged);
    super.dispose();
  }
}
