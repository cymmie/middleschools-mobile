# MiddleSchools Mobile - Feature-Host Spec

PWA remains untouched. Mobile is NOT a native-compiled application in the usual sense. It is a feature-host spec system: one host that renders capabilities described by specs and manifest. Same backend, accounts and data at https://middleschools.pages.dev. Debug APK first, no Play Store yet (one city). Design: white and black main, yellow, red and green touches, no blue design. Approved icon: black rounded square, white graduation cap and open book, yellow dot, red yellow green arcs. Nigerian names and schools in examples.

## Zenas rule: everything deployed is a feature-host component
1. Everything we deploy, frontend AND backend, is a feature-host component. No exceptions.
2. Every component has its own feature-host spec in this document before it is built or deployed.
3. A component plugs into a host through a declared contract: inputs, outputs, quota budget, Lite behaviour, safety rules, feature flag, and failure behaviour.
4. Frontend host is the app shell. Backend host is the API gateway and shared platform services.
5. Features must not reach into each other internals. They communicate through host contracts, events, and versioned APIs.
6. Any component can be fixed, improved, disabled by feature flag, or replaced without breaking neighbours.
7. We do not limit ourselves to existing components. Future components are specified now so the host can accept them later without redesign.
8. Deployment rule: a build or deploy manifest lists every component changed, its spec section, its flag state, and its quota effect. No component ships without a spec.
9. PWA remains the PWA and is not touched by mobile work. Mobile backend components reuse existing API where safe, and any backend change follows the same feature-host rule and batched deploy discipline.
10. No em dash character anywhere. Times Africa/Lagos.

## Host shell (frontend host)
Host provides: auth and session gate, navigation, theme and design system, approved icon and logo, FCM push registration, local cache database, delta sync engine, offline queue, media cache, batching engine, data saver, storage manager hooks, feature flags, remote config, crash and error capture, localization, accessibility. Host owns no feature business logic; features plug in.

## Backend host (platform host)
Backend host provides: API gateway routing, auth verification, rate limiting, delta sync versions, cache headers, R2 media delivery, FCM push dispatch, feature flags, remote config, sanitised error intake, audit metadata. Backend features plug in as services with declared contracts; hot paths must be indexed and quota budgeted.

## Lite and quota rules (every component must obey)
1. Small APK target under 25MB, split ABI, deferred feature weight where possible.
2. Zero background polling. FCM push wakes app only for real message, call, or mention. No 1 second call knock and no 15 second sync knock in background.
3. Delta sync: one small check on open or push, only changed data, sync version signatures.
4. Phone cache first: show cached Home, School, Class, Chats, Friends instantly, then delta.
5. Pagination: feed 10 at a time, chats latest first, lists cursor based.
6. Batching: likes, views, story seen, typing, read receipts batched every few seconds, one request.
7. Media direct from R2 with cache headers, compressed upload, small preview first, tap for full. Auto-download settings Wi-Fi, mobile, never; save-to-gallery toggle; otherwise private cache, WhatsApp model.
8. Video autoplay ON mobile data (Zenas rule): compressed, low-quality start, improves on good network. Never remove autoplay.
9. Data Saver switch, download size warnings for Notes and video, Wi-Fi-only download option.
10. Offline queue: likes, comments, messages queue and send on reconnect, duplicate-safe, no retry storms.
11. Text-first loading on weak network, never blank white.
12. Ads in Advertisement Sponsored card only, never popup. Assistant on demand only. Notes on tap only.
13. Encryption keys never overwritten, dropped, or rotated in any fix. Assistant unencrypted, never shows encrypted loading.
14. Safeguarding: under-18, no nudity anywhere, report and block, official follower count never publicised, admins only Zenas and official MiddleSchools. Mercy Ogunyinka is a creator alongside Zenas, not admin by badge.
15. Quota maths per component: state requests per active user per day, rows read on hot path, and background requests (must be zero) in its spec review before deploy.

## Future of feature-host: new capability without a new native skin
Zenas rule, clarified 2026-12-25: the host must already contain empty placements for capabilities we have not thought of yet. A future capability should appear by filling a pre-placed slot from the server, not by rebuilding the app from scratch, not by adding another permanent native skin, and not by forcing students to download a whole new APK for a small feature. This does not burn quota when built as below: the manifest is small, cached, delta only, and never polled.

