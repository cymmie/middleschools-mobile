import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:middleschools/features/chats/chats_screen.dart';
import 'package:middleschools/host/crypto_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Corrections 4b/5-mobile/6: mobile chat payloads must match the
// PWA JSON shapes exactly so the PWA renders them instead of raw
// MS_MEDIA:/MS_STICKER: text, while legacy markers still render.
const _aPriv =
    '{"kty":"EC","crv":"P-256","x":"AhfmF_C2RDkoJ4-WmZ5pojpPLBUr321s32bluAKC1O0","y":"GUp968uXcS0t2jyoWqh2Wlb0X8dYWZZS8ol8ZTBuV5Q","d":"ERERERERERERERERERERERERERERERERERERERERERE"}';
const _aPub =
    '{"kty":"EC","crv":"P-256","x":"AhfmF_C2RDkoJ4-WmZ5pojpPLBUr321s32bluAKC1O0","y":"GUp968uXcS0t2jyoWqh2Wlb0X8dYWZZS8ol8ZTBuV5Q"}';
const _bPub =
    '{"kty":"EC","crv":"P-256","x":"1lqTl3yqPRsIGFL_V6eeRl8WYFdzBLrq1QXdOkhYnPM","y":"UBheiVNy32Ih6joTdVfkc_3bZ1XwW9UHw8Uz_OnJEoU"}';
