# Expo icon redo checks - evidence before release, no publish
Icons: Ionicons glyphs from @expo/vector-icons bundled as subset font
(assets/fonts/Ionicons.ttf, 53KB, 153 glyphs). No Expo build, no
Expo API, no Expo credentials. Login section kept as approved.
1 Like heart-outline / heart filled red when liked
2 Comment chatbubble-outline
3 Share arrow-redo-outline (flip trick removed)
4 Bookmark bookmark-outline, bell notifications-outline + red dot
5 Search search-outline, ellipsis-horizontal post menu
6 Bottom nav home-outline, school building, people-outline Class,
  chatbubble-ellipses-outline Chats + red dot, person-circle-outline
  Profile; selected filled in pale-yellow pill, bold label, yellow bar
7 Clubs grid 2-col exact: search rounded-rect + black options button,
  five dot chips fit, pastel art tiles flask/newspaper/happy/football/
  chatbubbles/sparkles/settings/musical-notes, members people-outline,
  yellow Join pill, mint Joined checkmark-circle-outline
8 Section title one line, subtitle wraps two lines, no truncation cut
9 Every Material Icons.* reference replaced (368 call sites, 17 files)
10 Screenshot harness loads Ionicons font so goldens show real glyphs
11 Clubs evidence data mirrors approved names/descriptions/members
12 Analyze/test/screenshot in CI; publish step gated, Zenas approves
    side-by-side sheets before any release