### 1. Pre-placed generic slots in the host shell
The Phase 1 host shell ships with these empty, invisible slots. Empty slot renders nothing, takes no space, makes no request.
1. Home card slot: a card position in the Home feed, after stories and between posts, for example Exam Countdown card, Poll card, Giveaway reminder, Marketplace preview. Respects Advertisement Sponsored card rules: sponsored creative stays inside its own card, never popup, and slot cards are labelled honestly.
2. Menu slot: extra rows in the main menu and drawer, for example Quizzes, Tutoring, Marketplace, with icon name, label, badge count, and order from manifest.
3. Tab slot: one optional extra bottom navigation position or a More sheet position, so a future major section can appear without redesigning navigation. Host caps visible tabs; overflow goes to More.
4. Profile action slot: buttons and rows on own profile and other profile, for example View certificates, Book tutoring, Sell item, with visibility rules by viewer, badge, and premium state.
5. Chat action slot: actions in chat header, chat long-press menu, and composer plus menu, for example Send poll, Share timetable, Start quiz, with friends-only and safeguarding rules enforced by host.
6. Settings slot: extra settings groups and rows, for example Exam reminders, Marketplace notifications, with toggle, select, and link row types rendered by host.
7. Full screen slot: a generic full screen route the host can open for any future feature, with host header, back behaviour, theme, cache, offline state, and error state already handled. The feature supplies only its content definition.
8. Notification and deep link slot: future feature can register a notification type and deep link route in manifest, so push tap opens the right slot screen without new native routing code.
9. Search slot: future feature can add a search tab and result card type, for example search Marketplace items or Quiz topics.
10. School and Class slot: extra cards and menu rows inside School and Class communities, scoped to own school or own class only, privacy inherited from host.

Slot contract, every slot: slot id, placement, order, audience (all, premium, admin, own school, own class, friends only), feature flag, minimum app version, component type, data endpoint, cache policy, quota budget, Lite behaviour, safety rules, expiry, and kill switch. Host validates every slot definition before rendering; invalid or unknown definitions are ignored silently, never crash, never blank a section.

### 2. Server-driven feature manifest
1. One small JSON manifest from backend, for example GET /api/mobile/manifest with version and ETag. It lists enabled features, slot placements, component definitions, flags, remote config values, minimum app version, and deferred module references.
2. Cached on phone. App sends manifest version or ETag on open and on push invalidation only. Unchanged returns 304 or tiny delta. Changed returns only the difference where possible.
3. No polling. Manifest check rides on the normal open delta sync, or on an FCM push that says manifest changed. Background requests remain zero.
4. Signed and validated: manifest is schema validated, size capped, component types allowlisted, URLs restricted to MiddleSchools and approved hosts, text sanitised, no arbitrary code, no arbitrary JavaScript, no WebView skin for a feature that should be native.
5. Rollback: previous good manifest kept on phone. Bad manifest falls back to previous or to built-in Phase 1 features. Feature flag off removes the slot instantly on next manifest delta, no APK update needed.
6. Audience targeting in manifest: school, class, premium, badge, admin, age band, app version, and percentage rollout, evaluated on server where possible so students do not download definitions they cannot use.

Example manifest entry, illustrative only:
```json
{
  "version": 42,
  "features": [
    {
      "id": "exam-countdown",
      "flag": "exam_countdown",
      "minAppVersion": "1.0.0",
      "slots": [
        {"slot": "home-card", "order": 20, "component": "countdown",
         "data": "/api/exams/countdown", "cacheMinutes": 360},
        {"slot": "menu", "order": 60, "component": "menu-row",
         "label": "Exam Countdown", "icon": "calendar", "opens": "full-screen"}
      ]
    }
  ]
}
```

### 3. Approved generic component library renderer
The host ships a renderer for approved generic components. A future feature is described as data using these components, so it looks native, uses the same design system, logo, theme, and accessibility, with no new permanent native skin.
1. Card: title, subtitle, image, badge, progress, action buttons.
2. List: rows with avatar or icon, title, subtitle, trailing badge or chevron, pagination, pull refresh, empty and error states.
3. Form: text, number, select, date, toggle, image pick through host media picker, validation messages, offline queue submit.
4. Poll: question, options, vote, results bars, expiry, one vote rules, batched vote write.
5. Countdown: target date Africa/Lagos, days hours minutes, reminder toggle, local ticking on phone with zero network.
6. Gallery: image grid, viewer through host media viewer, R2 direct, small preview first, auto-download and save-to-gallery settings respected.
7. Web-safe content: sanitised rich text, headings, lists, links to approved hosts, embedded image. No scripts, no arbitrary HTML, no popup ads.
8. Action buttons: primary, secondary, danger, with host actions only: open slot screen, open chat, follow, like, join, pay through existing Flutterwave flow, share, report, block.
9. Header, tabs, search bar, filter chips, timetable grid, leaderboard rows, price row, and empty state, all from the same library.
Renderer rules: every component inherits white and black design with yellow, red and green touches, no blue design, no emoji icons, text-first loading, data saver respected, video autoplay ON mobile data compressed where video exists, safeguarding report and block paths where user content exists.

