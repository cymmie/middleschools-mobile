# Correction 11 exact - mobile v0.3.35+38 (prepared, not pushed)

Zenas wording: show the picture preview of that video plus
tap to play when Data Saver is on, and save the played
video to disk so rewatching uses zero data.

## Why no preview showed
1. MsMediaCache validated every download with
   videoContentTypeOk, so an image/jpeg poster was
   rejected before caching and MsCachedImage fell back to
   a plain black box. This affected every poster picture.
2. Legacy post, chat, story and advert payloads carry no
   poster (poster_key null / no poster field), and those
   surfaces only rendered a poster when the payload had
   one, so they showed black plus Tap to play.
3. Chat and assistant video uploads used poster:false, so
   new chat videos never generated a poster companion.

## Fix
- Cache content type is checked per kind
  (msCacheContentTypeOk): photo accepts image/jpeg,
  video still requires video.
- msVideoPosterUrl/msVideoPosterCandidates: explicit
  payload poster first, then the backend derived poster
  companion (?v=poster, backfilled for legacy media) as
  fallback. External/signed videos derive nothing.
- Canonical photo URL keeps v=poster/still/anim (a
  different stored picture, not a size wish); ordinary
  variant parameters are still stripped (item 12).
- Poster disk-cache entry is separate from the clip
  entry, so neither deletes or replaces the other.
- MsVideoPoster wired on post video, advert video (via
  PostVideo), chat video (plain; old encrypted stays a
  plain play surface, no server poster for ciphertext),
  story video, MsVideoPlayer/fullscreen, loading states,
  and the Data Saver still for looping avatar/banner/
  advert video.
- Chat and assistant uploads generate the poster
  companion again (poster:false removed).
- Tap behaviour unchanged and exact: Data Saver ON loads
  no clip until the tap; the tap downloads the compressed
  low rendition once into the disk cache and plays from
  file; rewatch/scroll-back is disk only, zero data.
  Data Saver OFF still autoplays unmuted when visible.
- Version bumped to 0.3.35+38 everywhere (pubspec, app,
  Settings, workflow release v0.3.35, version tests).
  Same permanent signing in CI; installs over v0.3.34.

## Tests
- test/correction11_poster_test.dart: 12/12 passed in
  three consecutive runs. Covers derived/explicit poster,
  canonical preservation, cache-entry separation, per-kind
  content type, poster JPEG caches once with second ask
  disk-only (request count stays 1), tap clip downloads
  v=low/msv=360 once and cachedOnly rewatch adds zero
  requests, widget renders the preview Image, all-surface
  wiring, chat poster generation, version bump.
- Full Flutter suite excluding CI-generated screenshot
  goldens: 202/202 passed.
- flutter analyze: 0 errors; 7 pre-existing warnings and
  info lints elsewhere, none introduced by this fix.
- Zero em dashes in lib/test/pubspec/workflow.

## Honest limits
- A video with no poster companion anywhere (external
  URL, old encrypted chat clip, or a companion not yet
  backfilled) still shows the plain play surface; no
  fake preview is claimed. Legacy valid media was
  backfilled build139, and new uploads now generate the
  poster at upload time.
- Prepared only: not pushed or released. Real-phone
  proof owed after release: Data Saver ON preview visible
  on Home/chat/story/advert, tap plays, scroll back and
  rewatch with TrafficStats unchanged for that clip.
