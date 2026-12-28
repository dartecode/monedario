import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/data_failure.dart';
import 'document_store.dart';

class FirestoreService implements DocumentStore {
  const FirestoreService(this._firestore);
  final FirebaseFirestore _firestore;

  @override
  String newId(String collection) => _firestore.collection(collection).doc().id;

  @override
  Stream<StoreSnapshot> watch(String collection) async* {
    try {
      yield* _firestore
          .collection(collection)
          .snapshots(includeMetadataChanges: true)
          .map(
            (snapshot) => StoreSnapshot(
              docs: snapshot.docs.map(_document).toList(),
              fromCache: snapshot.metadata.isFromCache,
            ),
          );
    } on FirebaseException catch (error) {
      throw DataFailure(error.code);
    }
  }

  @override
  Stream<StoreDocumentSnapshot> watchDocument(String path) async* {
    try {
      yield* _firestore
          .doc(path)
          .snapshots(includeMetadataChanges: true)
          .map(
            (snapshot) => StoreDocumentSnapshot(
              _document(snapshot),
              fromCache: snapshot.metadata.isFromCache,
            ),
          );
    } on FirebaseException catch (error) {
      throw DataFailure(error.code);
    }
  }

  @override
  Future<T> runTransaction<T>(
    Future<T> Function(StoreTransaction) action,
  ) async {
    try {
      return await _firestore.runTransaction(
        (transaction) => action(_FirestoreTransaction(_firestore, transaction)),
      );
    } on FirebaseException catch (error) {
      throw DataFailure(error.code);
    }
  }
}

StoreDocument _document(DocumentSnapshot<Map<String, dynamic>> document) =>
    StoreDocument(
      document.id,
      document.data()?.map(
        (key, value) =>
            MapEntry(key, value is Timestamp ? value.toDate() : value),
      ),
    );

Map<String, dynamic> _encode(Map<String, dynamic> data) => data.map(
  (key, value) => MapEntry(key, switch (value) {
    ServerTimestamp.value => FieldValue.serverTimestamp(),
    DateTime date => Timestamp.fromDate(date),
    _ => value,
  }),
);

class _FirestoreTransaction implements StoreTransaction {
  const _FirestoreTransaction(this.firestore, this.transaction);
  final FirebaseFirestore firestore;
  final Transaction transaction;

  @override
  Future<StoreDocument> get(String path) async =>
      _document(await transaction.get(firestore.doc(path)));
  @override
  void set(String path, Map<String, dynamic> data) =>
      transaction.set(firestore.doc(path), _encode(data));
  @override
  void update(String path, Map<String, dynamic> data) =>
      transaction.update(firestore.doc(path), _encode(data));
  @override
  void delete(String path) => transaction.delete(firestore.doc(path));
}
