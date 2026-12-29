import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:middleschools/host/expo_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_screen.dart';

// NovaBase Personal Call structure (personal-one-to-one.jpg,
// personal-group-voice.jpg) on the real signalling/media.
void main() {
  test('layout: incoming, voice, video, group voice, group video', () {
    expect(callLayout(incomingRinging: true, group: false,
        videoMode: true, remoteVideo: true), CallLayout.incoming);
    expect(callLayout(incomingRinging: false, group: false,
        videoMode: false, remoteVideo: false), CallLayout.voice);
    // Either side publishing video shows the video layout.
    expect(callLayout(incomingRinging: false, group: false,
        videoMode: true, remoteVideo: false), CallLayout.video);
    expect(callLayout(incomingRinging: false, group: false,
        videoMode: false, remoteVideo: true), CallLayout.video);
    expect(callLayout(incomingRinging: false, group: true,
        videoMode: false, remoteVideo: false), CallLayout.groupVoice);
    expect(callLayout(incomingRinging: false, group: true,
        videoMode: true, remoteVideo: false), CallLayout.groupVideo);
  });
  test('group by group id or by more than one remote joining', () {
    expect(isGroupCall(groupId: 'g1', remoteCount: 0), isTrue);
    expect(isGroupCall(remoteCount: 1), isFalse);
    expect(isGroupCall(remoteCount: 2), isTrue);
  });
  test('island order exact to the images, no labels in the island', () {
    expect(callIslandControls(CallLayout.voice),
        ['more', 'video', 'speaker', 'mute', 'end']);
    expect(callIslandControls(CallLayout.groupVoice),
        ['more', 'video', 'speaker', 'mute', 'end']);
    expect(callIslandControls(CallLayout.groupVideo),
        ['more', 'video', 'speaker', 'mute', 'end']);
    expect(callIslandControls(CallLayout.video),
        ['speaker', 'mute', 'end']);
    expect(callIslandControls(CallLayout.incoming),
        ['decline', 'accept']);
  });
  test('header subtitle: status until timer runs, then timer', () {
    expect(callHeaderSubtitle(timerRunning: false,
        status: 'Ringing...', elapsed: '0:00'), 'Ringing...');
    expect(callHeaderSubtitle(timerRunning: false,
        status: 'Incoming video call', elapsed: '0:00'),
        'Incoming video call');
    expect(callHeaderSubtitle(timerRunning: true,
        status: 'Voice calling...', elapsed: '2:42'), '2:42');
  });
  test('elapsed wording like the images', () {
    expect(formatCallElapsed(Duration.zero), '0:00');
    expect(formatCallElapsed(const Duration(seconds: 162)), '2:42');
    expect(formatCallElapsed(const Duration(seconds: 493)), '8:13');
    expect(formatCallElapsed(const Duration(seconds: 3723)), '1:02:03');
  });
  test('group grid: 3 across for 3x3, 2 across while few joined', () {
    expect(callGridColumns(2), 2);
    expect(callGridColumns(4), 2);
    expect(callGridColumns(5), 3);
    expect(callGridColumns(9), 3);
  });
  test('tile name colour stable per student', () {
    expect(callNameColor('Blessing'), callNameColor(' blessing '));
    expect(callNameColor('David'), isA<Color>());
  });
  test('joined and active participant lists dedupe by id', () {
    final out = dedupeCallParticipants(
        ['a', 'b', 'a', 'c', 'b'], (s) => s);
    expect(out, ['a', 'b', 'c']);
  });
  test('incoming preferences shape media, never answer alone', () {
    expect(initialCallMedia(kind: 'voice', startMuted: false,
        startVideoOff: false), (audio: true, video: false));
    expect(initialCallMedia(kind: 'voice', startMuted: true,
        startVideoOff: false), (audio: false, video: false));
    expect(initialCallMedia(kind: 'video', startMuted: false,
        startVideoOff: false), (audio: true, video: true));
    expect(initialCallMedia(kind: 'video', startMuted: true,
        startVideoOff: true), (audio: false, video: false));
  });
  test('old Premium header, self card and pills are gone', () {
    final src = File('lib/features/calls/call_screen.dart')
        .readAsStringSync();
    expect(src.contains('MiddleSchools Premium'), isFalse);
    expect(src.contains('HD Video'), isFalse);
    expect(src.contains('Voice clear'), isFalse);
    expect(src.contains('PREMIUM'), isFalse);
    // Real wiring stays: invite endpoint, broadcast reactions,
    // active speaker event, minimise overlay reparenting.
    expect(src.contains('/api/call/invite'), isTrue);
    expect(src.contains('broadcastMessage'), isTrue);
    expect(src.contains('onActiveSpeakerChanged'), isTrue);
    expect(src.contains('OverlayEntry'), isTrue);
    expect(src.contains('peerAvatar'), isTrue);
    final chats = File('lib/features/chats/chats_screen.dart')
        .readAsStringSync();
    expect(chats.contains('peerAvatar:widget.avatar'), isTrue);
  });
  test('version bumped everywhere current', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('version: 0.3.36+39'));
    final wf = File('.github/workflows/build.yml').readAsStringSync();
    expect(wf.contains('v0.3.36'), isTrue);
    expect(wf.contains('0.3.31'), isFalse);
    expect(File('lib/host/app.dart').readAsStringSync(),
        contains('v0.3.36'));
  });

  testWidgets('minimise keeps incoming call alive, tap returns',
      (tester) async {
    const channel = MethodChannel('middleschools/calls');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: Builder(builder: (c) => Center(child: FilledButton(
        onPressed: () => Navigator.push(c, MaterialPageRoute(
          builder: (_) => const CallScreen(peerName: 'Blessing',
            meetingId: 'm-widget-1', kind: 'voice',
            incoming: true))),
        child: const Text('home-marker')))))));
    await tester.tap(find.text('home-marker'));
    await tester.pumpAndSettle();
    expect(find.text('Incoming voice call'), findsOneWidget);
    expect(find.text('Start muted'), findsOneWidget);
    expect(find.text('Decline'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    // Minimise: route pops, call body lives on in the overlay pill.
    await tester.tap(find.byIcon(ExpoIcons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(find.text('home-marker'), findsOneWidget);
    expect(find.text('Blessing'), findsOneWidget);
    expect(find.text('Incoming voice call'), findsOneWidget);
    // Tap the pill: same call expands back, still ringing.
    await tester.tap(find.text('Blessing'));
    await tester.pumpAndSettle();
    expect(find.text('Start muted'), findsOneWidget);
    expect(find.text('Accept'), findsOneWidget);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(find.text('home-marker'), findsOneWidget);
  });
}
