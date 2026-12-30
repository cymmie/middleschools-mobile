# Correction 5 - Settings Privacy and Blocked students

Held v0.3.39 batch. Nothing pushed, deployed, or released.

## PWA exact contents inspected

PWA Settings order is Blocked students, then Privacy.

Blocked students:
- Avatar, name, class level and school with the trailing Saki part removed.
- Unblock button beside each blocked student.
- Empty text: "You have not blocked anyone. Block a friend from their profile if you need distance."
- Unblock confirmation: "Unblock this student? They will be able to see your profile and send you a friend request again."
- Success text: "Unblocked."

Privacy:
- Intro: "Control who can find you and reach you. More privacy controls are coming."
- Appear in suggested friends - Students from other schools can discover you in Friends.
- Allow friend requests - Other students can send you friend requests.
- Public profile - Anyone can view your profile and timeline.
- Typing indicators - Show when you are typing in chats.
- Who can see my friends - Choose who can view your friend list on your profile.
- Choices: Everybody, Friends only, Only me.

## Mobile fix

- Settings Privacy now opens a real PrivacyScreen instead of the Safety Centre page.
- Safety Centre remains its own separate Settings row and screen.
- Blocked students loads from GET /api/blocks and shows avatar, name, class and school.
- Unblock asks the PWA confirmation, calls DELETE /api/block/:id, removes the student from the list, and shows "Unblocked."
- Privacy loads from GET /api/settings/privacy.
- Every toggle and friends-visibility choice posts the whole privacy object to POST /api/settings/privacy, so one switch never wipes the other settings.
- Failed loads show the error with Try again and never render as an empty blocked list or default privacy.
- Pull to refresh reloads both sections.
- Phone-size 390x844 widget flow passes without overflow.

## Tests

- New test/correction5_privacy_blocked_test.dart: 3/3 passed, three consecutive runs.
- Full CI Flutter test list including the new test: 254 passed.
- Analyze changed files: 0 errors, 15 info issues.
- New test added to the CI list in .github/workflows/build.yml.

## Still owed

Real-phone proof after the whole held batch is approved and released together: open Settings, open Privacy, change each toggle, change Who can see my friends, see the blocked list, unblock a student, and confirm the same settings on PWA.

## Exact gold switch (Zenas screenshot, 2026-12-30)

- Privacy switches now match the PWA premium gold switch in the screenshot exactly: label and description on top, switch below at the left, gold gradient pill 50x29 (linear-gradient 120deg, #a87400, #f6c453 at 55%, #d4a017), white 23px thumb with shadow, thumb right when on, plain #cbd5e1 track with thumb left when off, 200ms transition. The green Material Switch is gone from Privacy.
- Who can see my friends selected choice is the same gold gradient pill with black bold text, unselected choices plain bold text, matching the screenshot.
- Whole privacy row is tappable, with toggled semantics for accessibility. Saving behaviour unchanged: whole privacy object posts, failure restores the previous value.
- Test updated: exact 50x29 size, gradient colours and stops, switch below label, off track colour, no Material Switch in Privacy, tap still posts the whole object. 3/3 passed, three consecutive runs. Analyze: 0 errors, 15 pre-existing info issues. Zero em dashes.
- Held in the batch. Nothing pushed, deployed or released. Real-phone proof still owed with the whole batch.
