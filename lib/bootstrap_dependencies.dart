import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'app_dependencies.dart';
import 'data/repositories/accounts_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/catalogs_repository.dart';
import 'data/repositories/movements_repository.dart';
import 'data/repositories/recurring_repository.dart';
import 'data/repositories/transfers_repository.dart';
import 'data/repositories/credit_cards_repository.dart';
import 'data/repositories/card_purchases_repository.dart';
import 'data/repositories/card_payments_repository.dart';
import 'data/services/auth_service.dart';
import 'data/services/firestore_service.dart';

AppDependencies createFirebaseDependencies() {
  final store = FirestoreService(FirebaseFirestore.instance);
  return AppDependencies(
    auth: FirebaseAuthRepository(
      auth: FirebaseAuthService(
        auth: FirebaseAuth.instance,
        google: GoogleSignIn.instance,
      ),
      store: store,
    ),
    accounts: FirestoreAccountsRepository(store),
    catalogs: FirestoreCatalogsRepository(store),
    recurring: RecurringRepository(store),
    movements: FirestoreMovementsRepository(store),
    transfers: FirestoreTransfersRepository(store),
    creditCards: FirestoreCreditCardsRepository(store),
    cardPurchases: FirestoreCardPurchasesRepository(store),
    cardPayments: FirebaseCardPaymentsRepository(store),
  );
}