### 4. Feature flags, remote config, deferred modules
1. Feature flags gate every slot feature: off, internal only, percentage rollout, school by school, premium only, full on. Kill switch removes a broken future feature without an app update.
2. Remote config tunes order, labels, limits, cache minutes, and rollout without a rebuild.
3. Deferred module download: a heavy future feature, for example Marketplace image tools or Tutoring whiteboard, can be a deferred Flutter module or asset pack downloaded on first open, Wi-Fi preferred, size shown before download, cached after. Students who never open it never download its weight. This keeps install size Lite.
4. Deferred module is still a feature-host component: spec first, manifest entry, flag, quota budget, signature check, version match with host, and removal through Storage Manager.

### 5. Quota and Lite accounting for future features
1. Manifest: small, target under 20KB compressed, cached, ETag or version delta, checked only on app open delta sync or push invalidation. No polling, no background knock, no per-slot request for empty slots.
2. Slot data: cache-first, pagination, delta sync, batched writes, indexed backend queries, no whole-table scans. Countdown ticks locally. Poll results refresh on open or push, not by polling.
3. Media: R2 direct with cache headers, small preview first, compressed upload, auto-download settings respected.
4. Example maths: adding Exam Countdown to 1,000 students costs one tiny manifest delta per student on next open, plus one cached countdown data read per student per few hours, instead of 1,000 APK downloads and a Play Store or manual reinstall cycle. That is the convenience and the quota saving.
5. Every future feature spec review must state: manifest size added, requests per active user per day, rows read on hot path, background requests (must be zero), deferred download size if any, and data cost on mobile data.

### 6. Worked examples: appears without APK rebuild
1. Exam Countdown: server adds manifest entry, home card slot shows countdown card, menu slot shows Exam Countdown row, full screen slot renders countdown component plus list of exam dates. No new native skin, no APK rebuild.
2. Polls: chat action slot gains Send poll, composer opens form component, chat renders poll component, results update by delta sync and push. Host enforces friends-only DM and safeguarding.
3. Marketplace: menu slot and tab slot entry appear for approved schools, full screen slot renders gallery plus list plus price rows, profile action slot gains Sell item, form component creates listing, payment reuses existing Flutterwave component. Heavy image tools arrive as deferred module only for sellers.
4. Quiz of the Day, Tutoring, Certificates, School Shop, Alumni Mentors: same pattern, slot plus generic components plus backend feature service, each specified before deploy.

### 7. Honest limits
1. Truly new native hardware or codec needs an app update: new camera mode, new audio codec, Bluetooth, NFC, new call engine, new encryption primitive, or a new Android permission cannot be invented by manifest.
2. A future feature that needs a primitive outside the catalogue below needs one host update to add that primitive once, then every later feature can reuse it from server. The catalogue is deliberately exhaustive and pre-included to make this rare.
3. Manifest must never become a back door for arbitrary code, unsafe web content, popup ads, or bypassing safeguarding, premium, payment validation, or encryption key rules.
4. Backend feature service still must be built and deployed under feature-host rules. Server-driven UI removes the APK rebuild, not the backend work or the spec.


## Correction: feature-host system, not native-compiled in the usual sense
Zenas rule, clarified 2026-12-25 evening: we are not creating a native-compiled mobile application like a normal app where every screen and interaction is permanently baked in and every new capability needs a native rebuild. The mobile app is a feature-host spec system. The host is the specialization of what the app UI and interaction system supports: a renderer plus capability primitives plus slots plus manifest. Features are capabilities described to the host. The host renders them.
Future feature-host capabilities are capabilities not supported by the current host that would otherwise require changes to the native Android app and a rebuild before they can work. Therefore they must be pre-included in the host from the start, even when not needed now, because they might be needed later. Example Zenas gave: long-press a post to copy its text. If copy, long-press and text selection were not folded into the feature-host, adding them later needs a native rebuild. If the primitives are already in the host, a later feature simply declares copyable text in its spec and it works, no rebuild, no new permanent native skin.
Rule: unlimited UI functionality primitives. If a UI interaction, layout, input, gesture, device capability or presentation type can reasonably be imagined for a student social app, the host ships the primitive now, dormant and invisible until a feature spec uses it. Dormant primitive costs install size once, zero quota, zero background requests, zero data until used. Missing primitive costs a full rebuild later. Pre-inclusion is the cheaper and more convenient road.
Every primitive below is a feature-host component with a contract: id, props from manifest or feature spec, events back to feature, accessibility label, theme inheritance (white and black main, yellow red green touches, no blue design, no emoji icons), Lite behaviour, quota (zero background, batched or delta where it writes), safety, and failure state. Unknown or unsupported primitive in a manifest is ignored or rendered as safe fallback, never crash, never blank section.

