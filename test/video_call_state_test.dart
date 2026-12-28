import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_screen.dart';
import 'package:middleschools/host/media_cache.dart';

void main() {
  test('outgoing status Calling then Ringing then answered', () {
    expect(outgoingCallStatus('ringing', 'voice'), 'Ringing...');
    expect(outgoingCallStatus('', 'voice'), 'Calling...');
    expect(outgoingCallStatus('answered', 'video'), 'Video calling...');
    expect(outgoingCallStatus('declined', 'voice'), 'Call declined');
    expect(outgoingCallStatus('no_answer', 'voice'), 'No answer');
  });
  test('Accept/Decline only while incoming ringing unaccepted', () {
    expect(showAcceptDecline(incoming: true, acceptStarted: false,
        answered: false), isTrue);
    expect(showAcceptDecline(incoming: true, acceptStarted: true,
        answered: false), isFalse);
    expect(showAcceptDecline(incoming: false, acceptStarted: false,
        answered: false), isFalse);
  });
  test('looping video cache key stable, ignores cache-bust query', () {
    expect(mediaCacheKey('https://x/media/a/b.mp4?v=abc'),
        mediaCacheKey('https://x/media/a/b.mp4?v=xyz'));
    expect(mediaCacheKey('https://x/media/a/b.mp4'),
        isNot(mediaCacheKey('https://x/media/a/c.mp4')));
    expect(loopingVideoCacheable(1024), isTrue);
    expect(loopingVideoCacheable(kLoopingVideoCacheCapBytes + 1), isFalse);
    expect(loopingVideoCacheable(null), isTrue);
  });
}