KeyService _ksWithTestKey() {
  SharedPreferences.setMockInitialValues({});
  final ks = KeyService.instance;
  ks.current = ks.parseSaved(
      jsonEncode({'priv': jsonDecode(_aPriv), 'pub': jsonDecode(_aPub)}));
  ks.history = [];
  return ks;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  plainProtocolTests();

  test('text payload matches PWA shape and round-trips', () {
    final sent = textPayload('Hello class');
    expect(jsonDecode(sent), {'kind': 'text', 'text': 'Hello class'});
    final p = parseChatPayload(sent);
    expect(p.kind, 'text');
    expect(p.text, 'Hello class');
    expect(payloadPreview(sent), 'Hello class');
  });

  test('sticker payload uses real PWA sticker ids', () {
    final sent = stickerPayload('books');
    expect(jsonDecode(sent), {'kind': 'sticker', 'sticker': 'books'});
    final p = parseChatPayload(sent);
    expect(p.kind, 'sticker');
    expect(p.stickerId, 'books');
    expect(stickerUrl('books'),
        'https://middleschools.pages.dev/stickers/books.webp');
    expect(payloadPreview(sent), 'Sticker');
  });

  test('sticker lists match PWA STICKERS_EMOJI and STICKERS_CHAR', () {
    expect(stickerEmojiIds.length, 43);
    expect(stickerCharIds.length, 40);
    expect(stickerEmojiIds.first, 'beaming');
    expect(stickerEmojiIds.last, 'yum');
    expect(stickerCharIds.first, 'baby-chick');
    expect(stickerCharIds.last, 'wry-cat');
    for (final id in [...stickerEmojiIds, ...stickerCharIds]) {
      expect(isStickerId(id), isTrue, reason: id);
    }
    expect(isStickerId('⭐'), isFalse);
    expect(isStickerId('../books'), isFalse);
    expect(isStickerId('not-a-sticker'), isFalse);
  });

  test('media payloads match PWA image/audio/video shapes', () {
    final image = mediaPayload(
        kind: 'image', mediaKey: 'enc/u1/a.bin', iv: 'AQID', mime: 'image/jpeg');
    expect(jsonDecode(image), {
      'kind': 'image',
      'mediaKey': 'enc/u1/a.bin',
      'iv': 'AQID',
      'mime': 'image/jpeg',
    });
    final voice = mediaPayload(
        kind: 'audio',
        mediaKey: 'enc/u1/b.bin',
        iv: 'AQID',
        mime: 'audio/mp4',
        duration: 3.26);
    final decoded = jsonDecode(voice) as Map;
    expect(decoded['kind'], 'audio'); // PWA voice kind is audio, not voice
    expect(decoded['mime'], 'audio/mp4');
    expect(decoded['duration'], 3.3);
    final p = parseChatPayload(voice);
    expect(p.kind, 'audio');
    expect(p.isEncryptedMedia, isTrue);
    expect(p.duration, 3.3);
    expect(payloadPreview(voice), 'Voice message');
    final video = parseChatPayload(mediaPayload(
        kind: 'video', mediaKey: 'enc/u1/c.bin', iv: 'AQID', mime: 'video/mp4'));
    expect(video.kind, 'video');
    expect(payloadPreview(video.raw), 'Video');
  });

  test('PWA payloads with reply and peaks parse', () {
    final p = parseChatPayload(jsonEncode({
      'kind': 'audio',
      'mediaKey': 'enc/u2/d.bin',
      'iv': 'AQID',
      'mime': 'audio/webm;codecs=opus',
      'duration': 5.0,
      'peaks': [0.1, 0.5, 1],
      'reply': {'name': 'Mercy', 'text': 'Photo'},
    }));
    expect(p.kind, 'audio');
    expect(p.peaks, [0.1, 0.5, 1.0]);
    expect(p.replyName, 'Mercy');
    expect(p.replyText, 'Photo');
    final t = parseChatPayload(jsonEncode({
      'kind': 'text',
      'text': 'yes',
      'reply': {'name': 'Nathan', 'text': 'coming?'},
    }));
    expect(t.text, 'yes');
    expect(t.replyText, 'coming?');
  });

  test('legacy MS_MEDIA and MS_STICKER still render-parse', () {
    final media = parseChatPayload(
        'MS_MEDIA:{"url":"/media/x.png","kind":"image","caption":"hi"}');
    expect(media.kind, 'legacy-media');
    expect(media.legacyKind, 'image');
    expect(media.caption, 'hi');
    expect(payloadPreview(media.raw), 'Photo');
    final voice = parseChatPayload(
        'MS_MEDIA:{"url":"/media/v.m4a","kind":"audio","mime":"audio/mp4"}');
    expect(voice.legacyKind, 'audio');
    expect(payloadPreview(voice.raw), 'Voice message');
    final emoji = parseChatPayload('MS_STICKER:⭐');
    expect(emoji.kind, 'legacy-sticker');
    expect(emoji.text, '⭐');
    final byId = parseChatPayload('MS_STICKER:books');
    expect(byId.kind, 'sticker');
    expect(byId.stickerId, 'books');
  });

  test('old raw text and unknown JSON fall back to text like PWA', () {
    expect(parseChatPayload('plain old message').kind, 'text');
    expect(parseChatPayload('plain old message').text, 'plain old message');
    expect(parseChatPayload('{"kind":"mystery"}').kind, 'text');
    expect(parseChatPayload('{"kind":"sticker","sticker":"../../x"}').text,
        'Sticker');
    expect(parseChatPayload('{"kind":"unavailable"}').kind, 'unavailable');
  });

  test('shared secret cache: repeat decrypt does no scalarMult', () async {
    final ks = _ksWithTestKey();
    const bPub = _bPub;
    const aPub = _aPub;
    ks.backupLocked = true; // local + history must still be tried
    final msg = {
      'ciphertext': 'dA5F4UAWMCm8faX1mwG3gz/ocm8z91gX9sskQKwO',
      'iv': 'AQIDBAUGBwgJCgsM',
      'fromMe': false,
      'senderPublicKey': bPub,
      'recipientPublicKey': aPub,
    };
    final first = await ks.decryptDmDetailed(msg, bPub);
    expect(first.plain, 'Hello from PWA');
    expect(first.secret.length, 32);
    final afterFirst = ks.scalarMultCount;
    final second = await ks.decryptDmDetailed(msg, bPub);
    expect(second.plain, 'Hello from PWA');
    expect(ks.scalarMultCount, afterFirst,
        reason: 'cached combo + shared secret, no new scalarMult');
    ks.backupLocked = false;
  });

  test('media bytes encrypt/decrypt round-trip, PWA tag layout', () async {
    final ks = _ksWithTestKey();
    final key = await ks.sharedWith(_bPub);
    final plain = [1, 2, 3, 4, 5, 250, 251, 252];
    final enc = await ks.encryptMediaBytes(key, plain);
    expect(enc.cipher.length, plain.length + 16); // GCM tag appended
    expect(base64Decode(enc.iv).length, 12); // standard base64 IV
    expect(await ks.decryptMediaBytes(key, enc.cipher, enc.iv), plain);
  });
}