### Primitive catalogue: text and content
1. `text`: plain text, sizes, weights, colour roles, alignment, max lines, ellipsis, selectable flag.
2. `rich-text`: bold, italic, underline, links to approved hosts, mentions, hashtags, line breaks, lists, sanitised, no scripts.
3. `copyable-text`: long-press to copy, text selection handles, select all, copy to clipboard, share selected text, copied toast. Applies to posts, messages, captions, notes, any text a feature marks copyable. Respect privacy: encrypted message copy stays on device, never sent to server.
4. `heading`, `caption`, `label`, `badge`, `status-chip`: status values such as online, premium, verified, pending, expired, with colour role and icon name.
5. `key-value-row`: label and value pairs for profile, settings, payment receipt, timetable detail.
6. `divider`, `spacer`, `section-header`: layout separation with size tokens.
7. `avatar`, `icon`, `image`, `gallery`, `carousel`: R2 direct, small preview first, cache, auto-download and save-to-gallery settings, viewer with pinch zoom.
8. `video`: autoplay ON mobile data compressed low-quality start (Zenas rule), controls, mute, fullscreen, progress, thumbnail, size warning in data saver.
9. `audio-player`, `voice-note`: play, pause, seek, speed, waveform, compressed opus, cache.
10. `table`, `chart`, `timeline`, `leaderboard`, `countdown`, `progress-bar`, `progress-ring`, `rating-stars`, `empty-state`, `error-state`, `loading-state`, `skeleton`: data presentation for results, giveaway, exams, analytics, any future feature.

### Primitive catalogue: actions and navigation
11. `button`: primary, secondary, danger, ghost, text button, loading and disabled states.
12. `icon-button`, `floating-action-button`, `chip-button`, `segmented-control`, `tabs`, `accordion`, `stepper`, `breadcrumb`.
13. `menu`, `context-menu`, `long-press-menu`: menu items with icon, label, danger flag, badge, enabled flag. Long-press on post, message, profile, media, comment opens declared actions such as copy, share, save, report, block, pin, edit, delete own.
14. `bottom-sheet`, `dialog`, `alert-dialog`, `confirmation-dialog`, `full-screen-dialog`, `toast`, `snackbar`, `banner`: host-presented, theme and back behaviour consistent.
15. `share-sheet`, `clipboard`, `deep-link`, `open-external`: approved hosts only, share text, image, link, post, profile.
16. `feed`, `list`, `grid`, `masonry-grid`, `horizontal-scroll`, `sticky-header`, `pull-to-refresh`, `infinite-scroll`: pagination, cache-first, delta, empty and error states built in.

### Primitive catalogue: forms and input
17. `form`: fields, sections, submit, offline queue, validation summary, dirty state, draft persistence.
18. Field types: `text-field`, `multiline-field`, `password-field`, `email-field`, `phone-field`, `number-field`, `search-field`, `otp-field`, `pin-field`, `select`, `multi-select`, `radio-group`, `checkbox`, `toggle`, `slider`, `range-slider`, `date-picker`, `time-picker`, `date-time-picker`, `colour-picker` limited to approved palette, `rating-input`, `tag-input`, `mention-input`, `emoji-free-sticker-picker` using premium stickers not emoji icons.
19. `validation`: required, length, pattern, range, match, server error mapping, inline messages, submit disabled until valid where declared.
20. `search-filter-sort`: search bar, filter chips, sort menu, recent searches, saved filters, debounced, cached results.

### Primitive catalogue: gestures and interaction
21. Gestures: tap, double tap, long-press, swipe left, swipe right, swipe to dismiss, drag, drag to reorder, pull to refresh, pinch to zoom, pan, fling, edge swipe back. Each declared in spec with action, haptic, and accessibility alternative for students who cannot perform the gesture.
22. `haptics`: light, medium, success, warning, error patterns, respects system setting.
23. `animation`: fade, slide, scale, shared element, shimmer, respects reduce-motion accessibility setting, never blink or redraw to loading.

