# Giveaway exclusion build170 checks
Root cause: exclusion was exact-name SQL only; Mercy personal email not excluded, whitespace/name variants slip through, no JS defense filter.
Fix: stable identity (official/Premium IDs, official + Zenas/Mercy personal emails), normalized name SQL + JS isGiveawayExcluded on board/winners/draw pool, PWA client filter + renumber, points never deleted. Ads untouched ON.
Zent Zad: Premium badge (paid verified_until) is separate from school verification queue (school_verifications pending, teacher/class rep approves). Queue waiting does not undo Premium; not auto-approved. Label clarified to Students awaiting school verification.
Tests: giveaway-exclusion-build170 9/9; full backend 50/50 files three consecutive runs; zero em dashes.
Proof owed: deploy after build169, live Giveaway names read full list, Mercy absent, renumbered; mobile inherits server board, no rebuild.
