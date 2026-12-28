import 'bank.dart';

/// USD values are stored as integer cents, never as floating point numbers.
abstract final class Usd {
  static const maxCents = 999999999999;

  static int? parse(String text) {
    final value = text.trim();
    if (!RegExp(r'^-?\d{1,10}(\.\d{1,2})?$').hasMatch(value)) {
      return null;
    }
    final parts = value.replaceFirst('-', '').split('.');
    final cents =
        int.parse(parts[0]) * 100 +
        (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
    final signed = value.startsWith('-') ? -cents : cents;
    return signed.abs() <= maxCents ? signed : null;
  }

  static String format(int cents) {
    final absolute = cents.abs();
    return '${cents < 0 ? '-' : ''}\$${absolute ~/ 100}.'
        '${(absolute % 100).toString().padLeft(2, '0')}';
  }
}

class BankAccount {
  const BankAccount({
    required this.id,
    required this.name,
    required this.initialBalanceCents,
    required this.balanceCents,
    required this.archived,
    this.bank,
  });

  final String id;
  final String name;
  final int initialBalanceCents;
  final int balanceCents;
  final bool archived;
  final Bank? bank;
}

class AccountsSnapshot {
  AccountsSnapshot({
    required List<BankAccount> accounts,
    required this.fromCache,
  }) : accounts = List.unmodifiable(accounts);

  final List<BankAccount> accounts;
  final bool fromCache;
}