### Primitive catalogue: device capabilities
24. `camera`, `gallery-picker`, `file-picker`, `document-picker`, `audio-record`, `video-record`: permission prompt primitive first, compression, R2 upload, safeguarding scan path where user media exists.
25. `biometric-auth`, `device-authentication`: fingerprint, face, device PIN fallback, for app lock, payment confirm, sensitive settings. Never stores biometric data.
26. `location`, `maps`: permission prompt, approximate or precise, map pins, directions link, school location only with consent, never track students in background.
27. `calendar`: add event, reminder, timetable export, exam dates, Africa/Lagos.
28. `contacts-picker`: invite friends with consent, never upload whole address book.
29. `notifications`: local notification, push notification types, notification actions, badge count, quiet hours, per-feature toggles in settings slot.
30. `qr-scan`, `qr-generate`: scan code, generate code for profile, invite, event check-in, payment reference.
31. `payment-sheet`: Flutterwave flow host, amount, purpose, duration, validation server-side before entitlement or tracking link, receipt key-value row, failed or cancelled gives no entitlement.
32. `signature-pad`, `drawing-canvas`, `whiteboard`: draw, undo, clear, export image, tutoring and assignment use.
33. `permission-prompt`: camera, microphone, location, notifications, storage, contacts, each with plain reason, allow, deny, settings link, feature degrades safely if denied.
34. `persistence`: local storage key-value, secure storage for tokens and keys, cache database, draft storage, offline queue, storage manager, clear cache, export and delete own data. Encryption keys never overwritten, dropped or rotated.
35. `background-task`: only declared, bounded, battery aware work such as queued upload on Wi-Fi. Never polling, never background tracking.

### Host versioning and capability negotiation
1. Host declares capability version and primitive catalogue version, for example host 1.0, primitives 1.0, each primitive id with its own version.
2. On open delta sync, app sends host version, primitive versions summary, app version, platform, and feature flags state in one small header or body field. No extra request.
3. Server manifest replies only with features and primitives this host supports. Unsupported feature is withheld, or sent with safe fallback component, or marked requires update with plain message. Never send a feature that will crash or blank.
4. Capability negotiation is per primitive: feature spec declares required primitives and minimum versions. Host checks before rendering. Missing primitive disables that feature only, neighbours keep working.
5. New primitive added in a host update becomes reusable by every later feature from server, no per-feature rebuild. Primitive catalogue is append-only: never remove or rename a primitive, deprecate with fallback so old manifests keep working.
6. Manifest and primitive definitions are signed, schema validated, size capped, allowlisted. No arbitrary code, no arbitrary JavaScript, no bypass of safeguarding, premium, payment validation, or encryption key rules.
7. Quota: negotiation rides on open delta sync, manifest cached, ETag delta, push invalidation only, zero background polling. Dormant primitives make zero requests.

## Frontend feature-host components (44)

