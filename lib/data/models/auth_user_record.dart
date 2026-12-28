class AuthUserRecord {
  const AuthUserRecord({
    required this.id,
    required this.email,
    required this.emailVerified,
    this.displayName,
    this.photoUrl,
  });
  final String id;
  final String? email;
  final bool emailVerified;
  final String? displayName;
  final String? photoUrl;
}
