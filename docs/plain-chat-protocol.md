# Plain chat protocol (mobile v0.3.17, backend deployed - release not yet published)

New DM and group messages are NOT encrypted. They send instantly: no peer
public key, group key or wrap is needed. The on-screen "Messages are
end-to-end encrypted" label stays as directed. OLD encrypted rows still
decrypt on-device with the archived keys, which are never touched, rotated
or dropped. Student keys never go in GitHub Secrets or the repo.

## Payload (same JSON shapes the PWA already uses)

- Text: `{"kind":"text","text":"..."}`
- Sticker: `{"kind":"sticker","sticker":"books"}`
- Media: `{"kind":"image"|"audio"|"video"|"file","mediaKey":"<key>","url":"/media/<key>","mime":"...","duration":4.2,"peaks":[...],"caption":"...","name":"..."}`
  (duration/peaks on voice, caption/name where set; plain media has NO `iv`,
  old encrypted media has `mediaKey` + `iv` and no `url`)
- Reply: embedded `"reply":{"name":"...","text":"..."}` on any kind
- Forward: `"forwarded":<count>` on any kind (1 = Forwarded, 5+ = Forwarded many times)

## Send (exact deployed backend protocol, mobile matches)

- DM: `POST /api/messages` body `{"to":"<userId>","plain":"<payload JSON>","payload":{...},"clientId":"<uuid>"}`
- Group: `POST /api/groups/<groupId>/messages` body `{"plain":"<payload JSON>","payload":{...},"clientId":"<uuid>"}`
- `clientId` is a fresh UUID v4 per send; forwarding generates a new one
  per friend. Mobile also sends `plainText`/`encrypted:false` aliases.
- Media bytes upload plain first: `POST /api/upload` multipart `file` with
  `kind=chat`, returns `{key,url}` for every kind including files.
- Forward: reply stripped, `forwarded` +1, new clientId; plain media reuses
  its mediaKey/url with no re-upload; old encrypted media decrypts
  on-device, re-uploads plain once, forwards by URL.
- Delete unchanged: `POST /api/messages/delete`
  `{messageId,scope:"me"|"everyone",groupId?}`.
- Offline outbox queues the same plain bodies.

## Receive

Rows carry `plain` / `payload` / `encrypted` / `clientId` plus legacy
`ciphertext`/`iv` and key fields. Mobile renders plain first (instant,
optimistic bubble confirmed by matching clientId); only rows with
ciphertext+iv and no plain go through archived-key decrypt, with the
restoring bubble and peer-recovery request exactly as before.