### Host Shell [Phase 1]
- Component id: `host-shell`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: app start, deep link, push tap.
- Outputs: navigation stack, theme, session gate.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Auth and Session [Phase 1]
- Component id: `auth`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: email, password, school, class.
- Outputs: session token, current user, landing Home.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Home Feed [Phase 1]
- Component id: `home`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: delta cursor, pagination cursor.
- Outputs: posts, stories row, sponsored card.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### School Community [Phase 1]
- Component id: `school`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: school id, delta cursor.
- Outputs: members, announcements, posts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Class Community [Phase 1]
- Component id: `class`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: school and class id.
- Outputs: timetable, class posts, assignments.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Chats List [Phase 1]
- Component id: `chats-list`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: delta cursor.
- Outputs: conversations, unread, Assistant pinned.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Chat Conversation E2E [Phase 3]
- Component id: `chat-conversation`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: conversation id, ciphertext, keys from keystore.
- Outputs: decrypted bubbles, ticks, typing.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Friends [Phase 1]
- Component id: `friends`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: delta cursor.
- Outputs: suggestions, requests, friends.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Profile [Phase 1]
- Component id: `profile`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: user handle.
- Outputs: profile, badge, pinned post, posts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Stories [Phase 2]
- Component id: `stories`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: story id.
- Outputs: viewer, reply, like, viewers.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Search [Phase 2]
- Component id: `search`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: query, tab.
- Outputs: people, schools, clubs, posts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Notifications [Phase 2]
- Component id: `notifications`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: delta cursor.
- Outputs: notification list, unread count.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Create Post [Phase 2]
- Component id: `create-post`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: text, media, audience, poll, tags.
- Outputs: post id, upload progress.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Post and Comments [Phase 2]
- Component id: `post-comments`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: post id, comment text.
- Outputs: comments, reactions, share, save.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Assistant [Phase 2]
- Component id: `assistant`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: question, media.
- Outputs: answer, temp media link handling.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Premium [Phase 2]
- Component id: `premium`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: plan, payment reference.
- Outputs: entitlement, badge, expiry.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Clubs and Societies [Phase 2]
- Component id: `clubs`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: club id, join request.
- Outputs: club feed, roles, members.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Notes Library [Phase 2]
- Component id: `notes-library`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: subject, exam, year.
- Outputs: PDF list, download with size warning.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Weekly Giveaway [Phase 2]
- Component id: `giveaway`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: launch flag.
- Outputs: Top 20, winners after launch only.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Promote [Phase 2]
- Component id: `promote`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: purpose, days, creative, payment.
- Outputs: promoted card, aggregate analytics.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Settings [Phase 2]
- Component id: `settings`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: lite, privacy, notification choices.
- Outputs: saved preferences, support call.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Call Screen [Phase 3]
- Component id: `call-screen`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: call id, peer, media tracks.
- Outputs: ringing, voice, video, add participant.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### School Events [Phase 2]
- Component id: `school-events`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: school id.
- Outputs: events, reminders.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Timetable [Phase 2]
- Component id: `timetable`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: class id, term.
- Outputs: lessons, reminders.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Polls [Future]
- Component id: `polls`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: question, options, vote.
- Outputs: results, expiry.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Quizzes [Future]
- Component id: `quizzes`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: quiz id, answers.
- Outputs: score, leaderboard, explanation.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Exam Countdown [Future]
- Component id: `exam-countdown`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: exam, date.
- Outputs: days left, study reminders.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Marketplace Future [Future]
- Component id: `marketplace`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: listing, photos, price.
- Outputs: listings, seller chat entry.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Tutoring Future [Future]
- Component id: `tutoring`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: subject, tutor, slot.
- Outputs: booking, session entry.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Ads Client [Phase 2]
- Component id: `ads-client`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: placement, context.
- Outputs: Advertisement Sponsored card only.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Media Viewer [Phase 1]
- Component id: `media-viewer`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: media url, type.
- Outputs: image, video autoplay compressed, save.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Offline Queue UI [Phase 1]
- Component id: `offline-queue-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: queued actions.
- Outputs: pending, sent, failed states.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Data Saver UI [Phase 1]
- Component id: `data-saver-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: data mode.
- Outputs: auto-download, video quality rules.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Storage Manager [Phase 2]
- Component id: `storage-manager`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: cache categories.
- Outputs: sizes, clear cache, downloads.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### App Update [Phase 2]
- Component id: `app-update`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: installed version.
- Outputs: update prompt, debug or release channel.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Crash and Errors UI [Phase 2]
- Component id: `crash-errors-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: sanitised error batch.
- Outputs: admin only App errors view.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Feature Flags Client [Phase 1]
- Component id: `feature-flags-client`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: flag keys.
- Outputs: enabled features per user.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Remote Config Client [Phase 1]
- Component id: `remote-config-client`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: config version.
- Outputs: lite limits, endpoints, messages.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Localization [Future]
- Component id: `localization`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: language code.
- Outputs: translated strings, Lagos time formats.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Accessibility [Phase 1]
- Component id: `accessibility`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: font scale, contrast, screen reader.
- Outputs: accessible labels, large text.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Backup and Restore UI [Future]
- Component id: `backup-restore-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: backup choice.
- Outputs: restore status, key backup status.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Device Management UI [Future]
- Component id: `device-management-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: device list.
- Outputs: revoke device, active sessions.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Safeguarding and Reporting UI [Phase 1]
- Component id: `safeguarding-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: report reason, block choice.
- Outputs: report sent, blocked list.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Verification UI [Phase 2]
- Component id: `verification-ui`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: school proof choice.
- Outputs: verification status.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

## Backend feature-host components (49)