// v0.3.17 plain migration: new DM/group payloads travel readable,
// old encrypted rows still route to archived-key decrypt.
void plainProtocolTests() {
  test('plain DM/group bodies carry payload JSON, no ciphertext', () {
    final payload = textPayload('hello', reply: (name: 'Mercy', text: 'hi'));
    final dm = plainDmBody('u2', payload);
    expect(dm['to'], 'u2');
    expect(dm['plain'], payload);
    expect(dm['payload'], jsonDecode(payload));
    expect(dm['clientId'],
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(dm['encrypted'], false);
    // Every send (and every forward target) gets a fresh clientId.
    expect(plainDmBody('u2', payload)['clientId'], isNot(dm['clientId']));
    expect(plainGroupBody(payload)['clientId'], isNot(dm['clientId']));
    expect(dm.containsKey('ciphertext'), isFalse);
    expect(dm.containsKey('iv'), isFalse);
    final group = plainGroupBody(stickerPayload('books', forwarded: 1));
    expect(jsonDecode(group['plain'] as String),
        {'kind': 'sticker', 'sticker': 'books', 'forwarded': 1});
    expect(group['payload'],
        {'kind': 'sticker', 'sticker': 'books', 'forwarded': 1});
    expect(group.containsKey('to'), isFalse);
    expect(group['encrypted'], false);
  });

  test('plain media payload has url and no iv', () {
    final voice = mediaPayload(
        kind: 'audio',
        mediaKey: 'uploads/u1/chat-a.m4a',
        url: '/media/uploads/u1/chat-a.m4a',
        mime: 'audio/mp4',
        duration: 4.24,
        caption: 'listen');
    final decoded = jsonDecode(voice) as Map;
    expect(decoded.containsKey('iv'), isFalse);
    expect(decoded['url'], '/media/uploads/u1/chat-a.m4a');
    final p = parseChatPayload(voice);
    expect(p.isPlainMedia, isTrue);
    expect(p.isEncryptedMedia, isFalse);
    expect(p.mediaUrl, '/media/uploads/u1/chat-a.m4a');
    expect(p.duration, 4.2);
    final image = parseChatPayload(mediaPayload(
        kind: 'image', mediaKey: 'uploads/u1/chat-b.jpg',
        mime: 'image/jpeg'));
    expect(image.isPlainMedia, isTrue);
    expect(image.mediaUrl, '/media/uploads/u1/chat-b.jpg');
  });

  test('plainFromServer accepts every plain shape, rejects old rows', () {
    const payload = '{"kind":"text","text":"hi"}';
    expect(plainFromServer({'plain': payload}), payload);
    expect(plainFromServer({'plainText': payload}), payload);
    expect(plainFromServer({'plain_text': payload}), payload);
    expect(plainFromServer({'payload': payload}), payload);
    expect(plainFromServer({'payload': {'kind': 'text', 'text': 'hi'}}),
        payload);
    expect(
        plainFromServer(
            {'ciphertext': payload, 'iv': 'plain', 'encrypted': false}),
        payload);
    expect(plainFromServer({'ciphertext': payload, 'iv': ''}), payload);
    // Old encrypted row: base64 ciphertext + iv, no plain field.
    final old = {'ciphertext': 'dA5F4UAWMCm8faX1mwG3gz', 'iv': 'AQIDBAUGBwgJCgsM'};
    expect(plainFromServer(old), isNull);
    expect(isOldEncrypted(old), isTrue);
    expect(isOldEncrypted({'plain': payload, 'encrypted': false}), isFalse);
    expect(isOldEncrypted({'deleted': true, 'ciphertext': '', 'iv': ''}),
        isFalse);
  });
}
