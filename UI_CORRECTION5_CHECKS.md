# Correction 5 checks
1. Chat DM cache-first from LocalCache, no CircularProgressIndicator in conversation body.
2. Group chat cache-first, no spinner.
3. Chats list cache-first.
4. FCM onMessage and onMessageOpenedApp publish PushCalls.events; open chats sync silently.
5. Foreground-only 4s silent sync for typing/replies; no background polling.
6. Typing ping POST /api/typing dm sorted context and group context, throttled 2.5s like PWA.
7. Typing list parsed as PWA names list; DM and group typing indicator shown.
8. Premium stickers in DM and group composer, encrypted MS_STICKER marker, large render.
9. Premium stickers remain in comments.
10. Verified badge beside name: Home/School/Class post cards, comments, chats list, DM header, group sender, notifications, stories viewers, giveaway, Assistant pinned/header/message pink official.
11. Giveaway rocket black Expo rocket in white circle, no white square; approved underline mark under Starts at launch.
12. Medal assets transparent-padded, third badge shown full 30x36 contain.
13. Profile Edit Profile approved height 40, pencil icon 15, wider flex; Share 40; dots 44x40.
14. Edit Profile only edit profile picture and edit cover. No name, bio, school/class editing.
15. Three dots beside Share exact contents: View profile picture (if present), View cover photo (if present), Edit profile picture, Edit cover photo. Before fix it was Change profile picture, Change cover photo, Edit profile (bio).
16. PWA watchword checked: PWA profile has edit cover, avatar camera, edit bio, share, friends; no three dots. Mobile approved three dots kept, contents restricted to picture/cover per Zenas.
