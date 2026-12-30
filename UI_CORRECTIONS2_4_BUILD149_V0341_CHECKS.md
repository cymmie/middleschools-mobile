# Corrections 2-4, build149 + v0.3.41 checks

Held locally. Nothing pushed, deployed or released. This batch also carries the held Promote sponsored-card fix (Correction 1 of this round) in build149/v0.3.41+44.

## Correction 2, mobile profile lines
- Own and visitor profile: full name, school alone (full line, wraps), class alone, Saki, Oyo State alone.
- Badge, Admin pill, Premium crown, cover class chip, stats and buttons preserved. Empty school/class drops only its own line.

## Correction 3, PWA video pause
- Feed video pauses below 60 percent visibility with finer observer thresholds; chat/story/loop videos pause fully offscreen; tab hidden, pagehide, section detach and viewer cover pause keyed videos; live call tiles excluded.

## Correction 4, per-user auto-resume, PWA and mobile
- Position saved per signed-in account plus stable video identity, on that device/browser. Restore seeks to saved place; finished, near-end or near-start restarts. Signed out saves nothing; no cross-account leak. Data Saver poster/tap and autoplay rules preserved on both surfaces.
- Limit: resume is device-local per account; it does not sync across devices or between PWA and mobile.

## Tests
- PWA: 30/30 test files pass; new tests/video-pause-resume.test.js 49/49; node --check clean; zero em dash in changed shipped files.
- Mobile: full CI Flutter list 332/332; new profile_header_video_resume_test.dart 13/13; analyze changed files no errors; zero em dash.
- Build149 zip: 115 files, 6,469,382 bytes, SHA-256 95ae22a575b20e9f0f932382a63e6e66614512c3e15fe99d66c5a75828c036f9; build149 markers verified inside, build148 markers absent in checked files.

## Owed
Approval, then browser deploy build149 + bulk release v0.3.41 same signing together, then live PWA check and real-phone proof: profile lines with long school name, PWA scroll-past pause, resume on both surfaces, account switch isolation, Data Saver on/off.
