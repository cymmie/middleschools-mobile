import '../feed/feed_screen.dart';

/// Approved School (ui-approved/school): cover header with
/// clickable Schoolmates and online counts, Share only (no
/// Join/Follow - students are auto joined from their school on
/// signup), exact composer types Announcement / News updates /
/// Event / Activity, school posts in server order with Promote
/// and Advertisement cards inserted like Home, all in FeedScreen.
class SchoolScreen extends FeedScreen {
  const SchoolScreen({super.key}) : super(scope:'school', title:'School');
}
