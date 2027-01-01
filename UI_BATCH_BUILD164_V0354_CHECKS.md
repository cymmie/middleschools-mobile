# Batch build164 + mobile v0.3.54+58 checks

Held for Zenas approval all at once. Nothing deployed, pushed or released in this task.

## Corrections in batch
1. Home loop: stable measured feed-card height persisted, aspect learned after disposal, cacheExtent 1600.
2. Home second tap: scroll to starting post and auto-refresh; School/Class same.
3. Promote ghost deleted: DELETE /api/posts/:id ends active/pending promotions first; /api/promoted excludes internal rows whose original post/author is gone; PWA eligiblePromoted/promotedCardHTML and mobile normalize/PromotedCard drop deleted-original internal cards. Existing ghost disappears on deploy, no real post deleted by display guard.
4. Official buttons: ordinary Promote post carries gold Promote button (PWA opens Advertise, mobile opens PromoteScreen); MiddleSchools Premium post carries Get Verified / disabled Verified. Profile buttons already existed and remain.
5. Auth diagnostics: ApiException keeps path, HTTP status, content type, backend error code, Cloudflare Ray ID and malformed-body flag, never password/cookie/token. Malformed/HTML replies no longer become empty maps. Login requires user + fresh ms_session Set-Cookie, then verifies /api/me; missing cookie preserves old session; busy backend does not destroy new local session.
6. Quota login build163 carried: D1 quota answers 503 busy plain message.

## Tests
- Backend: all 44 test files pass, including new promote-ghost-buttons-build164 10/10 and login-quota-build163.
- Mobile targeted: 65/65 pass (ghost/auth/buttons 6, home loop/reselect, Promote card/profile/display/add-friend, Premium button, official Promote).
- flutter analyze: 0 errors, 0 warnings (info only).
- Syntax node --check worker/app/app2/app3/sw pass. Zero em dashes shipped.
- Build164 zip: 115 files, 6,483,800 bytes, sha256 a92a7f3b12645673e679562a064e27015fd6bcb108e3fe4b995b676a3dcf4b0f.

## Owed after approval
Browser deploy build164, signed-in Home/Promote profile/Premium/Promote button check with console/App-errors, bulk push/release v0.3.54 same signing, real-phone proof: Home loop/second tap, deleted promotion ghost gone, buttons, login.
