import '../feed/feed_screen.dart';

/// Approved Class (ui-approved/class): class header with
/// clickable Classmates, Become Class Rep when the class has no
/// rep, Mon-Fri timetable (only the rep adds/edits, bulk save),
/// assignment, exact composer types Announcement / Assignment /
/// Lesson update / Study material, and class posts in server
/// order with Promote and Advertisement cards inserted like
/// Home, all in FeedScreen. Post three-dot menu: own Promote /
/// Edit / Share / Save / Pin / Delete, others Share / Save /
/// Report (see post_card.dart).
class ClassScreen extends FeedScreen {
  const ClassScreen({super.key}) : super(scope:'class', title:'Class');
}
