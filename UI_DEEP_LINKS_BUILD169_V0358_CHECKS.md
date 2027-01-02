# Deep links build169 + v0.3.58 checks
Routes audited existing: /invite/@username, /p/<share-code>, /u/@username, ?clubpost=<id> (parser only, manifest cannot filter query, opens PWA unless path route).
Android: autoVerify intent filters invite/p/u, assetlinks.json package com.middleschools.app permanent SHA256.
Cold start getInitialLink, warm onNewIntent, logged-out pending in prefs opens after login, invite ref sent on signup then cleared, unknown safe Home, foreign/http rejected.
Rebuild needed: yes, native manifest/channel cannot be declared to installed app; this build adds primitive for future routes.
Phone proof owed: tap each link from WhatsApp with app installed, logged in/out, and without app PWA fallback.
