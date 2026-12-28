/// Infrastructure-neutral failure exposed by repositories.
class DataFailure implements Exception {
  const DataFailure(this.code);
  final String code;
}