### API Gateway and Routing [Phase 1]
- Component id: `api-gateway`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: HTTPS request, auth token.
- Outputs: routed feature response, safe error shape.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Auth Service [Phase 1]
- Component id: `auth-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: credentials, registration data.
- Outputs: session, user record, school and class binding.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Users and Profile Service [Phase 1]
- Component id: `users-profile-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: profile fields, avatar media.
- Outputs: public profile, badge state.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Posts Service [Phase 1]
- Component id: `posts-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: post text, media keys, audience.
- Outputs: post record, feed eligibility.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Feed Algorithm [Phase 2]
- Component id: `feed-algorithm`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: user, school, engagement signals.
- Outputs: ranked Home, chronological School and Class.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Stories Service [Phase 2]
- Component id: `stories-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: story media.
- Outputs: story record, 24h expiry, viewers.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Comments and Reactions [Phase 1]
- Component id: `comments-reactions`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: post id, comment, reaction.
- Outputs: comment record, batched counts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Friends Service [Phase 1]
- Component id: `friends-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: friend request, accept, decline.
- Outputs: friend graph, suggestions.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### School and Class Communities [Phase 1]
- Component id: `communities-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: school, class, membership.
- Outputs: community feed, members, roles.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Messages E2E Service [Phase 3]
- Component id: `messages-e2e-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: ciphertext only, wraps, recovery copies.
- Outputs: stored ciphertext, delivery state, keys never overwritten.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Key Backup and Recovery Service [Phase 3]
- Component id: `key-backup-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: encrypted backup, peer recovery copy.
- Outputs: restore material, additive only.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Media Service R2 [Phase 1]
- Component id: `media-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: compressed upload.
- Outputs: R2 object key, direct cached URL.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Notifications Service [Phase 2]
- Component id: `notifications-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: event, recipient.
- Outputs: in-app notification, unread delta.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Push Service FCM [Phase 2]
- Component id: `push-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: device token, event.
- Outputs: push wake for message, call, mention only.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Calls Signaling [Phase 3]
- Component id: `calls-signaling`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: call invite, answer, decline.
- Outputs: RealtimeKit session, ringing state.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Payments Service Flutterwave [Phase 2]
- Component id: `payments-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: payment reference, webhook.
- Outputs: verified entitlement, receipt state.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Premium Entitlement [Phase 2]
- Component id: `premium-entitlement`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: verified payment, expiry.
- Outputs: blue badge, premium features, stacking.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Ads Service [Phase 2]
- Component id: `ads-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: placement request.
- Outputs: sponsored card config, aggregate counts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Promote Service [Phase 2]
- Component id: `promote-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: promotion, purpose, payment.
- Outputs: promoted timeline, aggregate analytics only.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Giveaway Service [Phase 2]
- Component id: `giveaway-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: points events, launch flag.
- Outputs: Top 20 with exclusions, draw after launch.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Notes Library Service [Phase 2]
- Component id: `notes-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: subject, exam, year.
- Outputs: verified PDF metadata, download URL.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Clubs Service [Phase 2]
- Component id: `clubs-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: club, role, join request.
- Outputs: club feed, privacy-filtered members.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Assistant Service [Phase 2]
- Component id: `assistant-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: question, temp media.
- Outputs: answer, 24h wipe, isolated history.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Search Service [Phase 2]
- Component id: `search-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: query, tab.
- Outputs: indexed people, schools, clubs, posts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Moderation and Safeguarding [Phase 1]
- Component id: `moderation-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: report, keyword signals.
- Outputs: queue metadata, block, ban decision support.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### School Verification Service [Phase 2]
- Component id: `verification-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: verification claim.
- Outputs: pending, approved, rejected status.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Timetable Service [Phase 2]
- Component id: `timetable-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: class, term, lessons.
- Outputs: timetable, reminder events.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Events Service [Phase 2]
- Component id: `events-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: school event data.
- Outputs: events, reminders.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Polls Service [Future]
- Component id: `polls-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: poll, vote.
- Outputs: results.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Quizzes Service [Future]
- Component id: `quizzes-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: quiz, answers.
- Outputs: score, explanations.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Exam Countdown Service [Future]
- Component id: `exam-countdown-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: exam dates.
- Outputs: countdown, reminders.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Marketplace Service Future [Future]
- Component id: `marketplace-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: listing, moderation state.
- Outputs: listings, aggregate views.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Tutoring Service Future [Future]
- Component id: `tutoring-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: tutor, slot, booking.
- Outputs: booking, session link.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Delta Sync Service [Phase 1]
- Component id: `sync-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: sync versions, cursor.
- Outputs: only changed records, badges, unread.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Cache Policy and CDN Headers [Phase 1]
- Component id: `cache-policy`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: asset type.
- Outputs: cache headers, R2 direct delivery.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Offline Queue Reconciliation [Phase 1]
- Component id: `offline-queue-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: batched queued actions.
- Outputs: applied, duplicate-safe results.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Batching Service [Phase 1]
- Component id: `batching-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: likes, views, typing, receipts batch.
- Outputs: one write set, counts.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Analytics Service [Future]
- Component id: `analytics-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: aggregate events only.
- Outputs: counts, never student names to advertisers.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Feature Flags Service [Phase 1]
- Component id: `feature-flags-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: user, app version.
- Outputs: enabled flags.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Remote Config Service [Phase 1]
- Component id: `remote-config-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: app version.
- Outputs: lite limits, kill switches.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### A/B Testing [Future]
- Component id: `ab-testing`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: experiment, variant.
- Outputs: assignment, aggregate result.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Localization Service [Future]
- Component id: `localization-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: language.
- Outputs: string bundles.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Accessibility Preferences Service [Future]
- Component id: `accessibility-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: preferences.
- Outputs: synced accessibility settings.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Backup and Restore Service [Future]
- Component id: `backup-restore-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: encrypted backup.
- Outputs: restore metadata, never key overwrite.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Device Management Service [Future]
- Component id: `device-management-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: device token, session.
- Outputs: active devices, revoke.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### App Update Service [Phase 2]
- Component id: `app-update-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: version, channel.
- Outputs: latest debug or release info.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Crash and Error Service [Phase 2]
- Component id: `crash-error-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: sanitised batched errors.
- Outputs: admin only viewer data, pruned.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Rate Limit and Abuse Service [Phase 1]
- Component id: `rate-limit-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: request metadata.
- Outputs: allow, throttle, safe error.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

### Audit Log Service [Future]
- Component id: `audit-log-service`
- Feature-host contract: plugs into host shell (frontend) or API gateway (backend) through declared interface only; no direct reach into another feature internals; can be fixed, disabled by flag, or replaced without breaking neighbours.
- Inputs: admin action.
- Outputs: immutable audit metadata.
- Quota: zero background polling; delta sync and pagination where lists exist; batched writes; cache-first reads; push wake only for real events; no whole-table scans on hot paths; indexed queries.
- Lite: small payloads, compressed media, text-first on weak network, offline queue where writes exist, data saver respected, video autoplay ON mobile data compressed where video exists.
- Safety: under-18 safeguarding, no nudity, report and block paths where user content exists, encryption keys never overwritten, no em dash, Africa/Lagos time.

## Phases
Phase 1 core host and features: host shell with all pre-placed generic slots empty, server-driven feature manifest client with cache and delta, approved generic component library renderer, auth, Home, School, Class, Chats list, Friends, Profile, media viewer, offline queue, data saver, flags, remote config, accessibility, safeguarding UI, API client, cache and sync, icon, GitHub Actions debug APK. Slots and manifest must ship in Phase 1 even while empty, or future features will need the rebuild they exist to prevent.
Phase 2: Stories, Search, Notifications, Create Post full, Post and Comments, Assistant, Premium, Clubs, Notes, Giveaway, Promote, Settings full, Events, Timetable, Verification, Ads client, Storage Manager, App Update, Crash and Errors.
Phase 3 hardest: E2E chat parity with key backup and peer recovery, premium calls with full-screen FCM ringing like WhatsApp.
Future, specified now, built only on Zenas direction: Polls, Quizzes, Exam Countdown, Marketplace, Tutoring, Localization expansion, A/B testing, Backup and Restore expansion, Device Management, Analytics expansion.

## Deployment checklist (feature-host)
1. Component spec exists in this file and matches the build.
2. Inputs, outputs, flag, quota effect, Lite behaviour, and failure behaviour reviewed.
3. Neighbour components regression checked.
4. No em dash in built files or app text.
5. Ads remain on unless Zenas directs otherwise; ads only inside sponsored card.
6. Encryption keys untouched by the change.
7. Debug APK first; release AAB later; Play Store only when Zenas directs.
8. Future feature check: can it ship by manifest delta into a pre-placed slot using approved generic components? If yes, no APK rebuild. If it needs new native hardware, codec, permission, or component type, say so plainly and batch it into one host update.
9. Manifest check: size capped, schema validated, allowlisted components only, cached with ETag or version delta, no polling, rollback to previous good manifest, kill switch tested.


## Email linking component (2026-12-28)
- Feature-host component: `email-linking`, backend service plus Login
  forgot-password form slot. Flag state: on when Cloudflare secrets
  BREVO_API_KEY and SENDER_API_TOKEN are present; absent secret means
  that provider silently does not send and neighbours keep working.
- Brevo no-reply sender noreply@mail.middleschools.vodrond.space is
  forgot/reset password (8 digit code for mobile plus one-time
  link for PWA, 30 minute expiry) AND new-account email
  confirmation (6-digit code, hashed at rest, 30 minute expiry,
  5 attempts, resend rate limited 3/hour per email, generic
  response that never reveals whether an account exists).
- Confirmation is the same simple code flow on both surfaces:
  Brevo emails the 6-digit code, the student types it into the
  distinct Confirm your email section in the mobile app or the
  PWA. No confirmation link, no deep link, nothing to copy from
  a link. Resend invalidates the old code.
- Unverified handling: new accounts keep working while
  unconfirmed (banner/section with resend, Continue never locks
  out). Accounts that existed before confirmation launched are
  grandfathered as confirmed (email_confirm_required defaults 0)
  and are never asked to confirm.
- Sender no-reply sender noreply@mail.middleschool2.vodrond.space is
  security (new sign-in, password changed/reset), Premium expiry,
  Weekly Giveaway win/PIN-arrived (PIN itself never in email), and
  payment validation (Premium and Promote, only after server-side
  Flutterwave verification; failed/cancelled sends nothing).
- No-reply means no mailbox or replies are expected. API keys live
  only in Cloudflare secrets, never repo, PWA or APK. D1 email_events
  idempotency refs and counters cap Brevo at 290/day and Sender at
  14,500/month, inside free limits. Zero background requests; email
  sends only on the named user/payment/draw event. Encryption keys
  and backups are untouched by password reset. Ads stay on.
