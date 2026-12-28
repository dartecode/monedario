import 'package:monedario/data/services/document_store.dart';

/// Stages writes until commit and enforces Firestore's reads-before-writes rule.
class MemoryDocumentStore implements DocumentStore {
  final documents = <String, Map<String, dynamic>>{};
  bool fromCache = false;
  bool retryTransactionOnce = false;
  Object? commitFailure;
  int _nextId = 0;

  @override
  String newId(String collection) => 'generated-${_nextId++}';

  @override
  Stream<StoreSnapshot> watch(String collection) => Stream.value(
    StoreSnapshot(
      docs: [
        for (final entry in documents.entries)
          if (entry.key.substring(0, entry.key.lastIndexOf('/')) == collection)
            StoreDocument(entry.key.split('/').last, entry.value),
      ],
      fromCache: fromCache,
    ),
  );

  @override
  Stream<StoreDocumentSnapshot> watchDocument(String path) => Stream.value(
    StoreDocumentSnapshot(
      StoreDocument(path.split('/').last, documents[path]),
      fromCache: fromCache,
    ),
  );

  @override
  Future<T> runTransaction<T>(
    Future<T> Function(StoreTransaction) action,
  ) async {
    if (retryTransactionOnce) {
      retryTransactionOnce = false;
      await action(_MemoryTransaction(documents));
    }
    final transaction = _MemoryTransaction(documents);
    final result = await action(transaction);
    final failure = commitFailure;
    commitFailure = null;
    if (failure != null) throw failure;
    documents
      ..clear()
      ..addAll(transaction.documents);
    return result;
  }
}

class _MemoryTransaction implements StoreTransaction {
  _MemoryTransaction(Map<String, Map<String, dynamic>> source)
    : documents = source.map((path, data) => MapEntry(path, Map.of(data)));
  final Map<String, Map<String, dynamic>> documents;
  bool _writing = false;

  @override
  Future<StoreDocument> get(String path) async {
    if (_writing) throw StateError('Transaction read after write.');
    return StoreDocument(path.split('/').last, documents[path]);
  }

  @override
  void set(String path, Map<String, dynamic> data) {
    _writing = true;
    documents[path] = _resolve(data);
  }

  @override
  void update(String path, Map<String, dynamic> data) {
    _writing = true;
    final previous = documents[path];
    if (previous == null) throw StateError('Missing document: $path');
    documents[path] = {...previous, ..._resolve(data)};
  }

  @override
  void delete(String path) {
    _writing = true;
    documents.remove(path);
  }

  Map<String, dynamic> _resolve(Map<String, dynamic> data) => data.map(
    (key, value) => MapEntry(
      key,
      value == ServerTimestamp.value ? DateTime.utc(2026, 11, 11) : value,
    ),
  );
}
