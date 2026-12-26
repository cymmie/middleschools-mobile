import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/theme.dart';
void main(){
  testWidgets('approved logo and palette, no blue design', (tester) async {
    await tester.pumpWidget(MaterialApp(theme:msTheme(Brightness.light),
      home:const Scaffold(body:Column(children:[MsLogo(),AccentArcs()]))));
    expect(find.text('MiddleSchools'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    final scheme=msTheme(Brightness.light).colorScheme;
    expect(scheme.primary, MsColors.black);
    expect(scheme.secondary, MsColors.yellow);
    expect(scheme.tertiary, MsColors.green);
    expect(scheme.error, MsColors.red);
  });
}
