# Correction 15 checks (since v0.3.17) - evidence before release

Prepared v0.3.18 + PWA build 2026-12-27.119. Not released/deployed until Zenas approves evidence.

- Calls: FCM background handler, high-priority data push, full-screen intent, looping ringtone/vibration until answer/decline/45s, Accept/Decline actions, lock-screen ring, mic+camera permission before join, enableAudio/Video after join, speaker retry. Phone proof still needed.
- Video: autoplay unmuted only >=60% visible, one at a time, pause scroll past/minimise/lock/background/tab switch.
- School/Class: Promote + Advertisement slots like Home; School composer Announcement/News updates/Event/Activity; Class Announcement/Assignment/Lesson update/Study material; Become Class Rep; timetable Mon-Fri rep-only add/edit; Schoolmates/Classmates clickable rosters to profiles; post three dots Promote/Edit/Share/Save/Pin/Delete own, Share/Save/Report others.
- Official: MiddleSchools Follow, Premium Get Verified, Promote Promote, no Add Friend. Friend Message + Block (Block / Block and Report) + three dots Copy profile link. Nonfriend Add Friend.
- Friends/profile friends cards clickable; avatar current everywhere (avatar_key, cache-bust, video avatar, no stale initials).
- Share: Like/Comment/Share only; Copy link + Forward preview card in-app, tap opens post, PWA + mobile, worker-normalized payload.
- Own profile: top duplicate share removed, Share Profile copies link, Edit Bio, three dots View/Edit picture/cover, replace deletes old R2 only (KV never deleted).
- Algorithm: same server per-user ranked /api/posts for PWA + mobile, daily per-user rotation jitter, pinned first, silent sync merge keeps visible order.
- Keys untouched, E2E labels kept, ads on, zero em dash in PWA built files.
