import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/chats/chats_screen.dart';

// Correction 2 (v0.3.44): missed voice/video call cards in
// the DM timeline, tap to call back, Record video note on
// missed video, answered durations. Same as PWA screenshot.
void main() {
  Map<String, dynamic> call(String kind, String status,
          {bool fromMe = false, int duration = 0, int at = 1000}) =>
      {
        'id': 'c-$kind-$status-$at',
        'kind': kind,
        'status': status,
        'fromMe': fromMe,
        'duration': duration,
        'createdAt': at,
      };

  test('missed voice and video titles, subtitles, record gate', () {
    final mv = call('voice', 'no_answer');
    expect(callCardTitle(mv), 'Missed voice call');
    expect(callCardSubtitle(mv), 'Tap to call back');
    expect(callCardMissed(mv), isTrue);
    expect(callCardCanRecordVideoNote(mv), isFalse);

    final mvid = call('video', 'declined');
    expect(callCardTitle(mvid), 'Missed video call');
    expect(callCardSubtitle(mvid), 'Tap to call back');
    expect(callCardCanRecordVideoNote(mvid), isTrue);
  });

  test('answered durations and outgoing no answer', () {
    expect(callCardTitle(call('voice', 'answered', duration: 31)),
        'Voice call');
    expect(callCardSubtitle(call('voice', 'answered', duration: 31)),
        '0:31');
    expect(
        callCardSubtitle(
            call('video', 'answered', fromMe: true, duration: 8)),
        '0:08');
    expect(formatCallCardDuration(3723), '62:03');
    expect(formatCallCardDuration(-5), '0:00');

    final out = call('video', 'no_answer', fromMe: true);
    expect(callCardTitle(out), 'Video call');
    expect(callCardSubtitle(out), 'No answer');
    expect(callCardMissed(out), isFalse);
    expect(callCardCanRecordVideoNote(out), isFalse);
  });

  test('kind normalised, unknown kind is voice', () {
    expect(callCardKind(call('video', 'no_answer')), 'video');
    expect(callCardKind({'kind': "video');x", 'status': 'no_answer'}),
        'voice');
  });

  test('timeline merges messages and calls chronologically', () {
    final items = dmTimelineItems([
      {'id': 'm1', 'createdAt': 100},
      {'id': 'm2', 'createdAt': 300},
    ], [
      call('voice', 'no_answer', at: 200),
      call('video', 'answered', duration: 8, at: 300),
    ]);
    expect(items.map((e) => e['ts']).toList(), [100, 200, 300, 300]);
    expect(items[1]['call'], isNotNull);
    // Equal timestamp: message before call card, stable.
    expect(items[2]['message'], isNotNull);
    expect(items[3]['call'], isNotNull);
  });

  testWidgets('missed video card taps back, record is separate',
      (tester) async {
    var callbacks = 0, records = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CallHistoryCard(
          call: call('video', 'no_answer'),
          clockText: '12:19 pm',
          onCallBack: () => callbacks++,
          onRecordVideoNote: () => records++,
        ),
      ),
    ));
    expect(find.text('Missed video call'), findsOneWidget);
    expect(find.text('Tap to call back'), findsOneWidget);
    expect(find.text('Record video note'), findsOneWidget);
    await tester.tap(find.text('Record video note'));
    await tester.pump();
    expect(records, 1);
    expect(callbacks, 0);
    await tester.tap(find.text('Missed video call'));
    await tester.pump();
    expect(callbacks, 1);
    expect(records, 1);
  });

  testWidgets('answered own video card shows duration, no actions',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CallHistoryCard(
          call: call('video', 'answered', fromMe: true, duration: 8),
          clockText: '12:10 pm',
          onCallBack: () => taps++,
          onRecordVideoNote: () => taps++,
        ),
      ),
    ));
    expect(find.text('Video call'), findsOneWidget);
    expect(find.text('0:08'), findsOneWidget);
    expect(find.text('Record video note'), findsNothing);
    expect(find.text('Tap to call back'), findsNothing);
    await tester.tap(find.text('Video call'));
    await tester.pump();
    expect(taps, 0);
  });

  test('DM wiring: history fetch, callback, camera video note', () {
    final src =
        File('lib/features/chats/chats_screen.dart').readAsStringSync();
    expect(src, contains("/api/calls?peerId="));
    expect(src, contains('dmTimelineItems(messages,callCards)'));
    expect(src, contains('CallHistoryCard(call:call'));
    expect(src, contains('onCallBack:()=>callBack(callCardKind(call))'));
    expect(src, contains('onRecordVideoNote:recordVideoNote'));
    expect(src, contains('pickVideo('));
    expect(src, contains('source:ImageSource.camera'));
    expect(src, contains('maxDuration:const Duration(seconds:60)'));
    expect(src, isNot(contains('\u2014')));
  });
}
