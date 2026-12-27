# Corrections 7-8 checks (2026-12-27, added to the six)

7. Like realtime, no refresh: root cause was every post action
   calling the feed load() with the loading state, so one Like
   refreshed every post. Like is now optimistic in place (heart
   and count change on tap, server reconciles, failure reverts),
   comment Like likewise. Only delete/report notify the parent,
   and the feed then merges silently: loading state only on the
   very first load, PostCards keyed by post id so scroll and
   media survive, Firebase push events trigger silent background
   sync. No reload, no blink, no scroll jump.
8. Create Post separate from Create Story: root cause was Your
   Story opening CreatePostScreen in story mode, showing the full
   post composer under a Create Story title. New media-only
   CreateStoryScreen (lib/features/stories/create_story_screen.dart):
   pick Picture or Video directly from media, preview, Post Story,
   posted exactly like the PWA ({type:'Story', scope:'home',
   text:'', imageKey}). No text box, no Study Group / Achievement /
   Ask / Tag Friend, no scope dropdown. CreatePostScreen story
   mode removed.
   Home bubble: black round Create Post button (58px, yellow plus)
   floating bottom-right above the bottom navigation, where Zenas
   circled, Home only, opens Create Post. School/Class keep their
   scoped composer.

Evidence harness: screenshot_test home golden now renders the
bubble in real FeedScreen shell chrome; new create-story golden
beside create-post. test/correction8_test.dart proves: Like count
8 to 9 in place with zero feed refetch; bubble bottom-right above
nav opens Create Post; Your Story opens media-only Create Story
with no post machinery.

Evidence before release. No release published in this correction.
Real-phone proof still needed after approval/release: Like on a
real post without refresh, bubble tap, story picture/video post.
