class StoreDocument {
  StoreDocument(this.id, Map<String, dynamic>? data)
    : _data = data == null ? null : Map.unmodifiable(data);
  final String id;
  final Map<String, dynamic>? _data;
  bool get exists => _data != null;
  Map<String, dynamic>? data() => _data;
}

class StoreSnapshot {
  StoreSnapshot({required List<StoreDocument> docs, required this.fromCache})
    : docs = List.unmodifiable(docs);
  final List<StoreDocument> docs;
  final bool fromCache;
}

class StoreDocumentSnapshot {
  const StoreDocumentSnapshot(this.document, {required this.fromCache});
  final StoreDocument document;
  final bool fromCache;
}

enum ServerTimestamp { value }

/// Raw storage boundary. Repositories own mapping and financial rules.
abstract interface class DocumentStore {
  String newId(String collection);
  Stream<StoreSnapshot> watch(String collection);
  Stream<StoreDocumentSnapshot> watchDocument(String path);
  Future<T> runTransaction<T>(Future<T> Function(StoreTransaction) action);
}

abstract interface class StoreTransaction {
  Future<StoreDocument> get(String path);
  void set(String path, Map<String, dynamic> data);
  void update(String path, Map<String, dynamic> data);
  void delete(String path);
}
