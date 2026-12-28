import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:monedario/ui/core/safe_sheet.dart';
import 'package:monedario/ui/core/finance_widgets.dart';
import 'package:monedario/ui/core/theme.dart';
import 'package:monedario/domain/models/bank.dart';
import 'package:monedario/domain/models/movement.dart';

import '../view_models/catalogs_view_model.dart';

class CatalogsScreen extends StatelessWidget {
  const CatalogsScreen({
    super.key,
    required this.model,
    required this.onBack,
    required this.canManage,
    this.embedded = false,
  });
  final CatalogsViewModel model;
  final VoidCallback onBack;
  final bool Function() canManage;
  final bool embedded;

  Future<void> _edit(
    BuildContext context, {
    Bank? bank,
    MovementCategory? category,
    required bool isBank,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CatalogEntryForm(
        model: model,
        isBank: isBank,
        bank: bank,
        category: category,
        canManage: canManage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final enabled = model.canWrite && canManage();
      return PopScope(
        canPop: embedded,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !embedded) onBack();
        },
        child: DefaultTabController(
          length: 2,
          child: Builder(
            builder: (context) {
              const tabs = TabBar(
                tabs: [
                  Tab(text: 'Bancos'),
                  Tab(text: 'Categorías'),
                ],
              );
              final content = SafeArea(
                top: false,
                child: Column(
                  children: [
                    if (embedded) tabs,
                    if (model.error != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Text(
                              model.error!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            TextButton(
                              onPressed: model.retry,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    if (model.busy) const LinearProgressIndicator(),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _list(context, isBank: true, enabled: enabled),
                          _list(context, isBank: false, enabled: enabled),
                        ],
                      ),
                    ),
                  ],
                ),
              );
              if (embedded) return content;
              return Scaffold(
                appBar: AppBar(
                  leading: BackButton(onPressed: onBack),
                  title: const Text('Administración'),
                  bottom: tabs,
                ),
                body: content,
              );
            },
          ),
        ),
      );
    },
  );

  Widget _list(
    BuildContext context, {
    required bool isBank,
    required bool enabled,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            PageHeading(
              title: isBank ? 'Tus bancos' : 'Tus categorías',
              subtitle: isBank
                  ? 'Organiza las entidades de tus cuentas.'
                  : 'Dale un lugar a cada movimiento.',
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: enabled ? () => _edit(context, isBank: isBank) : null,
              icon: const Icon(Icons.add),
              label: Text(isBank ? 'Agregar banco' : 'Agregar categoría'),
            ),
            const SizedBox(height: 16),
            const Text(
              'Los elementos desactivados conservan sus referencias históricas.',
              style: TextStyle(fontSize: 12, color: AppColors.secondary),
            ),
            const SizedBox(height: 16),
            if (isBank)
              for (final bank in model.banks)
                Card.filled(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: bank.logoAsset == null
                        ? const Icon(Icons.account_balance_outlined)
                        : Image.asset(
                            bank.logoAsset!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.contain,
                          ),
                    title: Text(bank.label),
                    subtitle: Text(bank.active ? 'Activo' : 'Desactivado'),
                    trailing: IconButton(
                      tooltip: 'Editar banco',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: enabled
                          ? () => _edit(context, isBank: true, bank: bank)
                          : null,
                    ),
                  ),
                )
            else
              for (final category in model.categories)
                Card.filled(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color:
                            (category.type == MovementType.income
                                    ? AppColors.income
                                    : AppColors.primary)
                                .withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        category.emoji,
                        style: const TextStyle(fontSize: 24),
                      ),
                    ),
                    title: Text(category.label),
                    subtitle: Text(
                      '${category.type.label} · ${category.active ? 'Activa' : 'Desactivada'}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Editar categoría',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: enabled
                          ? () => _edit(
                              context,
                              isBank: false,
                              category: category,
                            )
                          : null,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class CatalogEntryForm extends StatefulWidget {
  const CatalogEntryForm({
    super.key,
    required this.model,
    required this.isBank,
    required this.canManage,
    this.bank,
    this.category,
  });
  final CatalogsViewModel model;
  final bool isBank;
  final bool Function() canManage;
  final Bank? bank;
  final MovementCategory? category;
  @override
  State<CatalogEntryForm> createState() => _CatalogEntryFormState();
}

class _CatalogEntryFormState extends State<CatalogEntryForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.bank?.label ?? widget.category?.label,
  );
  late final _id =
      widget.bank?.id ?? widget.category?.name ?? widget.model.newId();
  late bool _active = widget.bank?.active ?? widget.category?.active ?? true;
  late MovementType _type = widget.category?.type ?? MovementType.expense;
  late String _emoji = widget.category?.emoji ?? '🏷️';
  late final _emojiInput = TextEditingController(text: _emoji);
  bool _saving = false;
  String? _error;
  static const _emojis = [
    '🏷️',
    '💼',
    '💰',
    '🍽️',
    '🏠',
    '🚗',
    '💊',
    '🎉',
    '🏧',
    '🛍️',
    '🛒',
    '☕',
    '🐾',
    '🎓',
    '✈️',
    '🎁',
    '👕',
    '📱',
    '💡',
    '💧',
    '🧾',
    '🏋️',
    '🎮',
    '👶',
    '❤️',
    '🚌',
    '🔧',
    '💻',
  ];
  static const _emojiGroups = {
    'Comida y bebida': [
      '🥑',
      '🥦',
      '🍎',
      '🍌',
      '🍞',
      '🧀',
      '🥚',
      '🥩',
      '🍕',
      '🍔',
      '🍣',
      '🍰',
      '🍦',
      '🥤',
      '🍺',
      '🍷',
    ],
    'Compras y hogar': [
      '🛋️',
      '🛏️',
      '🧹',
      '🧺',
      '🧴',
      '🧻',
      '🔑',
      '🏡',
      '📦',
      '🪑',
      '👟',
      '👗',
      '🧥',
      '💍',
      '🪴',
      '🛠️',
    ],
    'Transporte y viajes': [
      '🚕',
      '🚎',
      '🚲',
      '🏍️',
      '⛽',
      '🅿️',
      '🚆',
      '🚢',
      '🧳',
      '🏖️',
      '🏨',
      '🗺️',
    ],
    'Salud y bienestar': [
      '🏥',
      '🩺',
      '🦷',
      '👓',
      '🩹',
      '🧘',
      '💇',
      '🧼',
      '🏃',
      '⚽',
      '🏊',
      '💪',
    ],
    'Trabajo y finanzas': [
      '🏦',
      '💳',
      '🪙',
      '💵',
      '📈',
      '📉',
      '📚',
      '✏️',
      '🖨️',
      '📞',
      '🌐',
      '📊',
    ],
    'Ocio, familia y mascotas': [
      '🎬',
      '🎵',
      '🎨',
      '🎸',
      '🎟️',
      '🎂',
      '🧸',
      '🎡',
      '🐶',
      '🐱',
      '🐟',
      '🌻',
      '🌳',
      '👨‍👩‍👧‍👦',
      '🤝',
      '🙏',
    ],
  };

  void _selectEmoji(String emoji) {
    _emojiInput.value = TextEditingValue(
      text: emoji,
      selection: TextSelection.collapsed(offset: emoji.length),
    );
    setState(() => _emoji = emoji);
  }

  Widget _emojiChoices(Iterable<String> emojis) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      for (final emoji in emojis)
        Semantics(
          selected: emoji == _emoji,
          label: 'Emoji $emoji',
          child: InkWell(
            onTap: _saving ? null : () => _selectEmoji(emoji),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: emoji == _emoji
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(emoji, style: const TextStyle(fontSize: 24)),
            ),
          ),
        ),
    ],
  );

  @override
  void dispose() {
    _name.dispose();
    _emojiInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (!widget.canManage()) {
      setState(
        () => _error = 'Necesitas conexión y permisos de administrador.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = widget.isBank
        ? await widget.model.saveBank(
            Bank(_id, _name.text.trim(), active: _active),
          )
        : await widget.model.saveCategory(
            MovementCategory(
              _id,
              _name.text.trim(),
              _type,
              _emojiInput.text.trim(),
              active: _active,
            ),
          );
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: SafeSheetBody(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.isBank ? 'Banco' : 'Categoría',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _name,
              enabled: !_saving,
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre'),
              validator: (text) => text == null || text.trim().isEmpty
                  ? 'Escribe un nombre.'
                  : null,
            ),
            if (!widget.isBank) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<MovementType>(
                initialValue: _type,
                decoration: const InputDecoration(
                  labelText: 'Tipo de movimiento',
                ),
                items: [
                  for (final type in MovementType.values)
                    DropdownMenuItem(value: type, child: Text(type.label)),
                ],
                onChanged: _saving || widget.category != null
                    ? null
                    : (type) => setState(() => _type = type!),
              ),
              const SizedBox(height: 16),
              const Text('Emoji de la categoría'),
              const SizedBox(height: 8),
              TextFormField(
                controller: _emojiInput,
                enabled: !_saving,
                maxLength: 1,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                decoration: const InputDecoration(
                  labelText: 'Emoji o símbolo',
                  hintText: 'Ej. 🥑',
                  helperText: 'Escribe o pega un emoji desde tu teclado.',
                ),
                onTap: () => _emojiInput.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: _emojiInput.text.length,
                ),
                onChanged: (text) => setState(() => _emoji = text.trim()),
                validator: (text) {
                  final value = (text ?? '').trim();
                  if (value.characters.length != 1) {
                    return 'Escribe o elige un solo emoji o símbolo.';
                  }
                  if (value.length > 32) {
                    return 'El icono es demasiado largo. Elige otro emoji.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              const Text('Selección rápida'),
              const SizedBox(height: 8),
              _emojiChoices({
                if (_emoji.characters.length == 1 && _emoji.length <= 32)
                  _emoji,
                ..._emojis,
              }),
              const SizedBox(height: 16),
              for (final group in _emojiGroups.entries)
                ExpansionTile(
                  title: Text(group.key),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 16),
                  children: [_emojiChoices(group.value)],
                ),
            ] else ...[
              const SizedBox(height: 8),
              const Text(
                'Los bancos nuevos se muestran con un icono bancario genérico.',
              ),
            ],
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Disponible para nuevos registros'),
              value: _active,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _active = value),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Guardando…' : 'Guardar'),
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
