import 'package:flutter/material.dart';

import 'package:monedario/ui/features/dues/views/dues_screen.dart';
import 'package:monedario/ui/features/dues/view_models/dues_view_model.dart';

import 'package:monedario/data/repositories/recurring_repository.dart';
import 'package:monedario/ui/features/recurring/view_models/recurring_view_model.dart';
import 'package:monedario/ui/features/recurring/views/recurring_screen.dart';

import 'package:monedario/ui/core/safe_sheet.dart';
import 'package:monedario/ui/core/catalog_scope.dart';
import 'package:monedario/ui/core/finance_widgets.dart';
import 'package:monedario/ui/core/user_avatar.dart';
import 'package:monedario/ui/core/app_logo.dart';
import 'package:monedario/domain/models/access_policy.dart';
import 'package:monedario/ui/features/auth/views/profile_screen.dart';
import 'package:monedario/data/repositories/catalogs_repository.dart';
import 'package:monedario/ui/features/catalogs/views/catalogs_screen.dart';
import 'package:monedario/ui/features/catalogs/view_models/catalogs_view_model.dart';
import 'package:monedario/ui/features/dashboard/views/dashboard_screen.dart';
import 'package:monedario/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:monedario/ui/features/home/views/home_screen.dart';
import 'package:monedario/ui/features/movements/views/movement_form.dart';
import 'package:monedario/data/repositories/movements_repository.dart';
import 'package:monedario/ui/features/movements/views/movements_screen.dart';
import 'package:monedario/ui/features/movements/view_models/movements_view_model.dart';
import 'package:monedario/ui/features/transfers/views/transfer_form.dart';
import 'package:monedario/data/repositories/transfers_repository.dart';
import 'package:monedario/ui/features/transfers/view_models/transfers_view_model.dart';
import 'package:monedario/domain/models/account.dart';

import 'account_identity.dart';

import 'package:monedario/data/repositories/accounts_repository.dart';

import '../view_models/accounts_view_model.dart';

