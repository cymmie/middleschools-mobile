import '../feed/feed_screen.dart';

/// Approved School (ui-approved/school): cover header with members
/// and online counts, Share only (no Join/Follow - students are
/// auto joined from their school on signup), create-post chips and
/// school posts, all from the real school feed in FeedScreen.
class SchoolScreen extends FeedScreen {
  const SchoolScreen({super.key}) : super(scope:'school', title:'School');
}
