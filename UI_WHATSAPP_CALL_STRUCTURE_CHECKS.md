# WhatsApp call structure - MiddleSchools mobile design (approval only, not built)

Research basis: WhatsApp current call UI - central profile picture on voice calls,
minimise chevron top-left (call keeps running, does not end), add-participant
top-right, all controls in a floating island bottom bar with circular buttons,
overflow three-dot for secondary actions; video = peer full screen, own picture
small floating box (draggable, drag to edge hides), tap screen hides/shows
controls, bottom row flip camera / video on-off / mute / speaker / red end;
incoming = big red decline left, green accept right; newer WhatsApp adds mute
before answering and "Turn off video" to accept a video call voice-only.
Sources: androidpolice.com/whatsapp-fresh-redesign-call-screen-ui,
en.androidayuda.com new WhatsApp call interface, kbytechnologies WhatsApp video
call guide checked against WhatsApp Help Centre.

## Voice sheet (whatsapp-call-structure-voice-sheet.jpg)
1. Outgoing: logo + MiddleSchools + PREMIUM, end-to-end encrypted line,
   minimise chevron, add person, big avatar/video-avatar circle centre, name +
   badge, "Calling..." then "Ringing..." only when receiver phone truly rings,
   ping-ping ringback sound. Floating island: Speaker, Video, Mute, End (red),
   overflow.
2. Incoming: avatar, name + badge, "Incoming voice call", Mute-first button,
   big red Decline left / green Accept right with labels. Accept/Decline only
   while ringing, never over Connecting.
3. Connected: same structure, timer replaces status, timer starts only when
   both ends truly join media. Minimise keeps call running with top bar.

## Video sheet (whatsapp-call-structure-video-sheet.jpg)
1. Outgoing: name/status top-left, own camera small box top-right, peer area
   full screen, island Flip, Video, Mute, End.
2. Incoming: peer full screen, name + "Incoming video call", "Turn off video"
   pill (accept voice-only), red Decline / green Accept.
3. Connected: peer full screen, own small box draggable to any corner, name +
   timer top, minimise chevron, island Flip, Video, Mute, Speaker, End.
   Tap screen hides/shows controls.

## Behaviour rules carried (Zenas)
- Caller hears ping-ping ringback; Calling... -> Ringing... -> timer.
- Both ends hear and see each other; no silent/black connected state.
- Accept/Decline only while incoming ringing unaccepted.
- No build, no push, no deploy until Zenas approves these sheets.
