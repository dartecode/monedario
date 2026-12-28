import 'access_policy.dart';

class SessionUser {
  const SessionUser({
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
  bool get isAllowed =>
      emailVerified && AccessPolicy.expectedRole(email) != null;
}

class SessionProfile {
  const SessionProfile({required this.role, required this.fromCache});
  final UserRole? role;
  final bool fromCache;
}
