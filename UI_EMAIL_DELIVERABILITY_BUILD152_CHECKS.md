# Email deliverability build152 checks

Date: 2026-12-30 (Africa/Lagos). Scope: Sender/Brevo spam
deliverability in code plus tests, markers bumped build151 to
build152. Held, NOT deployed, NOT pushed, no zip created.
Sibling task edited worker.js for the Mercy endpoint in
parallel; this task touched only email sections, email
subjects and build markers.

## Audit evidence (already verified before this task)

Authentication is aligned and passing on both providers, so
this is a reputation/content problem, not a DNS/auth problem.

| Check | Brevo (confirm/reset) | Sender (security/Premium/giveaway/payment) |
| --- | --- | --- |
| DKIM | pass, aligned, d=mail.middleschools.vodrond.space | pass, aligned, d=mail.middleschool2.vodrond.space (plus sendersrv) |
| SPF | pass (sender-sib) | pass |
| DMARC | pass, p=NONE | pass, p=NONE |
| From | No Reply <noreply@mail.middleschools.vodrond.space> | MiddleSchools <noreply@mail.middleschool2.vodrond.space> |
| List-Unsubscribe | added by Brevo | not observed |
| Observed folder | Gmail inbox, Personal tab; Outlook spam reported for confirm | Gmail Promotions tab |

## Code changes (worker.js email sections only)

1. Brand consistency: BREVO_FROM name "No Reply" changed to
   "MiddleSchools", matching Sender. Same noreply address.
   Brevo payload now carries replyTo
   { name: "MiddleSchools", email: same noreply address }
   (documented Brevo object). Sender replyTo/headers were
   deliberately NOT added: the non-template
   /v2/message/send endpoint does not document them (headers
   is documented for template send), and an unknown field
   risks a 422 that loses security mail. A test asserts the
   Sender payload has exactly the documented keys
   (from, to, subject, html, text).
2. emailHtml: html lang="en", head with charset, viewport
   and title, hidden preheader taken from the first real
   body line (never the greeting, never the code), code
   lines of 6 to 8 digits rendered as a clear centred code
   box (large, letter-spaced), logo kept, and a footer:
   why the email was received, "MiddleSchools, Saki, Oyo
   State, Nigeria", Customer support in Settings, and the
   no-reply line.
3. New emailText helper: title, body lines, action label
   plus URL, then the same footer. Used by both providers
   (Brevo textContent, Sender text). Before this the text
   part had no title and no footer, so HTML and text did
   not match.
4. Softened spam-trigger subjects, meaning kept, PIN still
   never in email:
   - "MiddleSchools Premium reminder" becomes
     "About your MiddleSchools Premium end date".
   - "You won the MiddleSchools Weekly Giveaway" becomes
     "MiddleSchools Weekly Giveaway result".
   - "Your MiddleSchools giveaway PIN has arrived" becomes
     "MiddleSchools Weekly Giveaway update" (body still
     says the PIN is in Notifications, never in the email).
   Confirm, reset, security and payment subjects were
   already plain and are unchanged.
5. No List-Unsubscribe added in code: these are
   transactional mails and Brevo already adds its own.

## Markers build152

Bumped consistently: index.html (Build 2026-12-30.152 and
cache-bust), index.min.html (app.js/app2.js/app3.js/style.css
?v=20261230152), app2.js (Build line), app3.js (RealtimeKit
?v=20261230152), sw.js (middleschools-v152), worker.js
(build: "2026-12-30.152"), and marker assertions in 12 test
files. app.js itself carries no build marker; its
cache-bust marker lives in index.min.html and was bumped
there. Verified zero build151 markers remain in shipped
files and tests, and zero em dashes in shipped files.

## Tests

New tests/email-deliverability.test.js (26 checks) executes
the real worker email paths with an in-memory D1 stub and
mocked fetch (no live data, no real email, no quota):
signup confirmation and forgot reset through Brevo,
new-connection security through Sender. It asserts From
name, Brevo replyTo, Sender exact payload keys, HTML/text
parity (title, greeting, action label plus URL, footer in
both parts), lang, preheader, logo, 6-digit and 8-digit
code boxes, softened subjects with old subjects gone, PIN
never in email, build152 markers, zero em dashes.

Full backend suite: 32 test files passed 3 runs in a row
(843 PASS checks per run at that point). The sibling Mercy
test file landed during the work; one extra combined run
after it landed: 33/33 test files pass.

## What code cannot fix (needs owner/dashboard/inbox proof)

- New subdomain reputation: mail.middleschools.vodrond.space
  and mail.middleschool2.vodrond.space are young sending
  domains with little history. Only steady, wanted,
  low-complaint volume over time builds that reputation
  (warm-up). Code cannot shortcut it.
- DMARC p=NONE: authentication passes but the policy asks
  receivers to take no action on failures, which earns less
  trust than p=quarantine or p=reject. Tightening it is a
  DNS decision for Zenas, only after confirming every
  legitimate sender is aligned, or real mail could be
  quarantined.
- Outlook foldering: Outlook spam for the Brevo confirm
  mail is driven by Microsoft-side reputation and
  engagement signals. The code changes help content and
  brand consistency, but only inbox proof after deploy
  (Gmail plus Outlook, confirm and security) shows whether
  foldering actually improved. Not proven by tests.
- Warm-up discipline: keep volume gradual and wanted,
  never blast; bounces are already suppressed for Sender
  in code, keep it that way.
- Sender dashboard check still needed: logs, bounce and
  complaint rates for the Sender domain; a complaint spike
  there would explain Promotions/spam placement and no
  template change fixes it.
- Sender ownership leftover: mail.middleschools ownership
  left in Sender should be removed only with Zenas
  approval, not touched by this task.
- Long term: an own brand domain for MiddleSchools mail
  (instead of vodrond.space subdomains) would carry the
  brand in the From address itself and build reputation
  the project owns. That is a purchase/DNS decision.

## Status

PASS in code and offline tests. NOT deployed, NOT pushed,
no zip. Folder placement (Gmail Personal/Promotions,
Outlook inbox vs spam) is unproven until build152 is
deployed and real confirm/security mail is checked in
Gmail and Outlook inboxes.
