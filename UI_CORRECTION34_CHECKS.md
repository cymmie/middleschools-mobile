# Correction 3 and 4 checks

## Correction 3 encryption decode PWA-mobile cross
1. Root causes: mobile key backup was base64url, PWA atob cannot read it; session restore generated a divergent local key; password change did not re-lock backup; DM peer public key was not passed from chats list.
2. Backup now standard base64 exactly like PWA; reading accepts both alphabets. Keys additive, archived, never overwritten; locked backup left untouched.
3. App boot loads local keys only, never generates a divergent key on session restore. Decrypt never generates a key just to read.
4. Settings password change syncs with current password and re-locks backup with new password, like PWA.
5. DM peer public key passed from chats, friends outgoing included, peerPublicKeys from messages used for sending.
6. Crypto test: fixed PWA-style ECDH P-256 AES-GCM vector decrypts on mobile; mobile encrypt decrypts back; backup fields standard base64.

## Correction 4 Home/Post media, liked, names
7. Root media cause: /media requires session cookie; Image.network sent none and 401 blank. All avatar, post, cover, story, notification, chat picture, viewer loads now send cookie headers. Post video inline autoplay muted loop with cookie headers; voice note downloads with cookie then plays.
8. Root like cause: feed counts reactions/myReaction, mobile read my_reaction and tapped old /like endpoint counting separate likes table, resetting count to 1. Now liked from liked/myReaction and heart uses /react love like PWA, count from server.
9. Comment author nested author.name/avatar read; real names, no Student fallback when author present. Comment heart state from liked/myReaction.
10. Post picture tap opens in-app viewer, never web, no filename.

## Giveaway
11. Divider lines over/under leaderboard names removed.
12. Starts at launch bar and arrow work: sheet explains launch/points, View Top 20 scrolls to leaderboard.

## Kept
13. Corrections 1-2 kept: Assistant picture caption/no filename/in-app viewer/friendly retry; Profile picture/banner viewer, scalloped badge, no Premium active subscribe button.
14. Evidence before release; publish gated on Zenas approval. Real-phone proof still required.
