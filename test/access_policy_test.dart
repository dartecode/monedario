import 'package:flutter_test/flutter_test.dart';
import 'package:monedario/domain/models/access_policy.dart';

void main() {
  UserRole? resolve(
    String email,
    Map<String, dynamic>? profile, {
    bool verified = true,
  }) {
    return AccessPolicy.roleFor(
      email: email,
      emailVerified: verified,
      profile: profile,
    );
  }

  test('requires an explicitly provisioned active profile', () {
    expect(resolve('darteto@gmail.com', null), isNull);
    expect(
      resolve('darteto@gmail.com', {
        'email': 'darteto@gmail.com',
        'role': 'admin',
        'active': false,
      }),
      isNull,
    );
  });

  test('recognizes both provisioned roles', () {
    for (final entry in const {
      'darteto@gmail.com': UserRole.admin,
      'feergomeez28@gmail.com': UserRole.viewer,
    }.entries) {
      expect(
        resolve(entry.key, {
          'email': entry.key,
          'role': entry.value.name,
          'active': true,
        }),
        entry.value,
      );
    }
  });

  test('rejects role escalation, mismatched identity and unverified email', () {
    expect(
      resolve('feergomeez28@gmail.com', {
        'email': 'feergomeez28@gmail.com',
        'role': 'admin',
        'active': true,
      }),
      isNull,
    );
    expect(
      resolve('darteto@gmail.com', {
        'email': 'another@gmail.com',
        'role': 'admin',
        'active': true,
      }),
      isNull,
    );
    expect(
      resolve('other@gmail.com', {
        'email': 'other@gmail.com',
        'role': 'admin',
        'active': true,
      }),
      isNull,
    );
    expect(
      resolve('darteto@gmail.com', {
        'email': 'darteto@gmail.com',
        'role': 'admin',
        'active': true,
      }, verified: false),
      isNull,
    );
  });
}
