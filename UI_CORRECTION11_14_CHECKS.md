# Corrections 11-14 checks (2026-12-27)

Combined with corrections 9-10 (UI_CORRECTION9_10_CHECKS.md):
notifications open profile/chat/post, real notification settings,
profile tap everywhere Home/School/Class/comments/chat.

## Correction 11 - Chat opens at latest message
- Backend root cause: DM and group GET returned oldest 200
  (ORDER BY created_at ASC LIMIT 200). Now newest 200 in
  chronological order, hidden rows excluded before the limit.
- Mobile ChatScroll keeper (DM, group, Assistant): cache paint
  and first load jump post-frame to bottom, no spinner. Silent
  sync follows only within 220px of bottom; scrolled-up reading
  position never moves. Own send jumps to bottom.

## Correction 12 - Media preview with caption
- Picking picture/video/file in DM/group never auto-sends.
  Preview shows image, video placeholder with play icon and
  name, or file name, with caption field, cancel and send.
  Caption travels in the encrypted payload like Assistant.

## Correction 13 - Reply Forward Copy Report Delete
- Long-press: Reply, Forward, Copy, Report, Delete.
  Swipe right on bubble: Reply.
- Reply quoted bar above composer, payload reply name/text.
- Forward in-app only: multi-select friends sheet, re-encrypted
  per friend, forwarded count incremented, Forwarded label,
  Forwarded many times at 5+. Encrypted media decrypted on
  device and re-uploaded under each target chat key.
- Delete for me (hidden server-side, excluded from GET) and
  Delete for everyone (own messages, sender-only server check,
  tombstone "You deleted this message" / "This message was
  deleted", ciphertext blanked on read, recovery cannot
  resurrect). Report posts to /api/report-message.
- Mobile first per Zenas; PWA upgrade later when he says.

## Correction 14 - Duplicate registration prevention
- Signup atomic INSERT ... WHERE NOT EXISTS on lower(email),
  409 on duplicate, best-effort unique index on lower(email)
  (existing duplicate rows never deleted). Friend request
  atomic insert either direction; notifications only on real
  insert, killing triple friend-request notifications.

## Tests
- test/correction11_13_test.dart in CI test step: forwarded
  parse/labels, reply round-trip, tombstone, long-press order,
  swipe reply, media preview caption, forward sheet, delete
  scopes, ChatScroll behaviour, DmScreen opens at bottom.
- Backend SQL verified on local SQLite fixture; node --check.
- Screenshot scenes chat-actions and media-preview-caption.

## Honest gaps
- Backend worker.js changes are in the working tree only, not
  deployed yet; they must deploy with the approved release.
- No release published; publish gated on Zenas approval.
- Real-phone proof still needed: chat opens latest with long
  history, caption send, forward to friend, delete both scopes
  seen on second phone, duplicate signup blocked.
- PWA forwarded label and tombstone rendering unverified;
  payload stays backward compatible.
