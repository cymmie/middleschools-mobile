import '../feed/feed_screen.dart';

/// Approved Class (ui-approved/class): the class community.
/// Class header with clickable Classmates, Become Class Rep
/// when the class has no rep, assignment card, exact composer
/// types Announcement / Assignment / Lesson update / Study
/// material, and class posts in server order with Promote and
/// Advertisement cards inserted like Home, all in FeedScreen.
/// Post three-dot menu: own Promote / Edit / Share / Save /
/// Pin / Delete, others Share / Save / Report (see
/// post_card.dart).
///
/// Correction 2 (Zenas, 2026-12-30): Class is different from
/// My Classes. The Mon-Fri timetable is NOT here; it belongs
/// to My Classes (side menu, SCHOOL LIFE), which shows your
/// class plus the whole week's timetable like the PWA. See
/// timetable.dart and MyClassesScreen in menu_screens.dart.
class ClassScreen extends FeedScreen {
  const ClassScreen({super.key}) : super(scope: 'class', title: 'Class');
}
