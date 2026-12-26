import '../feed/feed_screen.dart';

/// Approved Class (ui-approved/class): class header (no Join/Follow
/// - students are auto joined from their class on signup),
/// timetable, assignment, create-post tiles and class posts, all
/// from the real class feed in FeedScreen.
class ClassScreen extends FeedScreen {
  const ClassScreen({super.key}) : super(scope:'class', title:'Class');
}
