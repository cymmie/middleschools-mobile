
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/theme.dart';
void main(){
  test('theme choices map to ThemeMode',(){
    final s=AppSettings.instance;
    s.themeChoice='dark'; expect(s.themeMode.name,'dark');
    s.themeChoice='light'; expect(s.themeMode.name,'light');
    s.themeChoice='auto'; expect(s.themeMode.name,'system');
  });
}
// Phase2 crypto compatibility checks run in CI flutter test.
