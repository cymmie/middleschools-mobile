import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/theme.dart';
import 'package:middleschools/host/widgets.dart';

void main() {
  test('unread total sums dm and groups, both key spellings', () {
    expect(msChatsUnreadTotal([
      {'unread': 2},
      {'unreadCount': 3},
      {'name': 'No unread field'},
      'junk',
    ], [
      {'unread': 4},
    ]), 9);
    expect(msChatsUnreadTotal([], []), 0);
  });

  testWidgets('bottom Chats shows unread number, never a dot',
      (tester) async {
    chatsUnread.value = 7;
    addTearDown(() => chatsUnread.value = 0);
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(bottomNavigationBar: MsBottomNav(selected: 0)),
    ));
    expect(find.text('7'), findsOneWidget);
    expect(find.text('Chats'), findsOneWidget);
    chatsUnread.value = 120;
    await tester.pump();
    expect(find.text('99+'), findsOneWidget);
    chatsUnread.value = 0;
    await tester.pump();
    expect(find.text('99+'), findsNothing);
  });
}
