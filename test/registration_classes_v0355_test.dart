// Registration classes v0.3.55: exact webpage list, no A/B arms,
// server-declared so future changes need no app rebuild.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/auth/login_screen.dart';

void main() {
  const expected = ['JSS 1', 'JSS 2', 'JSS 3', 'SSS 1', 'SSS 2', 'SSS 3',
    'Teacher', 'Parent / Guardian'];
  test('fallback is exact webpage list, no A/B', () {
    expect(registrationClassesFallback, expected);
    expect(registrationClassOptions(null), expected);
    expect(registrationClassOptions('junk'), expected);
    expect(registrationClassOptions([]), expected);
  });
  test('feature host declaration changes list without rebuild', () {
    expect(registrationClassOptions(['JSS 1', 'Teacher', 'JSS 1', '']),
        ['JSS 1', 'Teacher']);
    expect(registrationClassOptions(['New Class']), ['New Class']);
  });
  test('screen uses declared classes, no arm variants, version', () {
    final src = File('lib/features/auth/login_screen.dart')
        .readAsStringSync();
    expect(src.contains("registrationClassOptions(r['classes'])"), isTrue);
    expect(src.contains('for(final cl in classes)'), isTrue);
    expect(RegExp(r"'(JSS|SS) [123][AB]'").hasMatch(src), isFalse);
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('version: 0.3.56+59'));
    expect(File('.github/workflows/build.yml').readAsStringSync(),
        contains('registration_classes_v0355_test.dart'));
  });
}
