import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/host/stickers.dart';
import 'package:middleschools/host/widgets.dart';

void main() {
  test('comment stickers are real animated ids, not emoji', () {
    expect(stickerEmojiIds.length, 43);
    expect(stickerCharIds.length, 40);
    expect(commentStickerText('books'), 'MS_STICKER:books');
    expect(commentStickerId('MS_STICKER:books'), 'books');
    expect(commentStickerId('MS_STICKER:⭐'), isNull);
    expect(commentStickerId('hello'), isNull);
    expect(stickerUrl('books'),
        'https://middleschools.pages.dev/stickers/books.webp');
  });

  test('animated profile picture and banner media kinds', () {
    expect(isVideoMediaUrl('/media/avatar.mp4'), isTrue);
    expect(isVideoMediaUrl('/media/cover.webm?v=1'), isTrue);
    expect(isAnimatedImageMediaUrl('/media/avatar.gif'), isTrue);
    expect(isAnimatedImageMediaUrl('/media/cover.webp?v=2'), isTrue);
    expect(isAnimatedImageMediaUrl('/media/avatar.jpg'), isFalse);
  });

  test('comment sheet and profile picker source gates', () {
    final post = File('lib/features/post/post_card.dart').readAsStringSync();
    final profile =
        File('lib/features/profile/profile_screen.dart').readAsStringSync();
    expect(post, contains('MsAnimatedSticker(id:id,size:64)'));
    expect(post, contains('commentStickerText(sticker)'));
    expect(post, isNot(contains("const stickers=['")));
    expect(profile, contains('picker.pickImage(source:ImageSource.gallery);'));
    expect(profile, isNot(contains('imageQuality:72')));
  });
}