import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/data/repositories/credit_cards_repository.dart';
import 'package:monedario/data/repositories/card_purchases_repository.dart';
import 'package:monedario/data/repositories/card_payments_repository.dart';
import 'package:monedario/ui/features/credit_cards/view_models/credit_cards_view_model.dart';
import 'package:monedario/ui/features/credit_cards/views/credit_cards_screen.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({
    super.key,
    required this.role,
    required this.profileFromCache,
    required this.onSignOut,
    this.displayName,
    this.email,
    this.photoUrl,
    this.sessionError,
    required this.accountsRepository,
    required this.catalogsRepository,
    required this.movementsRepository,
    this.recurringRepository,
    required this.transfersRepository,
    required this.creditCardsRepository,
    required this.cardPurchasesRepository,
    required this.cardPaymentsRepository,
  });

  final UserRole role;
  final bool profileFromCache;
  final VoidCallback? onSignOut;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final String? sessionError;
  final AccountsRepository accountsRepository;
  final CatalogsRepository catalogsRepository;
  final RecurringRepository? recurringRepository;
  final MovementsRepository movementsRepository;
  final TransfersRepository transfersRepository;
  final CreditCardsRepository creditCardsRepository;
  final CardPurchasesRepository cardPurchasesRepository;
  final CardPaymentsRepository cardPaymentsRepository;

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  late final _model = AccountsViewModel(
    repository: widget.accountsRepository,
    role: widget.role,
  );

  bool get _canWrite => _model.canWrite && !widget.profileFromCache;
  late final _catalogs = CatalogsViewModel(
    repository: widget.catalogsRepository,
    role: widget.role,
  );
  late final _movements = MovementsViewModel(
    repository: widget.movementsRepository,
    role: widget.role,
  );
  bool get _canRegister =>
      _canWrite &&
      _movements.canWrite &&
      !_catalogs.fromCache &&
      _catalogs.error == null;
  late final _transfers = TransfersViewModel(
    repository: widget.transfersRepository,
    role: widget.role,
  );
  bool get _canTransfer => _canWrite && _transfers.canWrite;
  late final _creditCards = CreditCardsViewModel(
    repository: widget.creditCardsRepository,
    purchasesRepository: widget.cardPurchasesRepository,
    paymentsRepository: widget.cardPaymentsRepository,
    accountsRepository: widget.accountsRepository,
    role: widget.role,
    profileFromCache: widget.profileFromCache,
  );
  late final _dashboard = DashboardViewModel(
    accountsModel: _model,
    movementsModel: _movements,
  );
  late final _recurring = widget.recurringRepository == null
      ? null
      : RecurringViewModel(
          widget.recurringRepository!,
          _movements,
          _creditCards,
          () => _canRegister,
        );
  bool _showDues = false;
  bool _showRecurring = false;
  int _section = 0;
  bool _showCreditCards = false;
  int _filterRequest = 0;
  String? _movementAccountId;

  void _openMovements([String? accountId]) => setState(() {
    _movementAccountId = accountId;
    _filterRequest++;
    _section = 2;
  });

  @override
  void didUpdateWidget(covariant AccountsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.profileFromCache != oldWidget.profileFromCache) {
      _creditCards.updateProfileCache(widget.profileFromCache);
    }
  }

  @override
  void dispose() {
    _recurring?.dispose();
    _dashboard.dispose();
    _model.dispose();
    _catalogs.dispose();
    _movements.dispose();
    _transfers.dispose();
    _creditCards.dispose();
    super.dispose();
  }

  Future<void> _edit([BankAccount? account]) async {
    final success = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CatalogScope(
        model: _catalogs,
        child: AccountForm(model: _model, account: account),
      ),
    );
    if (success == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            account == null ? 'Cuenta creada.' : 'Nombre actualizado.',
          ),
        ),
      );
    }
  }

  Future<void> _archive(BankAccount account) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Archivar cuenta?'),
        content: Text(
          'Ya no podrás registrar operaciones en ${account.name}. '
          'Podrás consultar el historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final error = await _model.archive(account.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error ?? 'Cuenta archivada.')));
  }

  Future<void> _registerMenu() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeSheetBody(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.add_card_outlined),
              title: const Text('Nuevo movimiento'),
              subtitle: const Text('Registrar un ingreso o gasto'),
              enabled: _canRegister,
              onTap: () => Navigator.pop(context, 'movement'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Nueva transferencia'),
              subtitle: const Text('Mover dinero entre tus cuentas'),
              enabled: _canTransfer,
              onTap: () => Navigator.pop(context, 'transfer'),
            ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    if (selected == 'transfer') {
      if (!_canTransfer) return;
      if (_model.active.length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Necesitas al menos dos cuentas activas para transferir.',
            ),
          ),
        );
        return;
      }
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => TransferForm(
          model: _transfers,
          accounts: _model.accounts,
          canWrite: () => _canTransfer,
        ),
      );
      if (saved == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Transferencia registrada y saldos actualizados.'),
          ),
        );
      }
      return;
    }
    if (!_canRegister) return;
    if (_model.active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero agrega una cuenta bancaria.')),
      );
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CatalogScope(
        model: _catalogs,
        child: MovementForm(
          model: _movements,
          accounts: _model.accounts,
          canWrite: () => _canRegister,
        ),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Movimiento registrado y saldo actualizado.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => CatalogScope(
    model: _catalogs,
    child: ListenableBuilder(
      listenable: Listenable.merge([
        _model,
        _catalogs,
        _movements,
        _transfers,
        _creditCards,
        ?_recurring,
      ]),
      builder: (context, _) {
        final recurring = _recurring;
        final dues = recurring == null ? null : DuesViewModel(recurring);
        if ((_showRecurring || _showDues) && recurring != null) {
          void back() => setState(() {
            _showRecurring = false;
            _showDues = false;
          });
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) back();
            },
            child: _showDues
                ? DuesScreen(vm: dues!, accounts: _model, onBack: back)
                : RecurringScreen(
                    model: recurring,
                    accounts: _model,
                    onBack: back,
                  ),
          );
        }
        final titles = [
          'Monedario',
          _showCreditCards ? 'Tarjetas y créditos' : 'Cuentas bancarias',
          'Movimientos',
          'Resumen',
          if (widget.role == UserRole.admin) 'Administración',
          'Mi perfil',
        ];
        final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
        return PopScope(
          canPop: _section == 0,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && _section != 0) {
              setState(() {
                if (_section == 1 && _showCreditCards) {
                  _showCreditCards = false;
                } else {
                  _section = 0;
                }
              });
            }
          },
          child: Scaffold(
            appBar: AppBar(
              leading: _section == 1 && _showCreditCards
                  ? BackButton(
                      onPressed: () => setState(() => _showCreditCards = false),
                    )
                  : null,
              title: _section == 0
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AppLogo(size: 32),
                        const SizedBox(width: 8),
                        Text(titles[_section]),
                      ],
                    )
                  : Text(titles[_section]),
            ),
            floatingActionButton:
                !keyboardVisible &&
                    _section <= 3 &&
                    !(_section == 1 && _showCreditCards) &&
                    (_canRegister || _canTransfer)
                ? FloatingActionButton(
                    onPressed: _registerMenu,
                    tooltip: 'Registrar',
                    child: const Icon(Icons.add_rounded, size: 28),
                  )
                : null,
            bottomNavigationBar: keyboardVisible
                ? null
                : NavigationBar(
                    height: widget.role == UserRole.admin ? 96 : null,
                    selectedIndex: _section,
                    onDestinationSelected: (index) =>
                        setState(() => _section = index),
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home),
                        label: 'Inicio',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.account_balance_wallet_outlined),
                        selectedIcon: Icon(Icons.account_balance_wallet),
                        label: 'Cuentas',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.receipt_long_outlined),
                        selectedIcon: Icon(Icons.receipt_long),
                        label: 'Movimientos',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.pie_chart_outline_rounded),
                        selectedIcon: Icon(Icons.pie_chart_rounded),
                        label: 'Resumen',
                      ),
                      if (widget.role == UserRole.admin)
                        const NavigationDestination(
                          icon: Icon(Icons.category_outlined),
                          selectedIcon: Icon(Icons.category),
                          label: 'Catálogos',
                          tooltip: 'Administración',
                        ),
                      NavigationDestination(
                        icon: UserAvatar(
                          size: 24,
                          photoUrl: widget.photoUrl,
                          displayName: widget.displayName,
                        ),
                        selectedIcon: UserAvatar(
                          size: 24,
                          photoUrl: widget.photoUrl,
                          displayName: widget.displayName,
                        ),
                        label: 'Mi perfil',
                      ),
                    ],
                  ),
            body: SafeArea(
              top: false,
              child: IndexedStack(
                index: _section,
                children: [
                  HomeScreen(
                    onOpenRecurring: recurring == null
                        ? null
                        : () => setState(() => _showRecurring = true),
                    dues: dues,
                    onOpenDues: () => setState(() => _showDues = true),
                    model: _model,
                    profileFromCache: widget.profileFromCache,
                    sessionError: widget.sessionError,
                    onOpenAccounts: () => setState(() {
                      _showCreditCards = false;
                      _section = 1;
                    }),
                    onOpenMovements: () => _openMovements(),
                    onOpenSummary: () => setState(() => _section = 3),
                  ),
                  _showCreditCards
                      ? CreditCardsScreen(
                          model: _creditCards,
                          embedded: true,
                          reminderSettings: recurring == null
                              ? null
                              : ReminderSettings(model: recurring),
                        )
                      : _accountsContent(context),
                  MovementsScreen(
                    embedded: true,
                    model: _movements,
                    transfersModel: _transfers,
                    accounts: _model.accounts,
                    role: widget.role,
                    canManageAccounts: _canWrite,
                    initialAccountId: _movementAccountId,
                    filterRequest: _filterRequest,
                    onBack: () => setState(() => _section = 0),
                  ),
                  DashboardScreen(
                    model: _dashboard,
                    role: widget.role,
                    profileFromCache: widget.profileFromCache,
                    sessionError: widget.sessionError,
                    transferError: _transfers.error,
                    onRetryTransfers: _transfers.retry,
                  ),
                  if (widget.role == UserRole.admin)
                    CatalogsScreen(
                      embedded: true,
                      model: _catalogs,
                      canManage: () => _canWrite,
                      onBack: () => setState(() => _section = 0),
                    ),
                  ProfileScreen(
                    role: widget.role,
                    displayName: widget.displayName,
                    email: widget.email,
                    photoUrl: widget.photoUrl,
                    onSignOut: widget.onSignOut,
                    sessionError: widget.sessionError,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _accountsContent(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            key: const PageStorageKey('accounts'),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 104),
            children: [
              const PageHeading(title: 'Tus cuentas'),
              const SizedBox(height: 24),
              Card.filled(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Saldo total del hogar',
                              style: theme.textTheme.titleMedium,
                            ),
                            Text(
                              '${_model.active.length} ${_model.active.length == 1 ? 'cuenta activa' : 'cuentas activas'} · USD',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                        Text(
                          _model.loading ||
                                  (_model.error != null &&
                                      _model.accounts.isEmpty)
                              ? '—'
                              : Usd.format(_model.totalCents),
                          style: theme.textTheme.titleLarge,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_transfers.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _transfers.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                TextButton(
                  onPressed: _transfers.retry,
                  child: const Text('Reintentar transferencias'),
                ),
              ],
              if (_catalogs.error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _catalogs.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                TextButton(
                  onPressed: _catalogs.retry,
                  child: const Text('Reintentar catálogos'),
                ),
              ],
              if (widget.sessionError != null) ...[
                const SizedBox(height: 8),
                Text(
                  widget.sessionError!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              if (widget.role == UserRole.viewer) ...[
                const SizedBox(height: 8),
                const Text(
                  'Solo el administrador puede modificar las cuentas.',
                ),
              ],
              const SizedBox(height: 32),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cuentas bancarias',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  if (_canWrite)
                    TextButton.icon(
                      onPressed: () => _edit(),
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (_model.loading)
                const Center(child: CircularProgressIndicator()),
              if (_model.error != null) ...[
                Text(
                  _model.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
                TextButton(
                  onPressed: _model.retry,
                  child: const Text('Reintentar'),
                ),
              ],
              if (!_model.loading &&
                  _model.error == null &&
                  _model.active.isEmpty)
                AppEmptyState(
                  icon: Icons.account_balance_outlined,
                  title: 'No hay cuentas activas',
                  message: widget.role == UserRole.admin
                      ? 'Elige un banco e indica el saldo inicial. Ese saldo no cuenta como ingreso.'
                      : 'El administrador puede agregar una cuenta.',
                ),
              for (final account in _model.active) _accountCard(account),
              if (_model.archived.isNotEmpty) ...[
                const SizedBox(height: 24),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('Archivadas (${_model.archived.length})'),
                  children: [
                    for (final account in _model.archived)
                      _accountCard(account),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              Card.filled(
                child: ListTile(
                  leading: const IconBadge(icon: Icons.credit_card_rounded),
                  title: const Text('Tarjetas y créditos'),
                  subtitle: const Text(
                    'Tarjetas de crédito y créditos de almacén',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => setState(() => _showCreditCards = true),
                ),
              ),
              if (_model.busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountCard(BankAccount account) => Card.filled(
    margin: const EdgeInsets.only(bottom: 12),
    child: InkWell(
      borderRadius: BorderRadius.circular(28),
      onTap: () => _openMovements(account.id),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          children: [
            BankLogo(bank: _catalogs.bank(account.bank)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    _catalogs.bank(account.bank)?.label ?? 'Banco sin asignar',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    Usd.format(account.balanceCents),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    account.archived
                        ? 'Archivada · ver historial'
                        : 'Ver movimientos',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
            if (!_canWrite || account.archived)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.chevron_right_rounded),
              ),
            if (_canWrite && !account.archived)
              PopupMenuButton<String>(
                tooltip: 'Opciones de ${account.name}',
                onSelected: (value) =>
                    value == 'rename' ? _edit(account) : _archive(account),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'rename',
                    child: Text('Editar cuenta'),
                  ),
                  PopupMenuItem(
                    value: 'archive',
                    enabled: account.balanceCents == 0,
                    child: Text(
                      account.balanceCents == 0
                          ? 'Archivar cuenta'
                          : 'Para archivar, el saldo debe ser cero',
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class AccountForm extends StatefulWidget {
  const AccountForm({super.key, required this.model, this.account});
  final AccountsViewModel model;
  final BankAccount? account;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.account?.name);
  final _balance = TextEditingController();
  late Bank? _bank = widget.account?.bank;
  late final _id = widget.account?.id ?? widget.model.newId();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = widget.account == null
        ? await widget.model.create(
            _id,
            _name.text,
            Usd.parse(_balance.text)!,
            bank: _bank!,
          )
        : await widget.model.rename(_id, _name.text, bank: _bank);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogs = CatalogScope.maybeOf(context);
    final banks = catalogs?.banks ?? Bank.values;
    final selectedBank = catalogs?.bank(_bank) ?? _bank;
    return PopScope(
      canPop: !_saving,
      child: SafeSheetBody(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.account == null
                    ? 'Nueva cuenta bancaria'
                    : 'Editar cuenta',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 24),
              if (widget.account?.bank == null)
                DropdownButtonFormField<Bank>(
                  initialValue: _bank,
                  isExpanded: true,
                  itemHeight: 64,
                  decoration: const InputDecoration(labelText: 'Banco'),
                  hint: const Text('Selecciona un banco'),
                  items: [
                    for (final bank in banks.where(
                      (bank) => bank.active || bank == _bank,
                    ))
                      DropdownMenuItem(
                        value: bank,
                        child: Row(
                          children: [
                            BankLogo(bank: bank, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${bank.label}${bank.active ? '' : ' · Desactivado'}',
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (bank) => setState(() => _bank = bank),
                  validator: (bank) {
                    if (bank == null) {
                      return 'Selecciona el banco de la cuenta.';
                    }
                    if (!(catalogs?.bank(bank) ?? bank).active) {
                      return 'Selecciona un banco activo.';
                    }
                    return null;
                  },
                )
              else
                Row(
                  children: [
                    BankLogo(bank: selectedBank),
                    const SizedBox(width: 12),
                    Expanded(child: Text(selectedBank!.label)),
                  ],
                ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _name,
                enabled: !_saving,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre de la cuenta',
                  hintText: 'Ej. Ahorros del hogar',
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Escribe el nombre de la cuenta.'
                    : null,
              ),
              if (widget.account == null) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _balance,
                  style: Theme.of(context).textTheme.titleLarge,
                  enabled: !_saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Saldo inicial en USD',
                    hintText: '0.00',
                    prefixText: '\$ ',
                    helperText: 'No se registra como ingreso.',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Ingresa el saldo inicial; escribe 0 si no tiene fondos.';
                    }
                    return Usd.parse(value) == null
                        ? 'Usa solo punto decimal y hasta 2 decimales, sin separadores de miles.'
                        : null;
                  },
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Guardando…' : 'Guardar cuenta'),
              ),
              TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
