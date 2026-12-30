# Profile header lines and video resume checks (mobile v0.3.41+44, 2026-12-30)

Held batch. Nothing pushed, deployed or released. Version stays
0.3.41+44.

## Correction 2: profile header lines

Mobile own profile and visitor profile shared the old shape:
name, then "school - class" on one line (bullet separator),
then "Saki, Oyo State". A long school name squeezed the class.

Fix: one shared `MsProfileHeaderLines` in
`lib/features/profile/profile_screen.dart`, used by both
surfaces. Four separate lines in order: full name, school
alone, class alone, "Saki, Oyo State" alone. The school text
wraps on its own full line with no ellipsis. The verification
badge stays beside the name, the Admin pill stays beside the
name on the own profile, and the Premium crown on the
picture, the cover class chip, stats and buttons are
unchanged. An empty school or class (official accounts)
drops only its own line.

## Correction 4 (mobile half): per-student video resume

New `MsVideoResumeStore` in `lib/host/video_playback.dart`.
The saved place lives on the phone only
(shared_preferences), keyed by a hash of the signed-in
account id plus a hash of a stable video identity, so no raw
account id or media URL is stored and one student can never
resume at another student's place on the same phone. Nothing
is saved or restored while signed out. The account and
identity are captured when a controller loads, so a save on
dispose can never land under a student who signed in later.

Identity: post id for feed/profile/school/class posts, club
post id for club posts, chat media key for plain and
encrypted chat clips, otherwise the canonical media URL (so
360/480/720 renditions share one place). Fullscreen carries
the same identity both ways: it continues where inline
stopped, and inline continues where fullscreen stopped.

Save points: player tick (throttled to once per two seconds
of playback), manual pause, arbiter pause, offscreen pause,
scrub end, and controller dispose when ready (scroll away,
covered, hidden tab, background, leaving fullscreen). A
controller disposed mid-load sits at zero and never clears
the place it never reached. Restore seeks right after
initialize, before play. Under Data Saver the load still
only runs after the tap, so poster plus tap is untouched;
with Data Saver OFF autoplay stays unmuted, from the saved
place. Offscreen pause and dispose rules are unchanged.

Restart rules: a saved place under two seconds, within
three seconds of the end, or at 95 percent or more of the
video is cleared or ignored, so a finished video starts
again. At most 200 saved places per student, oldest dropped
first.

Surfaces wired: `PostVideo` (post_card), `MsVideoPlayer` and
`MsFullscreenVideo` (widgets, covers the media viewer), chat
video (chats_screen), club post identity (menu_screens).
Advert videos opt out and never resume. Looping avatar and
cover clips and stories do not use the store.

## Checks

- `flutter test test/profile_header_video_resume_test.dart`:
  13/13 passed. Header line order with the Nathan example,
  long school name at 320px with badge and Admin pill, empty
  school/class, identity canonicalisation, per-account key,
  signed-out no-op, near-start and near-end restart, store
  isolation between students, near-end clearing, tick
  throttle versus forced save, 200-entry cap, surface wiring
  and Data Saver gates.
- Full CI Flutter list from `.github/workflows/build.yml`
  (40 test files including the new one): 332/332 passed.
- `flutter analyze --no-fatal-infos --no-fatal-warnings` on
  the changed files: no errors; one pre-existing warning
  (unused `_CrownPainter` in menu_screens) and pre-existing
  info lints only.
- Zero em dash characters in every changed file.
- Not proven on a real phone: resume after scroll away and
  back, app kill and reopen, account switch on one phone,
  and the header on a narrow phone all need Zenas's phone
  check in the held build.
