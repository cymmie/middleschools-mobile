# Corrections 1-5 held batch checks

Prepared: PWA build143 (`2026-12-30.143`, service worker `middleschools-v143`) and mobile v0.3.39+42. Nothing pushed, deployed, or released in this preparation step.

## Corrections included

1. Home post loop: duplicate internal Promote suppressed, unique Promote/Advertisement slot keys, silent feed order held while scrolling or below exact top, portrait media height reserved.
2. Class is not My Classes: Class tab is the class community feed only; My Classes shows the whole Monday-Friday timetable, Lagos today highlighted, rep Add/Edit, and a button into the Class community.
3. Clubs and Societies: club opens to posts and members, create club/society, join/leave/withdraw, Invite friend for members/creator, truthful join wording, honest count, correct artwork/categories, back buttons.
4. Comments: PWA/mobile long-press shows Like/Love/Haha/Wow/Sad/Angry only with no text highlight, Copy/Look Up/Translate, sticker download/open menu; Reply nests under the named comment on PWA and mobile; comment @tags are clickable and mention notifications open the exact post/comment or club.
5. Privacy and Blocked students: mobile Settings Privacy carries the full PWA contents with the exact gold switch and Who can see my friends choices; Blocked students lists blocked students with Unblock confirmation.

## Tests, three consecutive runs

- PWA/worker/backend: 23 test files, 504 PASS / 0 FAIL in each of the three runs.
- Mobile tool scripts: 9/9 PASS in each of the three runs.
- Flutter CI test list: 254 passed in each of the three runs.
- Flutter analyze: 0 errors, 5 pre-existing warnings, 401 total issues including info lints.
- JavaScript syntax checks passed for app.js, app2.js, app3.js, worker.js, sw.js and firebase-messaging-sw.js.
- Zero em dashes in shipped PWA text files checked.

## Evidence

- `ui-evidence/corrections1-5-build143-v0339-evidence.png` is a labelled summary sheet, not phone screenshots.
- Supporting sheets: `ui-evidence/home-post-loop-v0339-evidence.png`, `ui-evidence/corrections2-3-class-clubs-v0339-evidence.png`, `ui-evidence/comment-reply-nested-illustration.png`.

## Still owed

Approval, then one bulk browser deploy of build143 and one bulk mobile push/release of v0.3.39 with the same permanent signing. Live PWA proof and real-phone proof remain owed after that: Home scroll down/up past Promote/Advertisement, Class/My Classes separation, clubs open/create/join/leave/invite, comment long-press/Reply/@tag notification, Privacy switches and Blocked students unblock.
