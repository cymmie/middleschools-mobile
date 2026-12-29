# Legacy media compression backfill checks

Build 139 server support plus off-Worker runner. Not deployed in this task. Cloudflare connector approval was declined, so no live Cloudflare inventory or media was touched.

## Built

- Admin-only queue merges DB-referenced profile/banner/post/story/club/promotion media with R2 and KV `uploads/` originals, deduped, cursor paginated, derived/tmp/audio/external excluded.
- Runner downloads each original once, never rewrites/deletes it, uploads companions only, verifies meta, checkpoints/resumes, concurrency 1.
- Video: ffmpeg 168kbps video + 32kbps audio = 200kbps total, max 480px, poster; ffprobe rejects over 240kbps or not smaller.
- Pictures: avatar 96, thumb 320, feed 720, full 1280, WebP and JPEG under caps.
- Animated GIF/WebP: still for Data Saver plus shrunk animated WebP max 720px/768KB; non-saver delivery prefers animated companion, saver serves still.
- Originals in R2 and read-only KV both covered; companions land in R2 under derived keys.

## Tests

Three consecutive runs, identical:
- `node tests/lite-backfill-queue.test.js`: 34/34 PASS each run.
- `node tests/lite-media-variants.test.js`: 39/39 PASS each run.
- `python3 tools/test_lite_backfill.py`: 11/11 OK each run, synthetic ffmpeg/Pillow media and fake HTTP server.

Full backend suite once: all 17 test files PASS, syntax PASS, zero em dashes.

Deploy package: `middleschools-build139.zip`, 115 files, 6,407,770 bytes, SHA-256 `b64e94a168a6107ee3b5c800c650be872c57a481ced02adac018e6aa6ee1a0f7`, zip integrity PASS.

## Live sequence owed

1. Deploy build139 through Cloudflare dashboard browser route.
2. Dry-run runner limit 20 with admin session env.
3. Real batch limit 5, verify meta/headers/data, then widen until queue empty.
4. Report counts/bytes before-after and failures; already-tiny videos and HEIC decode failures remain explicit exceptions.
