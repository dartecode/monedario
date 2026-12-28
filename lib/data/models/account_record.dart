import '../../domain/models/account.dart';
import '../../domain/models/bank.dart';

abstract final class AccountRecord {
  static BankAccount decode(String id, Map<String, dynamic> data) =>
      BankAccount(
        id: id,
        name: data['name'] as String,
        initialBalanceCents: data['initialBalanceCents'] as int,
        balanceCents: data['balanceCents'] as int,
        archived: data['archived'] as bool,
        bank: Bank.fromId(data['bankId']),
      );
}
