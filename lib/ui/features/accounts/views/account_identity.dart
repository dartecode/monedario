import 'package:flutter/material.dart';

import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/domain/models/account.dart';
import 'package:monedario/domain/models/bank.dart';

class BankLogo extends StatelessWidget {
  const BankLogo({super.key, required this.bank, this.size = 48});
  final Bank? bank;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size >= 32 ? 4 : 2),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
    ),
    child: bank?.logoAsset == null
        ? Icon(
            Icons.account_balance_outlined,
            size: size * 0.65,
            color: Theme.of(context).colorScheme.primary,
          )
        : Image.asset(
            bank!.logoAsset!,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
  );
}

/// Uses the shared catalog while retaining the identity of historical accounts.
class AccountIdentity extends StatelessWidget {
  const AccountIdentity({
    super.key,
    required this.account,
    this.size = 32,
    this.style,
    this.prefix = '',
  });
  final BankAccount account;
  final double size;
  final TextStyle? style;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final bank =
        CatalogScope.maybeOf(context)?.bank(account.bank) ?? account.bank;
    return Row(
      children: [
        BankLogo(bank: bank, size: size),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$prefix${account.name}',
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
