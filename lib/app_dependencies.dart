import 'data/repositories/accounts_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/catalogs_repository.dart';
import 'data/repositories/movements_repository.dart';
import 'data/repositories/recurring_repository.dart';
import 'data/repositories/transfers_repository.dart';
import 'data/repositories/credit_cards_repository.dart';
import 'data/repositories/card_purchases_repository.dart';
import 'data/repositories/card_payments_repository.dart';

/// Application composition root. Views receive dependencies via constructors.
class AppDependencies {
  const AppDependencies({
    required this.auth,
    required this.accounts,
    required this.catalogs,
    required this.movements,
    this.recurring,
    required this.transfers,
    required this.creditCards,
    required this.cardPurchases,
    required this.cardPayments,
  });
  final AuthRepository auth;
  final AccountsRepository accounts;
  final CatalogsRepository catalogs;
  final RecurringRepository? recurring;
  final MovementsRepository movements;
  final TransfersRepository transfers;
  final CreditCardsRepository creditCards;
  final CardPurchasesRepository cardPurchases;
  final CardPaymentsRepository cardPayments;
}
