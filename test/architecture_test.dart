import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('domain is independent of UI, data and platform packages', () {
    for (final file
        in Directory('lib/domain')
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      expect(source, isNot(contains('package:flutter/')), reason: file.path);
      expect(
        source,
        isNot(contains('package:cloud_firestore/')),
        reason: file.path,
      );
      expect(
        source,
        isNot(contains('package:firebase_auth/')),
        reason: file.path,
      );
      expect(source, isNot(contains('/data/')), reason: file.path);
      expect(source, isNot(contains('/ui/')), reason: file.path);
    }
  });

  test(
    'views, ViewModels and repositories use services rather than platform SDKs',
    () {
      for (final directory in ['lib/ui', 'lib/data/repositories']) {
        for (final file
            in Directory(directory)
                .listSync(recursive: true)
                .whereType<File>()
                .where((file) => file.path.endsWith('.dart'))) {
          final source = file.readAsStringSync();
          for (final package in [
            'cloud_firestore',
            'cloud_functions',
            'firebase_auth',
            'google_sign_in',
          ]) {
            expect(
              source,
              isNot(contains('package:$package/')),
              reason: file.path,
            );
          }
        }
      }
    },
  );
}
