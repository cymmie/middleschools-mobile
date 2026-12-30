# Club invite, comment @tag, exact post checks (mobile v0.3.39+42 held batch, 2026-12-30)

Prepared only, in the same held batch as Corrections 1 to 3
and nested comment replies. Not pushed, not released, not
phone-proven. Deploy all corrections at once only when
Zenas says so. PWA, backend, calls and Advertisement
serving unchanged. Version stays v0.3.39+42, same
permanent CI signing route, installs over v0.3.38. The
`--no-tree-shake-icons` flag remains.

## Club Invite friend

Matching the PWA club page (`myStatus === "approved"` shows
Invite friend, `POST /api/clubs/:id/invite` with `{userId}`,
toasts "Invite sent." and "Add friends first."):

- Club detail shows Invite friend only for an approved
  member, beside Leave club. The creator, who cannot
  leave, sees Invite friend on its own. Pending and
  non-members never see it.
- The picker loads the real friends list (`GET /api/friends`),
  searches on the phone with no extra requests, and each
  Invite posts to the existing invite endpoint. Success
  marks that row Invited and says "Invite sent."; a server
  error is shown as sent and the row can be retried.
- Friends already approved members or already pending in
  the loaded members list show Member or Pending instead
  of a dead Invite button. The members list is privacy
  filtered, so the server still has the final word for a
  friend who is not shown there.
- No friends shows "Add friends first.", like the PWA.

## Comment @tag clickable

- Comment text was plain selectable text, so @tags did
  nothing. It now renders with the shared mention parser:
  `@first.last` and `@[Name](id)` are bold and tappable,
  opening that student's profile, exactly like post tags
  and the PWA `linkifyMentions`. A plain tag matches tagged
  students carried on the comment first, then `/api/search`
  for that exact tag; nobody matching says
  "Could not find @tag", never a wrong student.
- Club comments get the same clickable @tags.
- Nested reply threading, the reply bar with Cancel, and
  `parentId` on text and sticker replies are untouched.

## Notification tap opens the exact post

Mobile already supported it (the chat preview card fetches
`GET /api/posts/:id`), but a notification tap opened a bare
comment list. Now:

- `CommentsScreen` fetches the exact post once, beside the
  comments, only when the caller did not already hand the
  post over. Feed and chat entries pay no extra request.
  A failed post fetch never hides the comments.
- Notification destination puts a like, comment, reaction
  or @tag with a post ahead of club and friend wording, so
  it lands on that exact post. Call, profile view, friend
  request, badge, giveaway, event and club invite routing
  are unchanged.
- Mention notifications also appear under the Comments
  filter chip.

## Comment long-press reactions, no selection or download

- Comment text is no longer `SelectableText`, and the whole
  comment body (text, animated sticker, legacy sticker) is
  wrapped in `SelectionContainer.disabled` with a long
  press that opens the same reaction picker as long-press
  Like, under the same Premium gate. No text selection, no
  copy or download toolbar in the way. Tapping an @tag in
  the same comment still opens the profile.
- Free students long-pressing a comment get the existing
  Premium upsell, never a picker that would fail.

## Evidence

- `test/club_invite_comment_tag_test.dart`: invite helpers,
  member picker flow with search, Member and Pending rows,
  invite POST body, non-member and pending see no invite,
  creator invites only, no-friends and server-error
  wording, exact post fetch and no refetch when passed,
  plain and bracket @tag profile opens, club comment @tag,
  long-press picker with no selection or copy toolbar,
  free-student upsell, notification tap to the exact post.
  Added to the CI test list, together with the held
  `test/comment_reply_nested_test.dart`, which was missing
  from it.

## Test evidence

- Analyze changed Dart files: 0 errors (pre-existing info
  issues and one pre-existing unused-element warning only).
- New tests: 11 passed.
- Targeted regression (Corrections 2/3 clubs, nested
  replies, comment reactions, Corrections 9/10, mention
  parsing, new tests): 41 passed.
- Full CI Flutter test list: 251 passed.
- Zero em dashes in changed files.

## Owed

Hold the whole batch, deploy all at once on Zenas's word,
then one clean real-phone test: invite a friend from a
club you belong to and confirm they are notified, confirm
no Invite friend before joining, tap an @tag in a comment
and in a club comment, tap a tag notification and land on
the exact post, long-press a comment for reactions with
no selection toolbar. Offline tests are not phone proof.
