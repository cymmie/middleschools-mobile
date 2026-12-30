# Corrections 2 and 3 checks (mobile v0.3.39+42 held batch, 2026-12-30)

Prepared only, in the same held batch as Correction 1 (Home
post loop). Not pushed, not released, not phone-proven.
Deploy all corrections at once only when Zenas says so.
PWA, backend, calls and Advertisement serving unchanged.
Version stays v0.3.39+42, same permanent CI signing route,
installs over v0.3.38. The `--no-tree-shake-icons` flag
remains.

## Correction 2: Class is different from My Classes

Zenas: "Do you know class section is different from my
classes section?" It was mixed up on mobile: the Class tab
carried the Mon-Fri timetable card, and My Classes only
listed School/Class community rows that did nothing.

Fix, matching the PWA separation:

- Class tab is the class community only: header, clickable
  Classmates, Become Class Rep, assignment card, exact
  composer types, class posts. The timetable card, its
  editor and its `/api/class/timetable` fetch were removed
  from the Class feed, so opening Class no longer downloads
  the timetable.
- My Classes (side menu, SCHOOL LIFE) is your class plus
  the whole week's timetable: "You are in <class> at
  <school>", class rep line, Your class / Classmates /
  Lessons-per-week stats, Monday to Friday sections with
  Africa/Lagos today highlighted, subjects in server order,
  rep-only Add/Edit per day through the same bulk endpoint,
  and an "Open my class community" button that switches to
  the Class tab.
- My Classes highlights Profile (it is reached from the
  Profile side menu), never Class. That wrong highlight was
  part of the mix-up.
- Timetable code moved to `lib/features/class/timetable.dart`
  (`MsTimetableWeek`, `editTimetableDaySheet`,
  `msLagosTimetableToday`); feed re-exports the day helpers
  so existing imports keep working.

## Correction 3: Clubs and Societies error

Zenas: "visit the mobile app club and society section...
You must see the error there." The error: a club could not
be opened at all. No club detail, no posts, no members, no
create, no back button, wrong artwork for Coding, Art,
Music and JAMB/WAEC/NECO, a join message that lied for
official clubs, a false "at your school" count, and no
leave option. The backend already supported everything.

Fix:

- Tapping a club card (or Open) opens `ClubDetailScreen`:
  cover artwork, name, Official chip, description, member
  count, visibility, your role, Join / Leave / Withdraw,
  join requests with Approve/Decline for admins and mods,
  members list with the backend privacy wording, composer
  for members (text plus photo/video through the Lite
  upload), and club posts with like, comments (view and
  add), save, report and edit own caption, all on the real
  `/api/clubs/:id` and `/api/club-posts/:id` endpoints.
- Create club / society entry: name, description, Public
  or Private. Creator becomes admin and lands inside the
  new club. Creator cannot leave, matching the backend.
- Back button on the list and the detail; Profile tab
  highlighted on both, never School.
- Artwork: server cover/avatar picture first (official
  clubs carry the exact PWA `/clubs/<slug>.jpg`, cached
  once on disk), else the club's own bundled art, else its
  icon tile. Coding, Art, Music and JAMB/WAEC/NECO never
  borrow JETS or Choir artwork again.
- Join message is truthful from the server answer:
  official clubs "Welcome to the club!", student clubs
  "Request sent for admin review."
- Count wording is honest: "N clubs across MiddleSchools".
- Search matches name and description. Categories fixed:
  Coding and exam club Academic, Art Arts, Music Music.
- Leave and withdraw ask for confirmation first.
- Search club tap opens that exact club, not the list.
- A real bug found by the new tests and fixed: create-club,
  edit-caption and timetable-editor controllers were
  disposed while the sheet exit animation was still
  building, which crashes. They now dispose after it.

## Evidence

- `ui-evidence/corrections2-3-class-clubs-v0339-evidence.png`:
  labelled summary sheet. It is not a phone screenshot.
- `test/corrections2_3_class_clubs_test.dart`: Lagos today
  and weekend, Class/My Classes separation source guards,
  My Classes whole-week widget flow, club category/artwork/
  join-wording helpers, clubs list open/join/leave widget
  flow, create-club then post-inside widget flow, all on a
  fake shared HTTP client. Added to the CI test list.
- Two stale tool assertions updated to current truth:
  My Classes loads communities once in initState (not a
  FutureBuilder future), and the feed SponsoredCard is
  slot-keyed since Correction 1. Ads stay ON.

## Test evidence

- Analyze changed Dart files: 0 errors (pre-existing info
  issues only, one unused-element warning from before).
- New Correction 2/3 tests: 10 passed, including a
  390x844 phone-size fit test for Clubs and My Classes
  (it caught a 40px right overflow in the clubs count
  row, now flexible with ellipsis).
- Full CI Flutter test list: 236 passed, three
  consecutive runs.
- Mobile tool scripts: 9/9 PASS.
- Zero em dashes in changed shipped/check files.

## Owed

More corrections are coming from Zenas. Hold the whole
batch, deploy all at once on his word, then one clean
real-phone test: Class tab has no timetable, My Classes
shows the whole week with today highlighted and rep edit,
clubs open to posts/members, create a club, join an
official club, leave a club, artwork correct per club.
Offline tests are not phone proof.
