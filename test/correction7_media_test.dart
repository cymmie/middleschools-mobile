import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/widgets.dart';
import 'package:middleschools/features/post/post_card.dart';

void main() {
  group('media kind (video avatar/cover/post detection)', () {
    test('video extensions, with query strings and keys', () {
      expect(isVideoMediaUrl('/media/a.mp4'), isTrue);
      expect(isVideoMediaUrl('https://x.test/cover.WEBM?sig=1'), isTrue);
      expect(isVideoMediaUrl('/media/clip.mov#t=2'), isTrue);
      expect(msMediaKind('/media/a.mp4'), MsMediaKind.video);
    });
    test('images and empties are not video', () {
      expect(isVideoMediaUrl('/media/a.png'), isFalse);
      expect(isVideoMediaUrl('/media/a.jpg?x=.mp4'), isFalse);
      expect(msMediaKind(''), MsMediaKind.none);
      expect(msMediaKind(null), MsMediaKind.none);
      expect(msMediaKind('null'), MsMediaKind.none);
      expect(msMediaKind('/media/a.png'), MsMediaKind.image);
    });
  });

  group('mention parsing (tag/@mention opens profile)', () {
    test('bracket mention carries id and displays @Name', () {
      final segs = parseMsMentions('Hi @[Ogunyinka Mercy](u123) welcome');
      expect(segs.map((e) => e.text).join(), 'Hi @Ogunyinka Mercy welcome');
      final m = segs.singleWhere((e) => e.isMention);
      expect(m.mentionId, 'u123');
      expect(m.mentionName, 'Ogunyinka Mercy');
    });
    test('plain @tag, trailing sentence dot stays punctuation', () {
      final segs = parseMsMentions('thanks @ogunyinka.mercy.');
      final m = segs.singleWhere((e) => e.isMention);
      expect(m.mentionTag, 'ogunyinka.mercy');
      expect(segs.map((e) => e.text).join(), 'thanks @ogunyinka.mercy.');
    });
    test('hashtags are not mentions, plain text untouched', () {
      final segs = parseMsMentions('Science day #SakiSchools today');
      expect(segs.where((e) => e.isMention), isEmpty);
      expect(segs.singleWhere((e) => e.isHashtag).text, '#SakiSchools');
      expect(parseMsMentions('plain text').single.text, 'plain text');
    });
    test('tag slug from a student name', () {
      expect(msTagForName('Ogunyinka Mercy'), 'ogunyinka.mercy');
      expect(msTagForName('  Zenas  Ayansipe '), 'zenas.ayansipe');
    });
  });
}
