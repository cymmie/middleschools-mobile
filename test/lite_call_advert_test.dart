import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/calls/call_screen.dart';
import 'package:middleschools/host/media_cache.dart';
import 'package:middleschools/host/video_playback.dart';

void main() {
  test('caller Calling then Ringing, ping until peer joined', () {
    expect(outgoingCallStatus('calling', 'voice'), 'Calling...');
    expect(outgoingCallStatus('ringing', 'voice'), 'Ringing...');
    expect(outgoingCallStatus('answered', 'voice'), 'Voice calling...');
  });
  test('autoplay unmuted visible only, saver poster plus tap', () {
    expect(videoAutoplayAllowed(posterUrl: '', dataSaver: true), isFalse);
    expect(videoAutoplayAllowed(posterUrl: '', dataSaver: false), isTrue);
    expect(shouldAutoplayVideo(0.6), isTrue);
    expect(shouldAutoplayVideo(0.2), isFalse);
  });
  test('Lite caps: looping cache small, total bounded', () {
    expect(kLoopingVideoCacheCapBytes, lessThanOrEqualTo(3 * 1024 * 1024));
    expect(kMediaCacheTotalCapBytes, lessThanOrEqualTo(64 * 1024 * 1024));
  });
  test('stream-first, advert shared fetch, FCM secret wiring', () {
    final post = File('lib/features/post/post_card.dart').readAsStringSync();
    expect(post.contains('cachedOnly:true'), isTrue);
    final feed = File('lib/features/feed/feed_screen.dart').readAsStringSync();
    expect(feed.contains('_sharedLink'), isTrue);
    expect(feed.contains("assets/icon/icon-512.png"), isTrue);
    final wf = File('.github/workflows/build.yml').readAsStringSync();
    expect(wf.contains('secrets.FCM_SERVICE_ACCOUNT'), isTrue);
    expect(wf.contains('pages secret put FCM_SERVICE_ACCOUNT'), isTrue);
    // Secret must never be written into the app build.
    expect(wf.contains('google-services.json'), isTrue);
    final kt = File('android/app/src/main/kotlin/com/middleschools/app/MainActivity.kt')
        .readAsStringSync();
    expect(kt.contains('ringbackPing'), isTrue);
    expect(kt.contains('postDelayed(this, 3000)'), isTrue);
  });
  test('audit: stream-first everywhere, compressed uploads, '
      'advert profile, no duplicate killed alert', () {
    for (final path in [
      'lib/features/stories/stories_screen.dart',
      'lib/features/chats/chats_screen.dart',
    ]) {
      final src = File(path).readAsStringSync();
      expect(src.contains('cachedOnly:true'), isTrue, reason: path);
      expect(src.contains('cachedOnly:AppSettings.instance.dataSaver'),
          isFalse, reason: path);
    }
    final chats =
        File('lib/features/chats/chats_screen.dart').readAsStringSync();
    expect(
        chats.contains(
            "uploadLiteMedia(m.path,'chat',m.mime,poster:false)"),
        isTrue);
    final profile = File('lib/features/profile/profile_screen.dart')
        .readAsStringSync();
    expect(
        profile.contains(
            'uploadLiteMedia(f.path,kind,mime,poster:false)'),
        isTrue);
    final feed =
        File('lib/features/feed/feed_screen.dart').readAsStringSync();
    expect(feed.contains("imageUrl:'/promote-avatar.jpg'"), isFalse);
    expect(feed.contains('onTap:openSmartLink'), isTrue);
    final push = File('lib/host/push_calls.dart').readAsStringSync();
    expect(push.contains('message.notification != null'), isTrue);
    expect(push.contains('deleteToken()'), isTrue);
    final wf = File('.github/workflows/build.yml').readAsStringSync();
    expect(wf.contains('BEGIN PRIVATE KEY'), isTrue);
    expect(wf.contains('Cloudflare Pages > Edit'), isTrue);
    expect(wf.split('deploy-backend:').first
        .contains('FCM_SERVICE_ACCOUNT'), isFalse);
  });
}
