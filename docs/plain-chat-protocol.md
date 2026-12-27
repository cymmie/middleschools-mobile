# Plain chat protocol (mobile v0.3.17, prepared - do not publish until backend deployed)

New DM and group messages are NOT encrypted. They send instantly: no peer
public key, group key or wrap is needed. The on-screen "Messages are
end-to-end encrypted" label stays as directed. OLD encrypted rows still
decrypt on-device with the archived keys, which are never touched, rotated
or dropped. Student keys never go in GitHub Secrets or the repo.

## Payload (same JSON shapes the PWA already uses)

- Text: `{"kind":"text","text":"..."}`
- Sticker: `{"kind":"sticker","sticker":"books"}`
- Image/video/file: `{"kind":"image"|"video"|"file","url":"/media/<key>","mediaKey":"<key>","mime":"...","name":"...","caption":"..."}`
- Voice: `{"kind":"audio","url":"/media/<key>","mediaKey":"<key>","mime":"audio/mp4","duration":4.2}` (PWA may add `peaks`)
- Reply: embedded `"reply":{"name":"...","text":"..."}` on any kind
- Forward: `"forwarded":<count>` on any kind (1 = Forwarded, 5+ = Forwarded many times)
- Plain media payloads have NO `iv`. Old encrypted media has `mediaKey` + `iv` and no `url`.

## Send (what mobile posts)

- DM: `POST /api/messages` body `{"to":"<userId>","plain":"<payload JSON string>","plainText":"<same>","encrypted":false}`
- Group: `POST /api/groups/<groupId>/messages` body `{"plain":"<payload JSON string>","plainText":"<same>","encrypted":false}`
- Media bytes upload plain first: image/video/voice via `POST /api/upload`
  multipart `kind=chat` (returns `{key,url}`); generic files via raw plain
  bytes to the legacy raw-upload endpoint until `/api/upload kind=chat`
  accepts file types (backend: please allow pdf/txt/etc for kind=chat, then
  mobile can drop the fallback). Forwarding plain media reuses its URL, no
  re-upload. Forwarding old encrypted media decrypts on-device, uploads
  plain once, forwards by URL.
- Delete is unchanged: `POST /api/messages/delete` `{messageId,scope:"me"|"everyone",groupId?}`.
  Deleted rows return `deleted:true` with blank plain/ciphertext.
- Offline outbox queues the same plain bodies; old queued ciphertext bodies
  may still flush, so the backend should keep accepting legacy
  `{ciphertext,iv}` posts and store them as encrypted rows.

## Backend must do (before v0.3.17 release is published)

1. Accept `plain` (canonical; `plainText` alias) + `encrypted:false` on DM
   and group POST, store the payload string readable (new `plain_text`
   column or equivalent), keep friend/member/block checks, notifications,
   points, typing/read receipts as today. No public-key requirement.
2. GET DM/group messages: plain rows return `plain:"<payload JSON string>"`
   and `encrypted:false` (mobile also accepts `plainText`/`plain_text`/
   `payload` string-or-object, or ciphertext-as-plain with iv empty/"plain").
   Old rows keep returning `ciphertext` + `iv` (+ sender/recipient public
   keys, peerPublicKeys, recovery fields) exactly as today so archived-key
   decrypt and peer recovery keep working.
3. Chat list preview: return the plain payload (or its preview text) in
   `lastMessage`; mobile renders Photo/Voice message/Sticker/text from it.
4. Safeguarding/monitoring can now read new message bodies and media
   server-side; old encrypted bodies remain unreadable server-side.
5. PWA must send/read the same plain protocol, or mobile plain messages
   will show unavailable on the PWA and vice versa.

## Mobile reading rules (already implemented)

Plain row -> render instantly. Row with ciphertext+iv and no plain -> try
archived-key decrypt (DM key history, group key generations/wraps); failure
shows "Message unavailable, restoring in a moment" and requests peer
recovery for DM, exactly as before. Keys/backup code untouched.
