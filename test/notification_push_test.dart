// Text/message notifications (2026-12-27): call ringing worked but
// no real notification reached the phone. The worker now sends FCM
// for every real notification and the app displays it foreground,
// background and killed. These checks pin the display-side pieces
// that can run without a device.
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/push_calls.dart';
import 'package:middleschools/host/theme.dart';

void main() {
  test('same event id replaces, never stacks a duplicate alert', () {
    final a = notificationIdFor({'nid': 'abc-123', 'kind': 'message'});
    final b = notificationIdFor({'nid': 'abc-123', 'kind': 'message'});
    final c = notificationIdFor({'nid': 'xyz-789', 'kind': 'message'});
    expect(a, b);
    expect(a, isNot(c));
    expect(a, greaterThanOrEqualTo(0));
  });

  test('id falls back to kind/actor/group without an event id', () {
    final a = notificationIdFor(
        {'kind': 'message', 'actorId': 'u1', 'title': 'Mercy'});
    final b = notificationIdFor(
        {'kind': 'message', 'actorId': 'u1', 'title': 'Mercy'});
    final c = notificationIdFor(
        {'kind': 'like', 'actorId': 'u1', 'title': 'Mercy'});
    expect(a, b);
    expect(a, isNot(c));
  });

  test('notification switches gate messages and each real kind', () {
    final s = AppSettings.instance;
    s.notifications = true;
    s.notifyMessages = true;
    s.notifyLikesComments = true;
    s.notifyFriendRequests = true;
    s.notifySchool = true;
    s.notifyCalls = true;
    for (final kind in [
      'message', 'group_message', 'like', 'comment', 'mention',
      'friend_request', 'friend_accept', 'giveaway', 'badge',
      'event', 'club', 'call',
    ]) {
      expect(s.allowsNotification(kind), isTrue, reason: kind);
    }
    s.notifyMessages = false;
    expect(s.allowsNotification('message'), isFalse);
    expect(s.allowsNotification('group_message'), isFalse);
    expect(s.allowsNotification('like'), isTrue);
    s.notifyMessages = true;
    s.notifications = false;
    expect(s.allowsNotification('message'), isFalse);
    s.notifications = true;
  });
}
