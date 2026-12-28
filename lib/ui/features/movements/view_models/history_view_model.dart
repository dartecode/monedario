import 'package:flutter/foundation.dart';
import 'package:monedario/domain/models/movement_history.dart';
import 'package:monedario/ui/features/transfers/view_models/transfers_view_model.dart';

import 'movements_view_model.dart';

class HistoryViewModel extends ChangeNotifier {
  HistoryViewModel({
    required this._movements,
    required this._transfers,
    this._accountId,
  }) {
    _refresh();
    _movements.addListener(_onChanged);
    _transfers.addListener(_onChanged);
  }
  final MovementsViewModel _movements;
  final TransfersViewModel _transfers;
  String? _accountId;
  List<MovementDayGroup> _groups = const [];
  String? get accountId => _accountId;
  List<MovementDayGroup> get groups => _groups;

  void selectAccount(String? id) {
    if (_accountId == id) return;
    _accountId = id;
    _onChanged();
  }

  void _refresh() {
    _groups = MovementDayGroup.group(
      _movements.movements
          .where(
            (movement) =>
                _accountId == null || movement.accountId == _accountId,
          )
          .toList(),
      transfers: _transfers.transfers
          .where(
            (transfer) =>
                _accountId == null ||
                transfer.sourceId == _accountId ||
                transfer.destinationId == _accountId,
          )
          .toList(),
    );
  }

  void _onChanged() {
    _refresh();
    notifyListeners();
  }

  @override
  void dispose() {
    _movements.removeListener(_onChanged);
    _transfers.removeListener(_onChanged);
    super.dispose();
  }
}
