# Registration classes build165 / v0.3.55 checks

Held for Zenas approval. Nothing deployed, pushed or released.

## Exact list (webpage and mobile)
JSS 1, JSS 2, JSS 3, SSS 1, SSS 2, SSS 3, Teacher, Parent / Guardian.
No JSS 1A/1B or SS 1A/1B arms anywhere in registration.

Note: Zenas voice note was transcribed GS/SS; the webpage list he
pointed to is JSS/SSS, so mobile now matches the webpage exactly.

## Feature-host test result
- Installed v0.3.54 cannot change its dropdown without a rebuild:
  the A/B list is hardcoded in that APK and it ignores any server
  class declaration. Honest answer: no.
- From v0.3.55 onward yes: registration reads the server-declared
  `classes` list from `/api/schools` (same call that already
  declares schools), with the exact webpage list as offline
  fallback. Declaration test proves a changed declared list
  changes registration options with no rebuild.
- Old-app safety in build165 backend: a signup sent as JSS 1A is
  stored as JSS 1, SS 2B as SSS 2, so old-app students join the
  right class community even before updating. Unknown classes
  are rejected. Profile class updates normalize the same way.

## Tests
- Backend: new registration-classes-build165 11/11; full suite
  45/45 test files pass; worker syntax clean; zero em dashes.
- Mobile: new registration_classes_v0355 3/3; full CI test list
  489/489 pass; analyze 0 errors (5 pre-existing warnings).
- Zip: middleschools-build165.zip, 115 files, 6,486,737 bytes,
  sha256 2348b1337ef1008b83e63dca38a5ccec4d8a1f501faedf784593eb6f6d5e40d4.

## Owed
Zenas approval, browser deploy build165, bulk push/release
v0.3.55 same signing, phone proof: Create account class list
shows exactly the 8 webpage options, no A/B.
