import '../../domain/models/bank.dart';
import '../../domain/models/movement.dart';
import '../../domain/models/catalogs_snapshot.dart';
import '../services/document_store.dart';

export '../../domain/models/catalogs_snapshot.dart';

abstract class CatalogsRepository {
  Stream<CatalogsSnapshot> watch();
  String newId();
  Future<void> initialize();
  Future<void> saveBank(Bank bank);
  Future<void> saveCategory(MovementCategory category);
}

class FirestoreCatalogsRepository implements CatalogsRepository {
  FirestoreCatalogsRepository(this._store);
  final DocumentStore _store;
  static const _catalogs = 'households/shared/catalogs';

  @override
  String newId() => _store.newId(_catalogs);

  @override
  Stream<CatalogsSnapshot> watch() => _store.watch(_catalogs).map((snapshot) {
    // Defaults are available offline and for existing installations; saved
    // entries (including inactive ones) always override the defaults by ID.
    final banks = {for (final bank in Bank.values) bank.id: bank};
    final categories = {
      for (final category in MovementCategory.values) category.name: category,
    };
    for (final doc in snapshot.docs) {
      final data = doc.data()!;
      if (data['kind'] == 'bank') {
        banks[doc.id] = Bank(
          doc.id,
          data['name'] as String,
          active: data['active'] as bool,
        );
      } else if (data['kind'] == 'category') {
        categories[doc.id] = MovementCategory(
          doc.id,
          data['name'] as String,
          MovementType.values.byName(data['type'] as String),
          data['emoji'] as String,
          active: data['active'] as bool,
        );
      }
    }
    return CatalogsSnapshot(
      banks: List.unmodifiable(banks.values),
      categories: List.unmodifiable(categories.values),
      fromCache: snapshot.fromCache,
    );
  });

  @override
  Future<void> initialize() => _store.runTransaction((tx) async {
    final defaults = <String, Map<String, dynamic>>{
      for (final bank in Bank.values) bank.id: _bankData(bank),
      for (final category in MovementCategory.values)
        category.name: _categoryData(category),
    };
    final missing = <String>[];
    for (final id in defaults.keys) {
      if (!(await tx.get('$_catalogs/$id')).exists) missing.add(id);
    }
    for (final id in missing) {
      tx.set('$_catalogs/$id', {
        ...defaults[id]!,
        'createdAt': ServerTimestamp.value,
        'updatedAt': ServerTimestamp.value,
      });
    }
  });

  static Map<String, dynamic> _bankData(Bank bank) => {
    'kind': 'bank',
    'name': bank.label.trim(),
    'active': bank.active,
  };
  static Map<String, dynamic> _categoryData(MovementCategory category) => {
    'kind': 'category',
    'name': category.label.trim(),
    'active': category.active,
    'type': category.type.name,
    'emoji': category.emoji,
  };

  @override
  Future<void> saveBank(Bank bank) => _save(bank.id, _bankData(bank));
  @override
  Future<void> saveCategory(MovementCategory category) =>
      _save(category.name, _categoryData(category));

  Future<void> _save(String id, Map<String, dynamic> data) async {
    final name = data['name'] as String;
    if (name.isEmpty || name.length > 60) {
      throw StateError('Escribe un nombre de hasta 60 caracteres.');
    }
    await _store.runTransaction((tx) async {
      final reference = '$_catalogs/$id';
      final existing = await tx.get(reference);
      tx.set(reference, {
        ...data,
        'createdAt': existing.data()?['createdAt'] ?? ServerTimestamp.value,
        'updatedAt': ServerTimestamp.value,
      });
    });
  }
}
