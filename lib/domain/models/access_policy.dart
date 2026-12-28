import 'dart:convert';

import 'package:crypto/crypto.dart';

enum UserRole {
  admin('Administrador'),
  viewer('Solo consulta');

  const UserRole(this.label);
  final String label;
}

/// Mirrors the identity/role constraints enforced by firestore.rules.
abstract final class AccessPolicy {
  static const _emailHashes = {
    '43ecb8f3b8191d9234249d172a0d71249af4cb4ac3a93141083140fb8ca23d9b':
        UserRole.admin,
    '28427c6a9f2b0a1efc76d70d9dfb7ddd57f785f4b7d39b9a993124f6cf3c7177':
        UserRole.viewer,
  };

  static UserRole? expectedRole(String? email) => email == null
      ? null
      : _emailHashes[sha256.convert(utf8.encode(email)).toString()];

  static UserRole? roleFor({
    required String? email,
    required bool emailVerified,
    required Map<String, dynamic>? profile,
  }) {
    if (!emailVerified || profile == null) return null;
    final expected = expectedRole(email);
    if (expected == null ||
        profile['email'] != email ||
        profile['role'] != expected.name ||
        profile['active'] != true) {
      return null;
    }
    return expected;
  }
}
