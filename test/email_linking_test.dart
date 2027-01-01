import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

// Email linking (2026-12-28): mobile forgot/reset and account
// email confirmation use backend Brevo no-reply email; the
// confirmation is a 6-digit code typed in the app. No email API
// key in the app.
void main() {
  test('forgot/reset + confirmation wired, no keys in app', () {
    final api = File('lib/host/api_client.dart').readAsStringSync();
    final login =
        File('lib/features/auth/login_screen.dart').readAsStringSync();
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final confirm = File('lib/features/auth/confirm_email_screen.dart')
        .readAsStringSync();
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final app = File('lib/host/app.dart').readAsStringSync();
    expect(api, contains('/api/auth/forgot-password'));
    expect(api, contains('/api/auth/reset-password'));
    expect(login, contains('showForgotPassword'));
    expect(login, contains('8 digit reset code'));
    expect(login, isNot(contains('recovery is handled by')));
    expect(pubspec, contains('version: 0.3.54+57'));
    // Confirmation: distinct section, 6-digit code, resend, no link.
    expect(api, contains('/api/auth/confirm-email'));
    expect(api, contains('/api/auth/resend-confirmation'));
    expect(login, contains("'source':'mobile'"));
    expect(login, contains('ConfirmEmailScreen'));
    expect(confirm, contains('Confirm your email'));
    expect(confirm, contains('6-digit'));
    expect(confirm, contains('Resend code'));
    expect(confirm, contains('Confirm email'));
    expect(confirm, contains('Continue for now'));
    expect(manifest, isNot(contains('android:host="confirm-email"')));
    expect(confirm, isNot(contains('confirmation link')));
    expect(app, contains('emailConfirmationRequired'));
    expect(api + login, isNot(contains('BREVO_API_KEY')));
    expect(api + login, isNot(contains('SENDER_API_TOKEN')));
  });
}
