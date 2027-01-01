import 'dart:async';
import 'package:flutter/material.dart';
import '../../host/expo_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import '../../host/api_client.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';
import '../post/post_card.dart';
import '../stories/stories_screen.dart';
import '../create_post/create_post_screen.dart';
import '../profile/profile_screen.dart';
import '../menu/menu_screens.dart' show PremiumScreen;
import '../chats/chats_screen.dart' show DmScreen;
import '../stories/create_story_screen.dart';
import '../../host/push_calls.dart';
import '../../host/realtime.dart';
import '../../host/cache_sync.dart';

export '../class/timetable.dart' show timetableDays, timetableForDay;

/// Real feed for home, school and class scopes from /api/posts.
/// Stories on home from /api/stories. Advertisement Sponsored card
/// inside feed, never popup. Adsterra Smart Link opens only when
/// the student taps Learn More inside this same card; placement
/// is unchanged and it never auto-opens or pops up.
///
/// Premium approved layout (ui-approved/home, school, class):
/// warm white background, 12px gutters, tight 12px card spacing,
/// white 20px-radius cards with layered soft shadow (MsCard /
/// msCardDecoration), Nunito hierarchy - 900 headings, 800 names,
/// 600 body, muted 12.5 meta lines.

/// Silent-sync merge that never reshuffles what is on screen:
/// posts already visible keep their exact relative order (their
/// data is refreshed in place), deleted posts drop out, and each
/// genuinely new post is inserted just before the first visible
/// post that follows it in the server order (or at the end).
/// The server order itself is never re-sorted on the client:
/// Home ranking is the per-user algorithm in GET /api/posts,
/// School/Class are server chronological with pinned first, and
/// Promote/Advertisement cards are inserted slots, not a sort.
List<dynamic> mergeFeedOrder(List<dynamic> visible,
    List<dynamic> incoming) {
  String idOf(dynamic e) => '${(e as Map)['id'] ?? ''}';
  final fresh = {for (final e in incoming) idOf(e): e};
  final merged = [for (final e in visible)
    if (fresh.containsKey(idOf(e))) fresh[idOf(e)]];
  final visibleIds = visible.map(idOf).toSet();
  for (var i = 0; i < incoming.length; i++) {
    final e = incoming[i];
    if (visibleIds.contains(idOf(e))) continue;
    // First later server post that is already visible anchors it.
    var anchor = -1;
    for (var j = i + 1; j < incoming.length; j++) {
      final idx = merged.indexWhere((m) => idOf(m) == idOf(incoming[j]));
      if (idx >= 0) { anchor = idx; break; }
    }
    if (anchor >= 0) { merged.insert(anchor, e); }
    else { merged.add(e); }
  }
  return msDedupePosts(merged);
}

/// Delta merge: new posts front (after pinned), compact updates
/// applied in place, deleted removed. Silent sync never refetches
/// the whole feed and never reshuffles visible order.
List<dynamic> mergeDeltaFeed(List<dynamic> visible, Map delta) {
  final deleted = {for (final id in (delta['deletedIds'] as List? ?? [])) '$id'};
  final out = [for (final e in visible)
    if (!deleted.contains('${(e as Map)['id']}')) Map<String,dynamic>.from(e)];
  final byId = {for (final e in out) '${e['id']}': e};
  for (final raw in (delta['updates'] as List? ?? [])) {
    final u = Map<String,dynamic>.from(raw as Map);
    final old = byId['${u['id']}'];
    if (old == null) continue;
    old['text'] = u['text']; old['image'] = u['image'];
    old['poster'] = u['poster']; old['pinned'] = u['pinned'];
    old['likes'] = u['likes']; old['comments'] = u['comments'];
    old['liked'] = u['liked']; old['myReaction'] = u['myReaction'];
    // Correction 6: owner-only view count rides the delta.
    if (u.containsKey('views')) old['views'] = u['views'];
    if (u.containsKey('shares')) {
      old['shares'] = u['shares']; old['shareCount'] = u['shareCount'];
    }
    if (u['authorAvatar'] != null && old['author'] is Map) {
      (old['author'] as Map)['avatar'] = u['authorAvatar'];
    }
  }
  final fresh = [for (final e in (delta['posts'] as List? ?? []))
    if (!byId.containsKey('${(e as Map)['id']}')) e];
  final pinned = out.where((e) => e['pinned'] == true).toList();
  final rest = out.where((e) => e['pinned'] != true).toList();
  return msDedupePosts([...pinned, ...fresh, ...rest]);
}

/// Correction 4 Promote duplicate helpers, mirroring the
/// worker/PWA: text identity ignores a leading "Promoted:"
/// prefix, case and punctuation; media identity ignores the
/// /media/ prefix, query and Lite variant suffix.
String msFeedTextKey(dynamic text)=>'${text ?? ''}'.toLowerCase()
  .replaceFirst(RegExp(r'^\s*promoted\s*[:\-]\s*'),'')
  .replaceAll(RegExp(r'[^a-z0-9]+'),' ').trim()
  .replaceAll(RegExp(r'\s+'),' ');
String msFeedMediaKey(Map e){
  final raw='${e['creative'] ?? e['image'] ?? ''}';
  return raw.split('?').first.replaceFirst(RegExp(r'^/media/'),'')
    .replaceFirst(RegExp(r'\.lite-[a-z0-9]+\.[a-z0-9]+$',
      caseSensitive:false),'');
}
String msFeedAuthorName(Map e){
  final author=e['author'];
  return '${e['name'] ?? (author is Map ? author['name'] : null) ?? ''}';
}
bool msIsPromoteCopyPost(Map e)=>msFeedAuthorName(e)=='Promote' &&
  RegExp(r'^\s*promoted\s*:',caseSensitive:false)
    .hasMatch('${e['text'] ?? ''}');

/// Correction 6: one card per post id, first server
/// occurrence wins. Duplicate rows (algorithm draw, cache
/// plus delta) shared one ValueKey and made the list jump
/// and loop around post 3 instead of scrolling to the top.
/// Correction 4: a separate Promote copy post never shows in
/// a feed - the pinned MiddleSchools original shows once and
/// the Promote sponsored card promotes that original. Exact
/// official duplicates keep the pinned one, then MiddleSchools
/// over Premium over Promote. Student posts are never deduped
/// against each other, and no post data is deleted.
List<dynamic> msDedupePosts(List<dynamic> posts){
  const officials=['MiddleSchools','MiddleSchools Premium','Promote'];
  final rows=[for(final e in posts) if(e is Map && '${e['id'] ?? ''}'.isNotEmpty) e];
  final originalText=<String>{}, originalExact=<String>{};
  for(final e in rows){
    if(msFeedAuthorName(e)=='Promote') continue;
    final t=msFeedTextKey(e['text']);
    if(t.isEmpty) continue;
    if(t.length>=30) originalText.add(t);
    originalExact.add('$t|${msFeedMediaKey(e)}');
  }
  final officialBest=<String,Map>{};
  int rankOf(Map e)=>(e['pinned']==true?0:10)+
    officials.indexOf(msFeedAuthorName(e));
  for(final e in rows){
    if(!officials.contains(msFeedAuthorName(e))) continue;
    final t=msFeedTextKey(e['text']);
    if(t.isEmpty) continue;
    final key='$t|${msFeedMediaKey(e)}';
    final prev=officialBest[key];
    if(prev==null || rankOf(e)<rankOf(prev)) officialBest[key]=e;
  }
  final seen=<String>{}; final out=<dynamic>[];
  for(final e in posts){
    if(e is! Map){ out.add(e); continue; }
    final id='${e['id'] ?? ''}';
    if(id.isNotEmpty && seen.contains(id)) continue;
    final name=msFeedAuthorName(e), t=msFeedTextKey(e['text']);
    final exact='$t|${msFeedMediaKey(e)}';
    if(name=='Promote' && (msIsPromoteCopyPost(e) ||
        (t.isNotEmpty &&
          (originalExact.contains(exact) ||
           originalText.contains(t))))) continue;
    if(t.isNotEmpty && officials.contains(name)){
      final best=officialBest[exact];
      if(best!=null && !identical(best,e)) continue;
    }
    if(id.isNotEmpty) seen.add(id);
    out.add(e);
  }
  return out;
}
/// Correction 6/7: a silent sync must never reshuffle or
/// prepend while the student is scrolled down reading.
/// The new server order is held and applied when they
/// return to the top (or pull-refresh, which is explicit).
bool msShouldDeferFeedUpdate({required bool silent,
    required double scrollOffset,bool isScrolling=false})=>
  silent && (scrollOffset>0.5 || isScrolling);
/// While deferred, visible cards still get fresh counts
/// in place: same ids, same order, same scroll position.
List<dynamic> msRefreshVisibleFeedData(List<dynamic> visible,
    List<dynamic> incoming){
  final fresh={for(final e in incoming)
    if(e is Map) '${e['id'] ?? ''}':e};
  return [for(final e in visible)
    if(e is Map && fresh.containsKey('${e['id'] ?? ''}'))
      fresh['${e['id'] ?? ''}'] else e];
}

/// Whether an incoming server sequence replaces the visible order
/// wholesale instead of merging into it. Silent syncs merge (no
/// reshuffle while reading) ONLY within the same feed epoch: the
/// server sequence is a per-user rotating sequential-probability
/// draw per epoch, so when the epoch rolls over the new sequence
/// must be adopted or the rotation never reaches the phone (the
/// old merge froze the first-load order for the whole session,
/// pull-to-refresh included). Explicit loads always adopt.
/// School/Class send no epoch and keep merging as before.
bool shouldAdoptFeedOrder({required bool silent,
    required bool hasPosts, required int? visibleEpoch,
    required int? incomingEpoch}) =>
  !silent || !hasPosts ||
  (incomingEpoch != null && visibleEpoch != null &&
   incomingEpoch != visibleEpoch);

/// Promote and Advertisement are separate slots, never the
/// same slot and never back to back (Zenas 2026-12-30: the
/// Promote card and an Advertisement card were split adjacent
/// in School/Class). The old adjacent pair is split apart
/// with real posts between them, at the same overall density
/// as before: Promote after the 2nd post, Advertisement
/// after the 4th, Promote after the 6th, Advertisement
/// after the 8th, alternating in Home, School and Class
/// alike. Ads stay ON: when no eligible promotion is left
/// for a Promote slot, that slot shows the Advertisement
/// card instead, still separated from the next Advertisement
/// slot by real posts. A short feed (under 2 posts) gets
/// exactly one card at the end, Promote when one is
/// eligible, otherwise Advertisement, never both stacked.
bool promoteSlotAfter(int postIndex) =>
    postIndex >= 1 && (postIndex - 1) % 4 == 0;
bool sponsoredSlotAfter(int postIndex) =>
    postIndex >= 3 && (postIndex - 3) % 4 == 0;
/// Back-compat name: the Promote slot.
bool feedSlotAfter(int postIndex) => promoteSlotAfter(postIndex);

/// The one-card-per-slot plan for a feed page. afterIndex is
/// the post index the card follows; -1 means the end of a
/// short feed. kind is 'promote' or 'sponsored'; promoIndex
/// is the nth eligible promotion for a Promote slot. No two
/// entries share an afterIndex, and consecutive entries are
/// always separated by real posts, so a Promote card and an
/// Advertisement card can never sit adjacent.
List<({int afterIndex, String kind, int promoIndex})>
    msFeedCardSlots({required int postCount, required int promoCount}) {
  if (postCount < 2) {
    return [
      (afterIndex: -1,
       kind: promoCount > 0 ? 'promote' : 'sponsored',
       promoIndex: 0)
    ];
  }
  final out = <({int afterIndex, String kind, int promoIndex})>[];
  for (var i = 0; i < postCount; i++) {
    if (promoteSlotAfter(i)) {
      final promoIndex = (i - 1) ~/ 4;
      out.add((afterIndex: i,
        kind: promoIndex < promoCount ? 'promote' : 'sponsored',
        promoIndex: promoIndex));
    } else if (sponsoredSlotAfter(i)) {
      out.add((afterIndex: i, kind: 'sponsored', promoIndex: -1));
    }
  }
  return out;
}
/// Promote sequence for one feed page: slot n shows the nth
/// eligible promotion and never cycles, so the same promoted
/// card is not repeated anywhere in the same feed page
/// (correction 4). The sequence is preserved across silent
/// syncs (fetched once, never reshuffled in background).
Map<String,dynamic>? promotedForSlot(List<dynamic> promoted, int slot) =>
  slot<0 || slot>=promoted.length ? null
    : Map<String,dynamic>.from(promoted[slot] as Map);

/// Build159: an internal promotion is NOT suppressed just
/// because its original post is also in the organic feed.
/// That suppression hid every student promotion whose post was
/// in the feed, so promoting showed nothing at all on mobile
/// or PWA. The sponsored card is the promotion display; the
/// organic original stays once, the Promote copy post still
/// never shows, and each promotion appears once per page in
/// its separated slot. Backend order puts the viewer's own /
/// newest promotion first, house promotions after it. The
/// eligible list is still frozen mid-scroll so a silent sync
/// cannot insert a tall card under the student's finger; a
/// promotions-domain signal recomputes it at the top.
bool msIsOfficialPromotion(Map raw)=>
  raw['official_promotion']==true ||
  '${raw['promo_id'] ?? ''}'=='seed-promote-premium' ||
  '${raw['name'] ?? ''}'=='MiddleSchools' ||
  '${raw['name'] ?? ''}'=='MiddleSchools Premium';
List<dynamic> msEligiblePromoted(List<dynamic> promoted,
    List<dynamic> posts){
  final seenPromos=<String>{}, seenPosts=<String>{},
    seenContent=<String>{};
  final out=<dynamic>[];
  for(final raw in promoted){
    if(raw is! Map) continue;
    final promoId='${raw['promo_id'] ?? ''}';
    if(promoId.isNotEmpty && seenPromos.contains(promoId)) continue;
    final postId='${raw['post_id'] ?? ''}';
    if(postId.isNotEmpty && seenPosts.contains(postId)) continue;
    final t=msFeedTextKey(raw['text'] ?? raw['promo_text']);
    final content=t.isEmpty?'':'$t|${msFeedMediaKey(raw)}';
    if(content.isNotEmpty && seenContent.contains(content)) continue;
    if(promoId.isNotEmpty) seenPromos.add(promoId);
    if(postId.isNotEmpty) seenPosts.add(postId);
    if(content.isNotEmpty) seenContent.add(content);
    out.add(raw);
  }
  return out;
}

/// Promote profile Posts (v0.3.43): the official Promote
/// account carries other accounts' promotions, so its own
/// /api/users/:id/posts list is empty and the profile said
/// "No posts yet" even while the Mercy creator promotion and
/// the MiddleSchools Premium promotion were active in Home.
/// The profile now shows the active promotions Promote
/// carries, as the same PromotedCard used in feeds (real
/// counts, Premium Get Verified, Like/Share only there).
///
/// Backend contract, both shapes accepted so either side can
/// land first:
/// 1. /api/users/:id/posts (or posts/promoted embedded in
///    /api/users/:id) returns promoted entries, either
///    promo-shaped like /api/promoted (promo_id, post_id,
///    kind, name, text, image/creative, likes, comments,
///    shares, myReaction, official_promotion,
///    premium_promotion, promote_account_id) or post-shaped
///    (id, text, image, author{id,name,avatar,school,
///    class_level}, counts) flagged promoted/is_promoted or
///    carrying a promotion{...} map. A post-shaped entry
///    authored by someone other than Promote under Promote's
///    posts is a carried promotion by definition.
/// 2. Fallback/merge source: GET /api/promoted, the active
///    promotions list the feeds already use. Entries carried
///    by a different promote_account_id are excluded, except
///    official house promotions (an older backend carried
///    the Premium seed on the Premium account itself).
/// Expired/ended/paused promotions never show. The same
/// promotion arriving from both sources, a Promote copy post
/// and the pinned original all collapse to one card; no post
/// data is deleted, display only.
bool msPromotionIsActive(Map raw) {
  if (raw['active'] == false || raw['is_active'] == false ||
      raw['isActive'] == false) return false;
  final status = msPromoString(raw,
      const ['status', 'state', 'promotion_status', 'promo_status'])
      .toLowerCase();
  const inactive = {'expired', 'ended', 'cancelled', 'canceled',
    'rejected', 'paused', 'completed', 'inactive', 'deleted',
    'removed', 'pending', 'scheduled', 'draft'};
  if (inactive.contains(status)) return false;
  DateTime? when(List<String> keys) {
    for (final key in keys) {
      final v = raw[key];
      if (v is num) {
        return DateTime.fromMillisecondsSinceEpoch(
            v < 100000000000 ? (v * 1000).toInt() : v.toInt());
      }
      if (v is String && v.trim().isNotEmpty) {
        final parsed = DateTime.tryParse(v.trim());
        if (parsed != null) return parsed;
        final epoch = int.tryParse(v.trim());
        if (epoch != null) {
          return DateTime.fromMillisecondsSinceEpoch(
              epoch < 100000000000 ? epoch * 1000 : epoch);
        }
      }
    }
    return null;
  }
  final now = DateTime.now();
  final ends = when(const ['expires_at', 'expiresAt', 'ends_at',
    'endsAt', 'end_at', 'endAt', 'expiry']);
  if (ends != null && !ends.isAfter(now)) return false;
  final starts = when(const ['starts_at', 'startsAt', 'start_at',
    'startAt']);
  if (starts != null && starts.isAfter(now)) return false;
  return true;
}

/// True when an entry from a posts list is a promoted entry
/// rather than an ordinary post by the profile owner.
bool msIsPromotedEntry(Map raw) {
  if (raw['promoted'] == true || raw['is_promoted'] == true ||
      raw['isPromoted'] == true ||
      raw['official_promotion'] == true ||
      raw['premium_promotion'] == true) return true;
  if (raw['promotion'] is Map || raw['promo'] is Map) return true;
  if (msPromoString(raw, const ['promo_id', 'promoId']).isNotEmpty) {
    return true;
  }
  if (msPromoString(raw, const ['post_id', 'postId']).isNotEmpty &&
      msPromoString(raw, const ['kind']).isNotEmpty) return true;
  final type = '${raw['type'] ?? ''}'.toLowerCase();
  if (type == 'promoted' || type == 'promotion') return true;
  if (msIsPromoteCopyPost(raw)) return true;
  return false;
}

/// One promoted entry, either contract shape, normalized to
/// the /api/promoted shape PromotedCard renders. Null when
/// the entry carries nothing displayable.
Map<String, dynamic>? msNormalizePromotedEntry(Map raw,
    {String promoteAccountId = ''}) {
  final nested = raw['promotion'] is Map
      ? Map<String, dynamic>.from(raw['promotion'] as Map)
      : raw['promo'] is Map
          ? Map<String, dynamic>.from(raw['promo'] as Map)
          : const <String, dynamic>{};
  dynamic pick(String key) => raw[key] ?? nested[key];
  String str(List<String> keys) {
    for (final key in keys) {
      final v = pick(key);
      if (v == null) continue;
      final s = '$v'.trim();
      if (s.isNotEmpty && s != 'null') return s;
    }
    return '';
  }
  final author = raw['author'] is Map
      ? Map<String, dynamic>.from(raw['author'] as Map)
      : const <String, dynamic>{};
  String authorStr(List<String> keys) {
    for (final key in keys) {
      final v = author[key];
      if (v == null) continue;
      final s = '$v'.trim();
      if (s.isNotEmpty && s != 'null') return s;
    }
    return '';
  }
  final promoId = str(const ['promo_id', 'promoId']);
  var postId = str(const ['post_id', 'postId', 'original_post_id',
    'originalPostId']);
  // Post-shaped promoted entry: its own id is the original.
  // A Promote copy post's id is the copy, never the original,
  // so it stays empty and merges by content instead.
  if (postId.isEmpty && author.isNotEmpty &&
      !msIsPromoteCopyPost(raw)) {
    postId = str(const ['id']);
  }
  final business = str(const ['business', 'business_name']);
  var name = authorStr(const ['name']);
  if (name.isEmpty) {
    name = str(const ['original_name', 'author_name', 'name']);
  }
  // A Promote copy post names Promote, not the original
  // author; leave the name empty so a duplicate from
  // /api/promoted fills the real author in during the merge.
  if (name == 'Promote' && msIsPromoteCopyPost(raw)) name = '';
  var text = str(const ['text', 'promo_text', 'promoText', 'body']);
  text = text.replaceFirst(
      RegExp(r'^\s*promoted\s*[:\-]\s*', caseSensitive: false), '');
  final image = str(const ['creative', 'image', 'media_url',
    'mediaUrl', 'media']);
  if (text.isEmpty && image.isEmpty && business.isEmpty) return null;
  var kind = str(const ['kind']).toLowerCase();
  if (kind != 'internal' && kind != 'external') {
    kind = postId.isNotEmpty || name.isNotEmpty
        ? 'internal' : 'external';
  }
  // Build164 ghost guard: deleted original, no card.
  if (kind == 'internal' && (postId.isEmpty || name.isEmpty)) {
    return null;
  }
  final premium = pick('premium_promotion') == true ||
      pick('premiumPromotion') == true ||
      name == 'MiddleSchools Premium' ||
      promoId == 'seed-promote-premium';
  final official = pick('official_promotion') == true ||
      pick('officialPromotion') == true || premium ||
      name == 'MiddleSchools';
  int? count(List<String> keys) {
    for (final key in keys) {
      final v = pick(key);
      if (v is num) return v.toInt();
      if (v is String && v.trim().isNotEmpty) {
        final parsed = int.tryParse(v.trim());
        if (parsed != null) return parsed;
      }
    }
    return null;
  }
  final likes = count(const ['likes', 'like_count', 'likeCount']);
  final comments =
      count(const ['comments', 'comment_count', 'commentCount']);
  final shares = count(const ['shares', 'share_count', 'shareCount']);
  final carrier = str(const ['promote_account_id', 'promoteAccountId']);
  return {
    if (promoId.isNotEmpty) 'promo_id': promoId,
    'kind': kind,
    'purpose': str(const ['purpose']).isEmpty
        ? 'visibility' : str(const ['purpose']),
    if (postId.isNotEmpty) 'post_id': postId,
    'author_id': authorStr(const ['id', 'uid', 'user_id']).isNotEmpty
        ? authorStr(const ['id', 'uid', 'user_id'])
        : str(const ['author_id', 'authorId', 'uid']),
    'name': name,
    'avatar': authorStr(const ['avatar']).isNotEmpty
        ? authorStr(const ['avatar'])
        : str(const ['avatar', 'author_avatar']),
    'school': authorStr(const ['school']).isNotEmpty
        ? authorStr(const ['school']) : str(const ['school']),
    'class_level': authorStr(const ['class_level', 'classLevel'])
            .isNotEmpty
        ? authorStr(const ['class_level', 'classLevel'])
        : str(const ['class_level', 'classLevel']),
    'text': text,
    'image': image,
    if (business.isNotEmpty) 'business': business,
    if (str(const ['promo_text', 'promoText']).isNotEmpty)
      'promo_text': str(const ['promo_text', 'promoText']),
    if (str(const ['link_url', 'linkUrl', 'link']).isNotEmpty)
      'link_url': str(const ['link_url', 'linkUrl', 'link']),
    if (str(const ['whatsapp', 'whatsapp_number']).isNotEmpty)
      'whatsapp': str(const ['whatsapp', 'whatsapp_number']),
    'promote_account_id':
        carrier.isNotEmpty ? carrier : promoteAccountId,
    if (official) 'official_promotion': true,
    if (premium) 'premium_promotion': true,
    if (pick('is_mine') == true) 'is_mine': true,
    if (count(const ['starts_at', 'startsAt', 'promotedAt']) != null)
      'starts_at': count(const ['starts_at', 'startsAt', 'promotedAt']),
    if (likes != null) 'likes': likes,
    if (comments != null) 'comments': comments,
    if (shares != null) 'shares': shares,
    'myReaction': pick('myReaction') ?? pick('my_reaction'),
    if (str(const ['friendStatus', 'author_friend_status',
        'friend_status']).isNotEmpty)
      'friendStatus': str(const ['friendStatus',
        'author_friend_status', 'friend_status']),
    if (pick('liked') is bool) 'liked': pick('liked'),
  };
}

/// The Promote profile's promotion cards: profile-posts
/// promoted entries merged with the /api/promoted fallback,
/// active only, carried by Promote, newest first so a
/// promotion just made is at the top, each once.
List<Map<String, dynamic>> msPromoteProfilePromotions({
  List<dynamic> profileEntries = const [],
  List<dynamic> promotedFallback = const [],
  String promoteAccountId = '',
}) {
  final out = <Map<String, dynamic>>[];
  String contentKey(Map e) {
    final t = msFeedTextKey(e['text'] ?? e['promo_text']);
    return t.isEmpty ? '' : '$t|${msFeedMediaKey(e)}';
  }
  void add(Map<String, dynamic> entry) {
    Map<String, dynamic>? existing;
    for (final e in out) {
      final samePromo = '${entry['promo_id'] ?? ''}'.isNotEmpty &&
          entry['promo_id'] == e['promo_id'];
      final samePost = '${entry['post_id'] ?? ''}'.isNotEmpty &&
          entry['post_id'] == e['post_id'];
      final sameContent = contentKey(entry).isNotEmpty &&
          contentKey(entry) == contentKey(e);
      if (samePromo || samePost || sameContent) {
        existing = e;
        break;
      }
    }
    if (existing == null) {
      out.add(entry);
      return;
    }
    // Same promotion from the other source: fill gaps only,
    // so real counts/names already shown never regress.
    for (final kv in entry.entries) {
      final current = existing[kv.key];
      final empty = current == null ||
          (current is String && current.trim().isEmpty);
      if (empty && kv.value != null &&
          !(kv.value is String && kv.value.trim().isEmpty)) {
        existing[kv.key] = kv.value;
      }
    }
    if (entry['official_promotion'] == true) {
      existing['official_promotion'] = true;
    }
    if (entry['premium_promotion'] == true) {
      existing['premium_promotion'] = true;
    }
  }
  for (final raw in profileEntries) {
    if (raw is! Map || !msPromotionIsActive(raw)) continue;
    final authorName = msFeedAuthorName(raw);
    // Under Promote's posts, another author's post is a
    // carried promotion; Promote's own plain post is not.
    if (!msIsPromotedEntry(raw) &&
        (authorName.isEmpty || authorName == 'Promote')) {
      continue;
    }
    final entry = msNormalizePromotedEntry(raw,
        promoteAccountId: promoteAccountId);
    if (entry != null) add(entry);
  }
  for (final raw in promotedFallback) {
    if (raw is! Map || !msPromotionIsActive(raw)) continue;
    final entry = msNormalizePromotedEntry(raw,
        promoteAccountId: promoteAccountId);
    if (entry == null) continue;
    final carrier = '${entry['promote_account_id'] ?? ''}';
    if (carrier.isNotEmpty && promoteAccountId.isNotEmpty &&
        carrier != promoteAccountId &&
        entry['official_promotion'] != true) {
      continue;
    }
    add(entry);
  }
  int starts(Map e) => (e['starts_at'] as num?)?.toInt() ?? 0;
  final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
  indexed.sort((a, b) {
    final byStarts = starts(b.$2).compareTo(starts(a.$2));
    return byStarts != 0 ? byStarts : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

/// Ordinary posts left for the Promote profile once its
/// promotions are cards: promoted entries, Promote copy
/// posts and originals already shown as a promotion drop
/// out, so nothing appears twice. Display only.
List<dynamic> msPromoteProfilePosts(
    List<dynamic> posts, List<dynamic> promotions) {
  final promoPostIds = {for (final e in promotions)
    if (e is Map && '${e['post_id'] ?? ''}'.isNotEmpty)
      '${e['post_id']}'};
  final promoContent = {for (final e in promotions)
    if (e is Map && msFeedTextKey(e['text']).isNotEmpty)
      '${msFeedTextKey(e['text'])}|${msFeedMediaKey(e)}'};
  final promoTexts = {for (final e in promotions)
    if (e is Map && msFeedTextKey(e['text']).length >= 30)
      msFeedTextKey(e['text'])};
  return [
    for (final e in msDedupePosts(posts))
      if (e is Map &&
          !msIsPromotedEntry(e) &&
          !msIsPromoteCopyPost(e) &&
          !promoPostIds.contains('${e['id'] ?? ''}') &&
          !promoContent.contains(
              '${msFeedTextKey(e['text'])}|${msFeedMediaKey(e)}') &&
          !promoTexts.contains(msFeedTextKey(e['text'])))
        e
  ];
}


/// Stable feed item height (Home loop root fix, 2027-01-01).
///
/// Root cause: offscreen feed cards are disposed and recreated
/// on scroll-back. A recreated card starts at its loading
/// height (unknown picture aspect defaults to a 4/5 frame,
/// unknown video aspect to 16/9, counts/views lines absent),
/// then grows or collapses to the real height when media
/// loads. That height change above the viewport shifts every
/// offset below it, so scrolling back up traps the student
/// around the same posts: the loop Zenas reported again after
/// the remembered-aspect fix, because aspect memory is
/// session-only, is never learned when a card is scrolled past
/// before its picture finishes loading, and does not cover
/// video, Promote or Advertisement cards at all.
///
/// Fix: remember the tallest measured height of each feed item
/// (per item identity and card width) and reserve it as a
/// minimum height on every recreation. A recreated card can
/// therefore never collapse below the height it already had,
/// so scroll offsets cannot cycle. Heights persist on device
/// (bounded, zero network) so the first scroll-back after an
/// app restart is stable too.
class MsStableFeedItem extends StatefulWidget {
  final String stableId;
  final Widget child;
  const MsStableFeedItem({super.key, required this.stableId,
      required this.child});
  static final Map<String, double> _heights = {};
  static bool _restoreStarted = false;
  static bool _saveQueued = false;
  static double? rememberedHeight(String id, double width) =>
      _heights['$id@${width.round()}'];
  static void rememberHeight(String id, double width, double height) {
    if (height <= 0 || width <= 0) return;
    final key = '$id@${width.round()}';
    final old = _heights[key] ?? 0;
    if (height <= old + 0.5) return;
    _heights[key] = height;
    while (_heights.length > 300) {
      _heights.remove(_heights.keys.first);
    }
    if (_saveQueued) return;
    _saveQueued = true;
    scheduleMicrotask(() async {
      _saveQueued = false;
      try { await LocalCache.put('feed_item_heights', _heights); }
      catch (_) {}
    });
  }
  static void restoreOnce() {
    if (_restoreStarted) return;
    _restoreStarted = true;
    () async {
      try {
        final raw = await LocalCache.get('feed_item_heights');
        if (raw is Map) {
          raw.forEach((k, v) {
            final h = (v as num?)?.toDouble();
            if (h != null && h > 0) _heights['$k'] = h;
          });
        }
      } catch (_) {}
    }();
  }
  @override State<MsStableFeedItem> createState() =>
      _MsStableFeedItemState();
}
class _MsStableFeedItemState extends State<MsStableFeedItem> {
  final _key = GlobalKey();
  double _width = 0;
  @override void initState() {
    super.initState();
    MsStableFeedItem.restoreOnce();
  }
  void _measure() {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    MsStableFeedItem.rememberHeight(
        widget.stableId, _width, box.size.height);
  }
  @override Widget build(BuildContext c) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return LayoutBuilder(builder: (c, constraints) {
      _width = constraints.maxWidth;
      final remembered = MsStableFeedItem.rememberedHeight(
          widget.stableId, _width);
      return ConstrainedBox(
        key: _key,
        constraints: BoxConstraints(minHeight: remembered ?? 0),
        child: widget.child,
      );
    });
  }
}

class FeedScreen extends StatefulWidget {
  final String scope; final String title;
  const FeedScreen({super.key, required this.scope, required this.title});
  @override State<FeedScreen> createState()=>_FeedScreenState();
}
class _FeedScreenState extends State<FeedScreen> {
  List<dynamic> posts=[]; List<dynamic> stories=[];
  int? _feedEpoch; static int _refreshCount=0;
  List<dynamic> promoted=[]; bool _promotedTried=false;
  List<dynamic> visiblePromoted=[]; bool _promotedFrozen=false;
  bool _feedScrolling=false;
  bool loading=true; String? error;
  Map<String,dynamic>? community;
  StreamSubscription<Map<String,dynamic>>? _pushSub;
  bool _stale=false;
  final _scroll=ScrollController();
  // Server order held while reading below the top
  // (corrections 6/7); applied on return to the top.
  List<dynamic>? _pendingPosts;
  List<dynamic>? _pendingPromoted;
  int get _tabIndex=>widget.scope=='school'?1:widget.scope=='class'?2:0;
  @override void initState(){super.initState();load();
    // Correction 7 realtime: Firebase push syncs the visible
    // feed silently. No refresh, no blink, no scroll jump.
    // A hidden visited tab never refetches on push (three feeds
    // reloading per event burned quota); it marks itself stale
    // and delta-syncs once when the student returns to it.
    // Chat/call pushes never reload a feed.
    _pushSub=PushCalls.events.stream.listen((d){
      final kind='${d['kind'] ?? ''}';
      if(kind=='message'||kind=='group_message'||kind=='call') return;
      // Realtime domain signals: only feed domains delta-sync
      // a feed. A chats/notifications/friends flip must not
      // refetch posts.
      final domain=d['domain'];
      if(domain is String && !realtimeDomainRefreshesFeed(domain)) return;
      if(shellTab.value!=_tabIndex){ _stale=true; return; }
      load(silent:true, refreshPromoted:domain=='promotions');
    });
    shellTab.addListener(_onShellTab);
    shellTabReselect.addListener(_onReselect);
    _scroll.addListener(_onFeedScroll);}
  void _applyPendingAtTop(){
    if(!_scroll.hasClients || _feedScrolling) return;
    if(_scroll.offset>0.5) return;
    final pending=_pendingPosts;
    final pendingPromoted=_pendingPromoted;
    if(pending==null && pendingPromoted==null) return;
    _pendingPosts=null; _pendingPromoted=null;
    if(mounted) setState((){
      if(pending!=null) posts=pending;
      if(pendingPromoted!=null) visiblePromoted=pendingPromoted;
    });
  }
  void _onFeedScroll()=>_applyPendingAtTop();
  void _onShellTab(){
    if(shellTab.value==_tabIndex && _stale){
      _stale=false; load(silent:true, refreshPromoted:true);
    }
  }
  bool _reselectRefreshing=false;
  /// Second tap on the already-open tab (Zenas 2027-01-01):
  /// go back up to the starting point of the posts and
  /// auto-refresh itself, exactly like pull-to-refresh
  /// (Home rotates with the latest post front; School/Class
  /// reload latest first). Tapping Home from another section
  /// only switches tab, as before.
  void _onReselect(){
    if(shellTabReselect.value.tab!=_tabIndex) return;
    if(_scroll.hasClients && _scroll.offset>0){
      final ms=(_scroll.offset/4).clamp(250,600).round();
      _scroll.animateTo(0,duration:Duration(milliseconds:ms),
        curve:Curves.easeOut);
    }
    if(_reselectRefreshing) return;
    _reselectRefreshing=true;
    load(pullRefresh:true,refreshPromoted:true)
      .whenComplete(()=>_reselectRefreshing=false);
  }
  @override void dispose(){
    shellTab.removeListener(_onShellTab);
    shellTabReselect.removeListener(_onReselect);
    _scroll.removeListener(_onFeedScroll);
    _scroll.dispose();
    _pushSub?.cancel();super.dispose();}
  Future<void> load({bool silent=false,
      bool pullRefresh=false, bool refreshPromoted=false}) async {
    final hadPostsAtStart=posts.isNotEmpty;
    if(!silent && posts.isEmpty) setState((){loading=true;error=null;});
    try {
      if(posts.isEmpty){
        final cached=await LocalCache.get('feed_${widget.scope}');
        if(cached is List && cached.isNotEmpty){
          posts=msDedupePosts(cached); if(mounted) setState(()=>loading=false);
        }
      }
      // Strict refresh rule: every explicit pull-to-refresh sends
      // a fresh nonce, server returns a new sequence immediately
      // with latest front. Initial load and every other
      // non-silent load send no nonce, so HTTP/CDN caching
      // and the etag cache can work (problem 15). Silent
      // sync is delta only: since + known ids, new/updates/
      // deleted, no full feed, no reshuffle.
      final since=posts.fold<int>(0,(m,e){
        final t=((e as Map)['createdAt'] as num?)?.toInt() ?? 0;
        return t>m?t:m;});
      final useDelta=silent && posts.isNotEmpty && since>0;
      final path=useDelta
        ? '/api/posts?scope=${widget.scope}&since=$since&known=${Uri.encodeQueryComponent(posts.map((e)=>'${(e as Map)['id']}').join(','))}'
        : '/api/posts?scope=${widget.scope}${pullRefresh && widget.scope=='home' ? '&refresh=${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}x${++_refreshCount}' : ''}';
      final r=await ApiClient.instance.getJson(path) as Map;
      List<dynamic> nextPosts;
      if(useDelta && r['delta']==true){
        nextPosts=mergeDeltaFeed(posts,Map<String,dynamic>.from(r));
      } else {
        final incoming=msDedupePosts((r['posts'] as List?) ?? []);
        final incomingEpoch=(r['feedEpoch'] as num?)?.toInt();
        // Server order is adopted as sent: Home is the
        // algorithm/FYP/latest mix, School/Class latest at
        // the top. The phone never re-sorts either scope.
        nextPosts=shouldAdoptFeedOrder(silent:silent,
              hasPosts:posts.isNotEmpty,visibleEpoch:_feedEpoch,
              incomingEpoch:incomingEpoch)
          ? incoming : mergeFeedOrder(posts,incoming);
        if(incomingEpoch!=null) _feedEpoch=incomingEpoch;
      }
      nextPosts=msDedupePosts(nextPosts);
      final offset=_scroll.hasClients ? _scroll.offset : 0.0;
      if(msShouldDeferFeedUpdate(silent:silent,
          scrollOffset:offset,isScrolling:_feedScrolling) &&
          posts.isNotEmpty){
        // Reading below the top: hold the new order, refresh
        // visible counts in place, scroll stays exactly put
        // and post 1 stays reachable (corrections 6/7).
        _pendingPosts=nextPosts;
        posts=msRefreshVisibleFeedData(posts,nextPosts);
      } else {
        _pendingPosts=null;
        posts=nextPosts;
      }
      await LocalCache.put('feed_${widget.scope}',nextPosts);
      // Promote rotation: fetch on first load, explicit reload,
      // pull-refresh, returning to a stale tab, and on the
      // realtime promotions domain (a promotion just made on
      // either surface). Never on ordinary silent sync.
      if(!_promotedTried || !silent || refreshPromoted){
        _promotedTried=true;
        try { final pr=await ApiClient.instance.getJson('/api/promoted');
          promoted=((pr as Map)['promoted'] as List?) ?? [];
        } catch(_){}
      }
      // Freeze the eligible Promote sequence mid-scroll so a
      // tall card never inserts under the student's finger.
      // First load, pull-refresh and a promotions signal at
      // the top recompute it; a signal while reading below
      // the top is held and applied on return to the top.
      if(!_promotedFrozen || pullRefresh || !hadPostsAtStart ||
          (refreshPromoted && offset<=0.5)){
        visiblePromoted=msEligiblePromoted(promoted,nextPosts);
        _pendingPromoted=null;
        _promotedFrozen=true;
      } else if(refreshPromoted){
        _pendingPromoted=msEligiblePromoted(promoted,nextPosts);
      }
      if (widget.scope=='home' && !silent) {
        try { final s=await ApiClient.instance.getJson('/api/stories');
          stories=((s as Map)['stories'] as List?) ?? []; } catch(_){}
      }
      if (widget.scope!='home' && !silent) {
        // Shared five-minute cache: School, Class, My Classes
        // and pull-refresh never refetch communities in a loop.
        try { community=await ApiClient.instance.communities(); }
        catch(_){}
      }
    } catch(e){ if(posts.isEmpty) error='$e'; }
    if(mounted) setState(()=>loading=false);
    // Explicit pull-refresh adopts the rotated/latest
    // sequence at the top, so the student sees it from
    // post 1. Silent sync never moves the scroll.
    if(pullRefresh && _scroll.hasClients && _scroll.offset>0){
      _scroll.animateTo(0,
        duration:const Duration(milliseconds:300),
        curve:Curves.easeOut);
    }
  }

  Future<void> openCreate({String? type,String text=''}) async {
    final done=await Navigator.push(context,MaterialPageRoute(builder:(_)=>
      CreatePostScreen(initialScope:widget.scope,initialType:type,initialText:text)));
    if(done==true) load(silent:true);
  }

  /// Approved create-post type chip: tinted rounded pill,
  /// coloured icon, bold label. Tints stay yellow/red/green.
  Widget typeChip(String label,IconData icon,Color bg,Color iconColor,
      String type,String prefix)=>Material(color:bg,
    borderRadius:BorderRadius.circular(12),clipBehavior:Clip.antiAlias,
    child:InkWell(onTap:()=>openCreate(type:type,text:prefix),
      child:Padding(padding:const EdgeInsets.symmetric(
          horizontal:11,vertical:7),
        child:Row(mainAxisSize:MainAxisSize.min,children:[
          Icon(icon,size:16,color:iconColor),const SizedBox(width:6),
          Text(label,style:const TextStyle(fontSize:12,
            fontWeight:FontWeight.w800,color:MsColors.black)),
        ]))));

  /// Distinct real post authors, for the school members avatar stack.
  List<Map<String,dynamic>> memberAvatars(){
    final seen=<String>{}; final out=<Map<String,dynamic>>[];
    for(final raw in posts){
      final e=Map<String,dynamic>.from(raw as Map);
      final a=e['author'] is Map
        ? Map<String,dynamic>.from(e['author'] as Map)
        : {'id':e['uid'],'name':e['name'],'avatar':ApiClient.instance.userMedia(e,'avatar')};
      final key='${a['id'] ?? a['name'] ?? ''}';
      if(key.isEmpty || !seen.add(key)) continue;
      out.add(a);
      if(out.length==4) break;
    }
    return out;
  }

  Widget statBlock(String value,String label)=>Column(
    crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(value,style:const TextStyle(fontSize:18,fontWeight:FontWeight.w900,
        letterSpacing:-0.4,height:1.1)),
      const SizedBox(height:1),
      Text(label,style:const TextStyle(color:MsColors.muted,fontSize:11.5,
        fontWeight:FontWeight.w600)),
    ]);


  Map<String,dynamic>? get classRep {
    final klass=community?['class'];
    if(klass is Map && klass['rep'] is Map) {
      return Map<String,dynamic>.from(klass['rep'] as Map);
    }
    return null;
  }
  bool get isClassRep =>
    classRep!=null && '${classRep!['id'] ?? ''}'==ApiClient.instance.myId;

  Future<void> claimClassRep() async {
    try {
      await ApiClient.instance.postJson('/api/class/rep');
      if(mounted) snack(context,'You are now the class representative.');
      await load(silent:true);
    } catch(e){ if(mounted) snack(context,'$e'); }
  }

  /// Schoolmates (School) / Classmates (Class) list from the real
  /// /api/schoolmates roster; Class filters sameClass. Tapping a
  /// student opens their profile.
  Future<void> openMembers() async {
    final isClass=widget.scope=='class';
    List<dynamic> mates=[];
    try {
      final r=await ApiClient.instance.getJson('/api/schoolmates') as Map;
      mates=((r['schoolmates'] as List?) ?? [])
        .where((e)=>!isClass || (e as Map)['sameClass']==true).toList();
    } catch(e){ if(mounted) snack(context,'$e'); return; }
    if(!mounted) return;
    await showModalBottomSheet<void>(context:context,showDragHandle:true,
      isScrollControlled:true,
      builder:(sheet)=>SafeArea(child:Padding(
        padding:const EdgeInsets.fromLTRB(16,2,16,16),
        child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(isClass?'Classmates':'Schoolmates',
            style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),
          const SizedBox(height:3),
          Text(isClass?'Students in your class'
              :'Students in your school',
            style:const TextStyle(color:MsColors.muted,fontSize:12.5)),
          const SizedBox(height:10),
          if(mates.isEmpty)
            const Padding(padding:EdgeInsets.symmetric(vertical:18),
              child:Text('No students here yet.',
                style:TextStyle(color:MsColors.muted,
                  fontWeight:FontWeight.w700)))
          else ConstrainedBox(
            constraints:const BoxConstraints(maxHeight:420),
            child:ListView.builder(shrinkWrap:true,
              itemCount:mates.length,
              itemBuilder:(_,i){
                final u=Map<String,dynamic>.from(mates[i] as Map);
                return ListTile(
                  leading:MsAvatar(name:'${u['name'] ?? 'Student'}',
                    imageUrl:ApiClient.instance.userMedia(u,'avatar'),radius:21),
                  title:VerifiedName(name:'${u['name'] ?? 'Student'}',
                    size:14.5,badge:hasVerifiedBadge(u),
                    pink:isPinkBadge('${u['name'] ?? ''}')),
                  subtitle:Text(
                    [u['class_level'] ?? u['classLevel'],u['school']]
                      .where((e)=>e!=null && '$e'.isNotEmpty).join(' - '),
                    maxLines:1,overflow:TextOverflow.ellipsis),
                  onTap:(){
                    Navigator.pop(sheet);
                    openUserProfile(context,u);
                  });
              })),
        ]))));
  }

  Widget schoolHeader(Map<String,dynamic> me){
    final school=Map<String,dynamic>.from((community?['school'] as Map?)??{});
    final name='${school['name'] ?? me['school'] ?? 'School'}';
    final members=school['memberCount'] ?? '';
    final online=school['onlineCount'] ?? school['online'];
    final photos=posts.where((e)=>'${(e as Map)['image'] ?? e['imageKey'] ?? ''}'.isNotEmpty).toList();
    final cover=photos.isEmpty?'':ApiClient.instance.mediaUrl('${(photos.first as Map)['image'] ?? ''}');
    final avatars=memberAvatars();
    final dark=Theme.of(context).brightness==Brightness.dark;
    return Container(decoration:msCardDecoration(context),
      child:ClipRRect(borderRadius:BorderRadius.circular(20),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Stack(children:[
            Container(height:148,width:double.infinity,color:MsColors.black,
              child:cover.isEmpty
                ? const Center(child:Icon(ExpoIcons.school_outlined,
                    color:MsColors.yellow,size:56))
                : MsCachedImage(url:cover,fit:BoxFit.cover,
                    decodeWidth:720,
                    errorBuilder:()=>const Center(child:Icon(
                      ExpoIcons.school_outlined,color:MsColors.yellow,size:56)))),
            const Positioned.fill(child:DecoratedBox(
              decoration:BoxDecoration(gradient:LinearGradient(
                begin:Alignment.topCenter,end:Alignment.bottomCenter,
                colors:[Colors.transparent,Color(0x33000000)],
                stops:[0.55,1])))),
            Positioned(left:14,bottom:12,child:Container(
              decoration:BoxDecoration(
                borderRadius:BorderRadius.circular(15),
                border:Border.all(color:Colors.white,width:3),
                boxShadow:const[BoxShadow(color:Color(0x33000000),
                  blurRadius:14,offset:Offset(0,5))]),
              child:ClipRRect(borderRadius:BorderRadius.circular(12),
                child:Image.asset('assets/icon/icon-512.png',
                  width:58,height:58,fit:BoxFit.cover)))),
            if(photos.isNotEmpty) Positioned(right:12,bottom:12,child:Container(
              padding:const EdgeInsets.symmetric(horizontal:8,vertical:5),
              decoration:BoxDecoration(color:const Color(0xB3000000),
                borderRadius:BorderRadius.circular(20)),
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                const Icon(ExpoIcons.photo_camera_outlined,
                  color:Colors.white,size:13),
                const SizedBox(width:5),
                Text('${photos.length} photos',
                  style:const TextStyle(color:Colors.white,fontSize:11,
                    fontWeight:FontWeight.w800)),
              ]))),
          ]),
          Padding(padding:const EdgeInsets.fromLTRB(14,12,14,13),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Row(children:[
                Flexible(child:Text(name,maxLines:2,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:20,fontWeight:FontWeight.w900,
                    letterSpacing:-0.5,height:1.12))),
                const SizedBox(width:6),
                Icon(ExpoIcons.verified,size:18,
                  color:dark?Colors.white:MsColors.black),
              ]),
              const SizedBox(height:5),
              const Row(children:[
                Icon(ExpoIcons.location_on_outlined,size:14,color:MsColors.muted),
                SizedBox(width:4),
                Text('Saki, Oyo State',style:TextStyle(color:MsColors.muted,
                  fontSize:12.5,fontWeight:FontWeight.w600)),
              ]),
              const SizedBox(height:12),
              Row(children:[
                InkWell(onTap:openMembers,
                  borderRadius:BorderRadius.circular(8),
                  child:statBlock('$members','Schoolmates')),
                if(avatars.isNotEmpty) ...[
                  const SizedBox(width:12),
                  SizedBox(width:26.0+(avatars.length-1)*15,height:26,
                    child:Stack(children:[
                      for(var i=0;i<avatars.length;i++)
                        Positioned(left:i*15.0,child:Container(
                          decoration:BoxDecoration(shape:BoxShape.circle,
                            border:Border.all(
                              color:dark?const Color(0xFF171717):Colors.white,
                              width:2)),
                          child:MsAvatar(name:'${avatars[i]['name'] ?? 'S'}',
                            imageUrl:ApiClient.instance.userMedia(avatars[i],'avatar'),
                            radius:11.5))),
                    ])),
                ],
                if(online!=null) ...[
                  const SizedBox(width:14),
                  Container(width:1,height:28,
                    color:dark?const Color(0xFF2A2A2A):MsColors.line),
                  const SizedBox(width:14),
                  Container(width:8,height:8,decoration:const BoxDecoration(
                    color:MsColors.green,shape:BoxShape.circle)),
                  const SizedBox(width:8),
                  statBlock('$online','Online now'),
                ],
                const Spacer(),
                const Icon(ExpoIcons.people_outline,color:MsColors.muted,size:19),
              ]),
              const SizedBox(height:12),
              // Auto joined and followed from school/class on signup:
              // no Join or Follow button here, Share only.
              Material(color:Colors.transparent,
                borderRadius:BorderRadius.circular(14),
                clipBehavior:Clip.antiAlias,
                child:InkWell(onTap:() async {
                    await Clipboard.setData(ClipboardData(
                      text:'$name on MiddleSchools - https://middleschools.pages.dev'));
                    if(mounted) snack(context,'School link copied');
                  },
                  child:Container(height:42,alignment:Alignment.center,
                    decoration:BoxDecoration(
                      borderRadius:BorderRadius.circular(14),
                      border:Border.all(
                        color:dark?const Color(0xFF2A2A2A):MsColors.line)),
                    child:const Row(mainAxisAlignment:MainAxisAlignment.center,
                      children:[
                        Icon(ExpoIcons.share_outlined,size:16),
                        SizedBox(width:8),
                        Text('Share',style:TextStyle(fontSize:13.5,
                          fontWeight:FontWeight.w900)),
                      ])))),
            ])),
        ])));
  }

  Widget classHeader(Map<String,dynamic> me){
    final klass=Map<String,dynamic>.from((community?['class'] as Map?)??{});
    final name='${klass['name'] ?? me['class_level'] ?? 'Class'}';
    final members=klass['memberCount'] ?? '';
    final online=klass['onlineCount'] ?? klass['online'];
    final rep=klass['rep'] as Map?;
    final dark=Theme.of(context).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.all(13),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          ClipRRect(borderRadius:BorderRadius.circular(13),
            child:Image.asset('assets/icon/icon-512.png',
              width:58,height:58,fit:BoxFit.cover)),
          const SizedBox(width:11),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              Row(children:[
                Flexible(child:Text(name,maxLines:1,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:21,fontWeight:FontWeight.w900,
                    letterSpacing:-0.6,height:1.1))),
                const SizedBox(width:8),
                Container(padding:const EdgeInsets.symmetric(
                    horizontal:8,vertical:3),
                  decoration:BoxDecoration(color:MsColors.black,
                    borderRadius:BorderRadius.circular(20)),
                  child:const Row(mainAxisSize:MainAxisSize.min,children:[
                    Icon(ExpoIcons.circle,color:MsColors.yellow,size:8),
                    SizedBox(width:5),
                    Text('Class',style:TextStyle(color:Colors.white,
                      fontSize:11,fontWeight:FontWeight.w800))])),
              ]),
              const SizedBox(height:6),
              Row(children:[
                const Icon(ExpoIcons.location_on_outlined,size:14,
                  color:MsColors.muted),
                const SizedBox(width:4),
                Expanded(child:Text('${me['school'] ?? ''}',maxLines:1,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(fontSize:12.5,
                    fontWeight:FontWeight.w800))),
              ]),
              if(rep!=null) Padding(padding:const EdgeInsets.only(top:4),
                child:Row(children:[
                  const Icon(ExpoIcons.person_outline,size:14,
                    color:MsColors.muted),
                  const SizedBox(width:4),
                  Expanded(child:Text('Class rep: ${rep['name'] ?? ''}',
                    maxLines:1,overflow:TextOverflow.ellipsis,
                    style:const TextStyle(color:MsColors.muted,fontSize:12,
                      fontWeight:FontWeight.w600))),
                ])),
            ])),
          const SizedBox(width:10),
          Material(color:MsColors.black,
            borderRadius:BorderRadius.circular(12),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:11,vertical:8),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text('View Class',style:TextStyle(color:Colors.white,
                    fontSize:12,fontWeight:FontWeight.w900)),
                  SizedBox(width:4),
                  Icon(ExpoIcons.chevron_right,color:Colors.white,size:14),
                ])))),
        ]),
        const SizedBox(height:12),
        Row(children:[
          const Icon(ExpoIcons.people_outline,size:17),
          const SizedBox(width:7),
          InkWell(onTap:openMembers,
            borderRadius:BorderRadius.circular(8),
            child:Padding(padding:const EdgeInsets.symmetric(vertical:2),
              child:Text('$members Classmates',
                style:const TextStyle(fontSize:12.5,
                  fontWeight:FontWeight.w800)))),
          if(online!=null) ...[
            const SizedBox(width:18),
            Container(width:8,height:8,decoration:const BoxDecoration(
              color:MsColors.green,shape:BoxShape.circle)),
            const SizedBox(width:6),
            Text('$online Online',style:const TextStyle(fontSize:12.5,
              fontWeight:FontWeight.w800))],
          const Spacer(),
          Container(width:30,height:24,alignment:Alignment.center,
            decoration:BoxDecoration(borderRadius:BorderRadius.circular(9),
              border:Border.all(
                color:dark?const Color(0xFF2A2A2A):MsColors.line)),
            child:const Icon(ExpoIcons.more_horiz,size:16,color:MsColors.muted)),
        ]),
        // No class rep yet: any classmate may become rep
        // (POST /api/class/rep; server 409s if one now exists).
        if(community!=null && classRep==null) ...[
          const SizedBox(height:12),
          Material(color:MsColors.black,
            borderRadius:BorderRadius.circular(13),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:claimClassRep,
              child:const SizedBox(height:42,
                child:Row(mainAxisAlignment:MainAxisAlignment.center,
                  children:[
                    Icon(ExpoIcons.person_outline,color:Colors.white,
                      size:16),
                    SizedBox(width:8),
                    Text('Become Class Rep',style:TextStyle(
                      color:Colors.white,fontSize:13.5,
                      fontWeight:FontWeight.w900)),
                  ])))),
        ],
      ]));
  }

  Widget scopedComposer(Map<String,dynamic> me){
    final school=widget.scope=='school';
    final dark=Theme.of(context).brightness==Brightness.dark;
    final fieldBg=dark?const Color(0xFF1E1E1E):MsColors.grey;
    return MsCard(padding:const EdgeInsets.all(12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          MsAvatar(name:ApiClient.instance.myName,
            imageUrl:ApiClient.instance.userMedia(me,'avatar'),radius:19),
          const SizedBox(width:8),
          Expanded(child:InkWell(onTap:()=>openCreate(),
            borderRadius:BorderRadius.circular(12),
            child:Container(
              padding:const EdgeInsets.symmetric(horizontal:12,vertical:10),
              decoration:BoxDecoration(color:fieldBg,
                borderRadius:BorderRadius.circular(12)),
              child:Row(children:[
                Expanded(child:Text(
                  school?'Share with your school':'Share with your class...',
                  maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:13,
                    fontWeight:FontWeight.w600))),
                if(!school) ...[
                  const Icon(ExpoIcons.image_outlined,size:18,
                    color:MsColors.muted),
                  const SizedBox(width:10),
                  const Icon(ExpoIcons.add_circle_outline,size:18,
                    color:MsColors.muted),
                ],
              ])))),
          if(school) IconButton(onPressed:()=>openCreate(),
            icon:const Icon(ExpoIcons.image_outlined,size:20))
          else ...[
            const SizedBox(width:10),
            Material(color:MsColors.black,shape:const CircleBorder(),
              child:IconButton(onPressed:()=>openCreate(),
                icon:const Icon(ExpoIcons.send,size:16,color:Colors.white))),
          ],
        ]),
        const SizedBox(height:10),
        // Exact composer types, shared constants with Create Post.
        // School: Announcement, News updates, Event, Activity.
        // Class: Announcement, Assignment, Lesson update,
        // Study material. Exact prefixes ride in the text.
        if(school) Wrap(spacing:7,runSpacing:7,children:[
          for(var i=0;i<schoolComposerTypes.length;i++)
            typeChip(schoolComposerTypes[i].$2,
              const [ExpoIcons.campaign_outlined,
                ExpoIcons.newspaper_outlined,ExpoIcons.event_outlined,
                ExpoIcons.groups_outlined][i],
              const [Color(0xFFFFF0B8),Color(0xFFFFF6D6),
                Color(0xFFFFE0DE),Color(0xFFDDF3E4)][i],
              const [MsColors.black,Color(0xFFB8860B),MsColors.red,
                Color(0xFF15803D)][i],
              schoolComposerTypes[i].$1,schoolComposerTypes[i].$3),
        ]) else Row(children:[
          for(var i=0;i<classComposerTypes.length;i++)
            Expanded(child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:3),
            child:Material(
              color:const [Color(0xFFFFF0B8),Color(0xFFFFE0DE),
                Color(0xFFFFF6D6),Color(0xFFDDF3E4)][i],
              borderRadius:BorderRadius.circular(14),
              clipBehavior:Clip.antiAlias,
              child:InkWell(
                onTap:()=>openCreate(type:classComposerTypes[i].$1,
                  text:classComposerTypes[i].$3),
                child:Padding(padding:const EdgeInsets.symmetric(
                    vertical:9,horizontal:2),
                  child:Column(children:[
                    Icon(const [ExpoIcons.campaign_outlined,
                      ExpoIcons.assignment_outlined,
                      ExpoIcons.menu_book_outlined,
                      ExpoIcons.layers_outlined][i],
                      size:20,color:MsColors.black),
                    const SizedBox(height:6),
                    FittedBox(fit:BoxFit.scaleDown,
                      child:Text(classComposerTypes[i].$2,
                        textAlign:TextAlign.center,maxLines:1,
                        softWrap:false,
                        style:const TextStyle(fontSize:10,height:1.15,
                          fontWeight:FontWeight.w800,
                          color:MsColors.black))),
                  ])))))),
        ]),
      ]));
  }

  /// Compact story face: photo when present, otherwise initials at
  /// approved scale (smaller than the general avatar initials).
  Widget storyAvatar(String name,String? imageUrl,double size,{Color? ring}){
    final url=ApiClient.instance.mediaUrl(imageUrl);
    final parts=name.trim().split(RegExp(r'\s+'))
      .where((e)=>e.isNotEmpty).toList();
    final initials=parts.isEmpty?'M'
      :parts.take(2).map((e)=>e[0].toUpperCase()).join();
    const tints=[Color(0xFFFFF0C2),Color(0xFFFFE3E3),
      Color(0xFFDFF5E6),Color(0xFFFFEAD1)];
    // Disk-cache-once face at the one canonical URL: an
    // animated profile picture shrinks way down with Data
    // Saver OFF and is a still picture with it ON, and a
    // video picture loops muted or holds its still frame.
    final face=Container(width:size,height:size,alignment:Alignment.center,
      decoration:BoxDecoration(shape:BoxShape.circle,
        color:tints[name.length%tints.length]),
      child:url.isEmpty?Text(initials,style:TextStyle(
        color:MsColors.black,fontSize:size*0.30,
        fontWeight:FontWeight.w800,letterSpacing:-0.3))
        : ClipOval(child:isVideoMediaUrl(url)
          ? SizedBox(width:size,height:size,
              child:MsLoopingVideo(key:ValueKey(url),url:url))
          : MsCachedImage(url:url,width:size,height:size,
              fit:BoxFit.cover,decodeWidth:(size*3).round(),
              animatedDecodeWidth:(size*2).round()
                  .clamp(96,kAnimatedAvatarDecodeWidth),
              shrinkAnimated:true,stillWhenDataSaver:true,
              errorBuilder:()=>Center(child:Text(initials,
                style:TextStyle(color:MsColors.black,
                  fontSize:size*0.30,fontWeight:FontWeight.w800,
                  letterSpacing:-0.3))))));
    if(ring==null) return face;
    return Container(padding:const EdgeInsets.all(2),
      decoration:BoxDecoration(shape:BoxShape.circle,
        border:Border.all(color:ring,width:2.4)),
      child:face);
  }

  /// Approved Home stories row: Your Story with the grey plus badge,
  /// then photo rings in yellow / red / green with first names.
  Widget storiesRow(Map<String,dynamic> me){
    const rings=[MsColors.yellow,MsColors.red,MsColors.green];
    return SizedBox(height:78,child:ListView.separated(
      scrollDirection:Axis.horizontal,
      itemCount:stories.length+1,
      separatorBuilder:(_,__)=>const SizedBox(width:8),
      itemBuilder:(_,rawIndex){
        if(rawIndex==0){
          return GestureDetector(
            // Correction 8: Your Story opens Create Story (media
            // only), never the Create Post screen.
            onTap:() async {
              final done=await Navigator.push(context,MaterialPageRoute(
                builder:(_)=>const CreateStoryScreen()));
              if(done==true) load(silent:true);
            },
            child:Column(children:[
              Stack(children:[
                storyAvatar(ApiClient.instance.myName,ApiClient.instance.userMedia(me,'avatar'),52),
                // Approved grey plus badge, bottom-right of Your Story.
                Positioned(right:0,bottom:1,child:Container(
                  width:18,height:18,alignment:Alignment.center,
                  decoration:BoxDecoration(color:const Color(0xFFB9B9B9),
                    shape:BoxShape.circle,
                    border:Border.all(color:Colors.white,width:2)),
                  child:const Icon(ExpoIcons.add,size:12,color:Colors.white))),
              ]),
              const SizedBox(height:5),
              const SizedBox(width:60,child:FittedBox(fit:BoxFit.scaleDown,
                child:Text('Your Story',textAlign:TextAlign.center,maxLines:1,
                style:TextStyle(fontSize:11,fontWeight:FontWeight.w700)))),
            ]));
        }
        final i=rawIndex-1;
        final s=Map<String,dynamic>.from(stories[i] as Map);
        final a=Map<String,dynamic>.from((s['author'] as Map?) ?? {});
        return GestureDetector(onTap:(){
          Navigator.push(context,MaterialPageRoute(builder:(_)=>StoryViewerScreen(
            stories:stories.map((e)=>Map<String,dynamic>.from(e as Map)).toList(),
            initialIndex:i)));
        },child:Column(children:[
          storyAvatar('${a['name'] ?? 'S'}',ApiClient.instance.userMedia(a,'avatar'),48,ring:rings[i%3]),
          const SizedBox(height:5),
          SizedBox(width:56,child:Text(
            '${a['name'] ?? ''}'.trim().split(' ').first,
            maxLines:1,overflow:TextOverflow.ellipsis,
            textAlign:TextAlign.center,
            style:const TextStyle(fontSize:11,fontWeight:FontWeight.w700))),
        ]));
      }));
  }

  Widget assignmentCard(){
    final assignments=posts.where(
      (e)=>'${(e as Map)['type'] ?? ''}'=='Assignment').toList();
    if(assignments.isEmpty) return const SizedBox.shrink();
    final a=Map<String,dynamic>.from(assignments.first as Map);
    return Padding(padding:const EdgeInsets.only(bottom:12),
      child:MsCard(padding:const EdgeInsets.all(13),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Container(width:40,height:40,alignment:Alignment.center,
              decoration:BoxDecoration(color:const Color(0xFFFFE0DE),
                borderRadius:BorderRadius.circular(13)),
              child:const Icon(ExpoIcons.description_outlined,
                color:MsColors.red,size:20)),
            const SizedBox(width:12),
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
              children:[
                const Text('Assignment',style:TextStyle(fontSize:15,
                  fontWeight:FontWeight.w900,letterSpacing:-0.3)),
                const SizedBox(height:2),
                Text('${a['text'] ?? ''}',maxLines:2,
                  overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,fontSize:12,
                    height:1.35,fontWeight:FontWeight.w600)),
              ])),
            const Icon(ExpoIcons.more_vert,color:MsColors.red,size:18),
          ]),
          const SizedBox(height:11),
          Material(color:MsColors.black,borderRadius:BorderRadius.circular(13),
            clipBehavior:Clip.antiAlias,
            child:InkWell(onTap:load,
              child:const SizedBox(height:44,
                child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                  Text('View Assignment',style:TextStyle(color:Colors.white,
                    fontSize:13.5,fontWeight:FontWeight.w900)),
                  SizedBox(width:8),
                  Icon(ExpoIcons.arrow_forward,color:Colors.white,size:15),
                ])))),
        ])));
  }

  @override Widget build(BuildContext c){
    if (loading||error!=null) return Scaffold(body:SafeArea(
      child:Center(child:LoadState(loading:loading,error:error,onRetry:load))));
    final me=ApiClient.instance.user ?? {};
    // One card per slot, Promote and Advertisement in
    // separate positions (see msFeedCardSlots).
    final cardSlots={for(final s in msFeedCardSlots(
        postCount:posts.length,promoCount:visiblePromoted.length))
      s.afterIndex:s};
    return Stack(children:[
      // Pull-to-refresh is explicit: adopt the server sequence
      // (current epoch draw), never merge over the old order.
      RefreshIndicator(onRefresh:()=>load(pullRefresh:true),color:MsColors.black,
      child:NotificationListener<ScrollNotification>(
        onNotification:(n){
          if(n is ScrollStartNotification) _feedScrolling=true;
          if(n is ScrollEndNotification){
            _feedScrolling=false;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _applyPendingAtTop());
          }
          return false;
        },
        child:ListView(controller:_scroll,cacheExtent:1600,
        padding:const EdgeInsets.fromLTRB(12,6,12,96),children:[
        if(widget.scope=='school') ...[
          schoolHeader(me),const SizedBox(height:12),scopedComposer(me),
          const SizedBox(height:12)],
        if(widget.scope=='class') ...[
          classHeader(me),const SizedBox(height:12)],
        if (widget.scope=='home') ...[
          storiesRow(me),const SizedBox(height:12)],
        if(widget.scope=='class') ...[
          assignmentCard(),
          scopedComposer(me),
          const SizedBox(height:14),
          Row(children:[
            const Expanded(child:Text('Class Posts',
              style:TextStyle(fontSize:17,fontWeight:FontWeight.w900,
                letterSpacing:-0.4))),
            InkWell(onTap:load,borderRadius:BorderRadius.circular(8),
              child:const Padding(padding:EdgeInsets.symmetric(
                  horizontal:4,vertical:4),
                child:Row(mainAxisSize:MainAxisSize.min,children:[
                  Text('See All',style:TextStyle(fontSize:12,
                    fontWeight:FontWeight.w800)),
                  SizedBox(width:2),
                  Icon(ExpoIcons.chevron_right,size:14),
                ]))),
          ]),
          const SizedBox(height:12),
        ],
        if (posts.isEmpty) ...[
          MsCard(padding:const EdgeInsets.symmetric(
              horizontal:14,vertical:16),
            child:Column(children:[
              const Icon(ExpoIcons.auto_stories_outlined,size:26,
                color:MsColors.muted),
              const SizedBox(height:8),
              const Text('No posts here yet. Create the first post.',
                textAlign:TextAlign.center,
                style:TextStyle(color:MsColors.muted,fontSize:13,
                  fontWeight:FontWeight.w600)),
              const SizedBox(height:6),
              TextButton(onPressed:load,child:const Text('Try again')),
            ])),
          const SizedBox(height:12),
        ],
        // Promote and Advertisement cards in Home, School and
        // Class alike, in separate slots with real posts
        // between them, never back to back in one slot:
        // Promote after the 2nd post, Advertisement after
        // the 4th, alternating.
        // Short feeds get exactly one card at the end.
        for (var i=0;i<posts.length;i++) ...[
          MsStableFeedItem(
            stableId:'post-${(posts[i] as Map)['id']}-'
              '${'${(posts[i] as Map)['text'] ?? ''}'.length}-'
              '${(posts[i] as Map)['image'] ?? ''}',
            child:PostCard(key:ValueKey('post-${(posts[i] as Map)['id']}'),
            post:Map<String,dynamic>.from(posts[i] as Map),
            onChanged:()=>load(silent:true),scope:widget.scope)),
          const SizedBox(height:12),
          if (cardSlots[i]!=null) ...[
            if (cardSlots[i]!.kind=='promote')
              MsStableFeedItem(
                stableId:'promo-'
                  '${promotedForSlot(visiblePromoted,cardSlots[i]!.promoIndex)!['promo_id']}',
                child:PromotedCard(
                // Slot in the key: sibling slots must never share a key.
                key:ValueKey('promo-slot-$i-'
                  '${promotedForSlot(visiblePromoted,cardSlots[i]!.promoIndex)!['promo_id']}'),
                promo:promotedForSlot(
                  visiblePromoted,cardSlots[i]!.promoIndex)!,
                scope:widget.scope))
            else
              MsStableFeedItem(stableId:'sponsored-$i',
                child:SponsoredCard(key:ValueKey('sponsored-slot-$i'))),
            const SizedBox(height:12)],
        ],
        if (posts.length<2 && cardSlots[-1]!=null) ...[
          if (cardSlots[-1]!.kind=='promote')
            MsStableFeedItem(
              stableId:'promo-'
                '${promotedForSlot(visiblePromoted,0)!['promo_id']}',
              child:PromotedCard(
              key:ValueKey('promo-slot-short-'
                '${promotedForSlot(visiblePromoted,0)!['promo_id']}'),
              promo:promotedForSlot(visiblePromoted,0)!,
              scope:widget.scope))
          else
            const MsStableFeedItem(stableId:'sponsored-short',
              child:SponsoredCard(key:ValueKey('sponsored-short')))],
      ]))),
      // Correction 8 Home bubble: round Create Post button floating
      // bottom-right, above the bottom navigation (circled by
      // Zenas), opens Create Post. Home only; School/Class keep
      // their scoped composer, Story stays media-only above.
      if(widget.scope=='home') Positioned(right:16,bottom:18,
        child:Semantics(button:true,label:'Create post',
          child:Material(color:MsColors.black,shape:const CircleBorder(),
            elevation:6,shadowColor:const Color(0x55000000),
            child:InkWell(customBorder:const CircleBorder(),
              onTap:()=>openCreate(),
              child:const SizedBox(width:58,height:58,
                child:Icon(ExpoIcons.add,size:30,color:MsColors.yellow)))))),
    ]);
  }
}


/// Promote card from GET /api/promoted, sequenced through active
/// promotions in Home, School and Class feeds. ONE card: the
/// Promote header (avatar and name) opens the Promote profile,
/// an internal promotion shows the original post with its real
/// likes/comments/shares counts and a Like button that shows
/// Liked state plus count and toggles the original post
/// reaction, and every purpose (visibility, like, click,
/// visit, message, add_friend) has a working action for both
/// internal and external promotions. The backend returns
/// promote_account_id, likes, comments, shares and myReaction
/// for the internal original; every field is optional here, so
/// an older payload without them still renders with zero
/// counts and the header still opens Promote by name. Every
/// view/action reports /api/promote/event.

/// First non-empty string field, never the text "null".
String msPromoString(Map pr, List<String> keys) {
  for (final key in keys) {
    final v = pr[key];
    if (v == null) continue;
    final s = '$v'.trim();
    if (s.isNotEmpty && s != 'null') return s;
  }
  return '';
}

/// The Promote account id for the header tap, when the backend
/// sends it (promote_account_id, or a nested promote_account).
String msPromoteAccountId(Map pr) {
  final direct = msPromoString(
      pr, const ['promote_account_id', 'promoteAccountId']);
  if (direct.isNotEmpty) return direct;
  final nested = pr['promote_account'] ?? pr['promoteAccount'];
  if (nested is Map) {
    return msPromoString(nested, const ['id', 'uid', 'user_id']);
  }
  return '';
}

/// A count field as an int, or null when the payload does not
/// carry it (older backend), so the card can fall back to 0
/// for an internal original and hide the row for external.
int? msPromoCount(Map pr, List<String> keys) {
  for (final key in keys) {
    final v = pr[key];
    if (v is num) return v.toInt();
    if (v is String && v.trim().isNotEmpty) {
      final parsed = int.tryParse(v.trim());
      if (parsed != null) return parsed;
    }
  }
  return null;
}

class PromotedCard extends StatefulWidget {
  final Map<String,dynamic> promo;
  final String scope;
  /// On the Promote profile itself the header must not push
  /// another copy of the same profile.
  final bool onPromoteProfile;
  const PromotedCard({super.key,required this.promo,
    this.scope='home',this.onPromoteProfile=false});
  @override State<PromotedCard> createState()=>_PromotedCardState();
}
class _PromotedCardState extends State<PromotedCard> {
  static final _viewed=<String>{};
  int? _likes; int? _comments; int? _shares;
  bool _liked=false; bool _likeBusy=false;
  bool _friendSent=false; bool _friendBusy=false;
  String _friendStatus='';
  bool get _alreadyFriends=>_friendStatus=='friends';
  bool get _friendRequested=>
    _friendSent || _friendStatus=='requested';
  bool get _friendIncoming=>_friendStatus=='incoming';
  Map<String,dynamic> get pr=>widget.promo;
  bool get internal=>'${pr['kind'] ?? ''}'=='internal';
  bool get premiumPromo=>internal &&
    ('${pr['name'] ?? ''}'=='MiddleSchools Premium' ||
     pr['premium_promotion']==true);
  String get purpose{
    final p=msPromoString(pr,const ['purpose']);
    return p.isEmpty?'visibility':p;
  }
  String get postId=>msPromoString(pr,const ['post_id','postId']);
  String get authorId=>
    msPromoString(pr,const ['author_id','authorId','uid']);
  bool get _authorIsMe=>
    authorId.isNotEmpty && authorId==ApiClient.instance.myId;
  int get likes=>_likes ?? 0;
  int get comments=>_comments ?? 0;
  int get shares=>_shares ?? 0;

  void _adopt(Map<String,dynamic> p){
    _likes=msPromoCount(p,const ['likes','like_count','likeCount']);
    _comments=msPromoCount(
      p,const ['comments','comment_count','commentCount']);
    _shares=msPromoCount(
      p,const ['shares','share_count','shareCount']);
    final reaction=msPromoString(
      p,const ['myReaction','my_reaction']);
    _liked=reaction.isNotEmpty || p['liked']==true;
    // Build160/v0.3.51: viewer friend status with the promoted
    // author, so add_friend shows Friends when already friends.
    _friendStatus=msPromoString(p,
      const ['friendStatus','author_friend_status','friend_status']);
  }
  @override void initState(){
    super.initState(); _adopt(widget.promo); event('view');
  }
  @override void didUpdateWidget(PromotedCard old){
    super.didUpdateWidget(old);
    final samePromo=
      '${old.promo['promo_id'] ?? ''}'=='${pr['promo_id'] ?? ''}' &&
      '${old.promo['post_id'] ?? ''}'=='${pr['post_id'] ?? ''}';
    if(!samePromo){
      _adopt(pr); _friendSent=false; _friendBusy=false;
      event('view');
      return;
    }
    // Same promotion, fresher payload (explicit reload): adopt
    // counts/state only when the payload itself changed, so a
    // local optimistic Like is never overwritten by stale data.
    final freshLikes=msPromoCount(
      pr,const ['likes','like_count','likeCount']);
    final oldLikes=msPromoCount(
      old.promo,const ['likes','like_count','likeCount']);
    if(freshLikes!=null && freshLikes!=oldLikes) _likes=freshLikes;
    final freshComments=msPromoCount(
      pr,const ['comments','comment_count','commentCount']);
    final oldComments=msPromoCount(
      old.promo,const ['comments','comment_count','commentCount']);
    if(freshComments!=null && freshComments!=oldComments) {
      _comments=freshComments;
    }
    final freshShares=msPromoCount(
      pr,const ['shares','share_count','shareCount']);
    final oldShares=msPromoCount(
      old.promo,const ['shares','share_count','shareCount']);
    if(freshShares!=null && freshShares!=oldShares) {
      _shares=freshShares;
    }
    final freshReaction=msPromoString(
      pr,const ['myReaction','my_reaction']);
    final oldReaction=msPromoString(
      old.promo,const ['myReaction','my_reaction']);
    if(freshReaction!=oldReaction || pr['liked']!=old.promo['liked']) {
      _liked=freshReaction.isNotEmpty || pr['liked']==true;
    }
    final freshFriend=msPromoString(pr,
      const ['friendStatus','author_friend_status','friend_status']);
    if(freshFriend.isNotEmpty && freshFriend!=_friendStatus) {
      _friendStatus=freshFriend;
      if(freshFriend!='requested') _friendSent=false;
    }
  }
  void event(String kind){
    final id='${pr['promo_id'] ?? ''}';
    if(id.isEmpty) return;
    if(kind=='view' && !_viewed.add(id)) return;
    ApiClient.instance.postJson('/api/promote/event',
      {'promo_id':id,'event':kind}).catchError((_)=>null);
  }
  Map<String,dynamic> get postMap=>{'id':postId,
    'text':pr['text'],'image':pr['image'],'type':'Promoted',
    'likes':likes,'like_count':likes,
    'comments':comments,'comment_count':comments,
    'shares':shares,'share_count':shares,
    'liked':_liked,'myReaction':_liked?'love':null,
    'author':{'id':authorId,'name':pr['name'],
      'avatar':ApiClient.instance.userMedia(pr,'avatar'),'school':pr['school'],
      'class_level':pr['class_level']}};
  Future<void> openLink(String url) async {
    final uri=Uri.tryParse(url);
    if(uri!=null && (uri.scheme=='https' || uri.scheme=='http')){
      await launchUrl(uri,mode:LaunchMode.externalApplication);
    } else if(mounted) { snack(context,'Link is opening soon.'); }
  }
  /// Header tap: the Promote profile itself. The account id
  /// rides along when the backend sends promote_account_id;
  /// without it the profile screen resolves Promote by name.
  void openPromoteProfile(BuildContext c){
    if(widget.onPromoteProfile) return;
    openUserProfile(c,{'id':msPromoteAccountId(pr),'name':'Promote',
      'avatar':msPromoString(
        pr,const ['promote_avatar','promoteAvatar'])});
  }
  void openAuthorProfile(BuildContext c){
    openUserProfile(c,{'id':authorId,'name':pr['name'],
      'avatar':ApiClient.instance.userMedia(pr,'avatar'),
      'school':pr['school'],'class_level':pr['class_level']});
  }
  String get _link=>msPromoString(pr,const ['link_url','linkUrl','link']);
  String get _whatsappDigits=>
    msPromoString(pr,const ['whatsapp','whatsapp_number'])
      .replaceAll(RegExp(r'[^0-9]'),'');
  /// External purpose fallback chain: the business link, then
  /// WhatsApp, then the Promote profile, never a dead tap.
  void openExternalTarget(BuildContext c,{bool whatsappFirst=false}){
    final wa=_whatsappDigits;
    if(whatsappFirst && wa.isNotEmpty){
      openLink('https://wa.me/$wa'); return;
    }
    if(_link.isNotEmpty){ openLink(_link); return; }
    if(wa.isNotEmpty){ openLink('https://wa.me/$wa'); return; }
    if(msPromoteAccountId(pr).isNotEmpty){ openPromoteProfile(c); return; }
    snack(c,'Link is opening soon.');
  }
  /// Like toggles the ORIGINAL post reaction (internal), with
  /// the count and Liked state updating instantly and then
  /// reconciling from the server response. External Like is
  /// the promote event plus local Liked state and count when
  /// the payload carries one. Double taps cannot race.
  Future<void> toggleLike() async {
    if(_likeBusy) return;
    final was=_liked;
    if(!internal){
      if(!was) event('like');
      setState((){
        _liked=!was;
        if(_likes!=null) {
          _likes=(_likes!+(was?-1:1)).clamp(0,1<<30);
        }
      });
      return;
    }
    if(postId.isEmpty){
      snack(context,'This post is opening soon.'); return;
    }
    final oldCount=likes;
    setState((){
      _likeBusy=true; _liked=!was;
      _likes=(oldCount+(was?-1:1)).clamp(0,1<<30);
    });
    if(!was) event('like');
    try{
      final r=await ApiClient.instance.postJson(
        '/api/posts/$postId/react',{'reaction':'love'});
      if(mounted && r is Map){
        setState((){
          final serverLikes=msPromoCount(
            Map<String,dynamic>.from(r),
            const ['likes','like_count','likeCount']);
          if(serverLikes!=null) _likes=serverLikes;
          if(r.containsKey('myReaction') ||
              r.containsKey('my_reaction')){
            _liked=msPromoString(Map<String,dynamic>.from(r),
              const ['myReaction','my_reaction']).isNotEmpty;
          } else if(r['liked'] is bool){
            _liked=r['liked']==true;
          }
          final serverComments=msPromoCount(
            Map<String,dynamic>.from(r),
            const ['comments','comment_count','commentCount']);
          if(serverComments!=null) _comments=serverComments;
          final serverShares=msPromoCount(
            Map<String,dynamic>.from(r),
            const ['shares','share_count','shareCount']);
          if(serverShares!=null) _shares=serverShares;
        });
      }
    }catch(e){
      if(mounted){
        setState((){ _liked=was; _likes=oldCount; });
        snack(context,'$e');
      }
    } finally {
      if(mounted) setState(()=>_likeBusy=false);
    }
  }
  void openComments(BuildContext c){
    event('comment');
    Navigator.push(c,MaterialPageRoute(builder:(_)=>
      CommentsScreen(postId:postId,post:postMap)));
  }
  void sharePromo(BuildContext c){
    event('share');
    if(internal){
      showPostShareSheet(c,postMap,onForwarded:(){
        if(!mounted) return;
        final next=msShareCountAfterForward(
          postMap,msSessionSharedPostIds);
        msSessionSharedPostIds.add(postId);
        setState(()=>_shares=next);
      });
    } else {
      copyText(c,'${pr['business'] ?? 'Promote'} - '
        '${pr['promo_text'] ?? pr['text'] ?? 'See this advert on MiddleSchools.'}'
        '${_link.isEmpty?'':' $_link'}');
    }
  }
  Future<void> addFriend(BuildContext c) async {
    if(_friendBusy || _friendRequested || _alreadyFriends) return;
    event('add_friend');
    if(!internal){ openExternalTarget(c,whatsappFirst:true); return; }
    if(authorId.isEmpty || _authorIsMe){
      snack(c,'This is your own post.'); return;
    }
    final accepting=_friendIncoming;
    setState(()=>_friendBusy=true);
    try{
      await ApiClient.instance.postJson(
        accepting ? '/api/friends/respond' : '/api/friends/request',
        accepting ? {'userId':authorId,'accept':true}
          : {'userId':authorId});
      if(mounted){
        setState((){
          if(accepting){ _friendStatus='friends'; }
          else { _friendSent=true; _friendStatus='requested'; }
        });
        snack(context,accepting
          ? 'You are now friends.' : 'Friend request sent.');
      }
    }catch(e){ if(mounted) snack(context,'$e'); }
    finally { if(mounted) setState(()=>_friendBusy=false); }
  }
  /// click / visit / message purpose tap, internal and
  /// external. Internal message opens the DM directly;
  /// internal click/visit opens the link or the author
  /// profile; external opens link or WhatsApp.
  void purposeTap(BuildContext c){
    event(purpose);
    if(purpose=='message'){
      if(internal && authorId.isNotEmpty && !_authorIsMe){
        Navigator.push(c,MaterialPageRoute(builder:(_)=>DmScreen(
          userId:authorId,name:'${pr['name'] ?? 'Student'}',
          avatar:ApiClient.instance.userMedia(pr,'avatar'),
          verified:hasVerifiedBadge({'name':pr['name']}),
          pinkBadge:isPinkBadge('${pr['name'] ?? ''}'))));
      } else if(internal){
        openAuthorProfile(c);
      } else {
        openExternalTarget(c,whatsappFirst:true);
      }
      return;
    }
    // click and visit
    if(_link.isNotEmpty){ openLink(_link); return; }
    if(internal){ openAuthorProfile(c); return; }
    openExternalTarget(c);
  }
  Widget actionBtn(IconData icon,String label,VoidCallback? onTap,
      {Key? key,Color? color})=>
    Expanded(child:InkWell(key:key,onTap:onTap,
      child:Padding(padding:const EdgeInsets.symmetric(vertical:8),
        child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[
          Icon(icon,size:18,color:color),const SizedBox(width:6),
          Flexible(child:FittedBox(fit:BoxFit.scaleDown,
            child:Text(label,style:TextStyle(fontSize:12.5,
              fontWeight:FontWeight.w800,color:color)))),
        ]))));
  Widget actionRow(BuildContext c,List<Widget> children){
    final dark=Theme.of(c).brightness==Brightness.dark;
    return Column(children:[
      const SizedBox(height:9),
      Divider(height:1,thickness:1,
        color:dark?const Color(0xFF2A2A2A):MsColors.line),
      Row(children:children)]);
  }
  String countLabel(int n,String singular,String plural)=>
    '$n ${n==1?singular:plural}';
  /// Counts row for the internal original (likes, comments,
  /// shares from /api/promoted, zero when an older payload
  /// omits them). External shows it only when counts arrive.
  Widget premiumPromoButton(BuildContext c){
    final premium=ApiClient.instance.isPremium;
    return Semantics(button:true,enabled:!premium,
      label:msPremiumPostButtonLabel(premium),
      child:Material(color:Colors.transparent,
        borderRadius:BorderRadius.circular(999),
        child:InkWell(
          key:const ValueKey('promote-premium-verified-button'),
          borderRadius:BorderRadius.circular(999),
          onTap:premium ? null : ()=>Navigator.push(c,
            MaterialPageRoute(builder:(_)=>const PremiumScreen())),
          child:Ink(
            decoration:BoxDecoration(
              borderRadius:BorderRadius.circular(999),
              gradient:const LinearGradient(
                begin:Alignment.topLeft,end:Alignment.bottomRight,
                colors:[Color(0xFFF6C453),Color(0xFFD4A017),
                  Color(0xFFF9E08A)]),
              boxShadow:const[BoxShadow(
                color:Color(0x73D4A017),blurRadius:10,
                offset:Offset(0,2))]),
            child:Padding(
              padding:const EdgeInsets.symmetric(
                horizontal:12,vertical:7),
              child:Row(mainAxisSize:MainAxisSize.min,children:[
                const Icon(ExpoIcons.shield_outlined,size:15,
                  color:Color(0xFF4A3200)),
                const SizedBox(width:5),
                Text(msPremiumPostButtonLabel(premium),
                  maxLines:1,softWrap:false,
                  style:const TextStyle(fontSize:13,
                    fontWeight:FontWeight.w800,
                    color:Color(0xFF4A3200))),
              ]))))));
  }
  Widget? countsRow(BuildContext c){
    if(!internal && _likes==null && _comments==null &&
        _shares==null) { return null; }
    const style=TextStyle(color:MsColors.muted,fontSize:12,
      fontWeight:FontWeight.w700);
    return Padding(key:const ValueKey('promote-counts'),
      padding:const EdgeInsets.only(top:9),
      child:Wrap(spacing:14,runSpacing:6,
        crossAxisAlignment:WrapCrossAlignment.center,children:[
        Text(countLabel(likes,'like','likes'),style:style),
        if(premiumPromo) premiumPromoButton(c)
        else Text(countLabel(comments,'comment','comments'),
          style:style),
        Text(countLabel(shares,'share','shares'),style:style),
      ]));
  }
  Widget likeBtn(BuildContext c)=>actionBtn(
    _liked?ExpoIcons.favorite:ExpoIcons.favorite_border,
    internal || _likes!=null
      ? '${_liked?'Liked':'Like'} $likes'
      : (_liked?'Liked':'Like'),
    _likeBusy?null:toggleLike,
    key:const ValueKey('promote-like'),
    color:_liked?MsColors.red:null);
  /// Every purpose, internal and external, has an action row.
  /// Internal always carries Like/Comment/Share on the
  /// original post (visibility and like included), plus its
  /// purpose button for click/visit/message/add_friend.
  /// External carries its purpose button plus Share, and
  /// Like for visibility/like.
  List<Widget> actionRows(BuildContext c){
    if(internal){
      final rows=<Widget>[actionRow(c,[
        likeBtn(c),
        // Official Premium post: Like / Share only, exactly like
        // the PWA Premium post; Get Verified sits in counts row.
        if(!premiumPromo) actionBtn(
          ExpoIcons.mode_comment_outlined,
          'Comment $comments',()=>openComments(c),
          key:const ValueKey('promote-comment')),
        actionBtn(ExpoIcons.share_outlined,
          'Share $shares',()=>sharePromo(c),
          key:const ValueKey('promote-share')),
      ])];
      if(purpose=='click' || purpose=='visit'){
        rows.add(actionRow(c,[
          actionBtn(ExpoIcons.campaign_outlined,
            purpose=='click'?'Click':'Visit',()=>purposeTap(c),
            key:const ValueKey('promote-purpose')),
        ]));
      } else if(purpose=='message'){
        rows.add(actionRow(c,[
          actionBtn(ExpoIcons.chat_bubble_outline,'Message',
            ()=>purposeTap(c),
            key:const ValueKey('promote-purpose')),
        ]));
      } else if(purpose=='add_friend'){
        rows.add(actionRow(c,[
          actionBtn(
            (_alreadyFriends || _friendRequested)
              ?ExpoIcons.check_circle
              :ExpoIcons.person_add_outlined,
            _authorIsMe?'Your post'
              :_alreadyFriends?'Friends'
              :_friendRequested?'Request sent'
              :_friendIncoming?'Accept friend request'
              :'Add friend',
            (_friendBusy || _friendRequested ||
              _alreadyFriends || _authorIsMe)
              ?null:()=>addFriend(c),
            key:const ValueKey('promote-purpose')),
        ]));
      }
      return rows;
    }
    final share=actionBtn(ExpoIcons.share_outlined,'Share',
      ()=>sharePromo(c),key:const ValueKey('promote-share'));
    switch(purpose){
      case 'click':
      case 'visit':
        return [actionRow(c,[
          actionBtn(ExpoIcons.campaign_outlined,
            purpose=='click'?'Click':'Visit',()=>purposeTap(c),
            key:const ValueKey('promote-purpose')),
          share,
        ])];
      case 'message':
        return [actionRow(c,[
          actionBtn(ExpoIcons.chat_bubble_outline,'Message',
            ()=>purposeTap(c),
            key:const ValueKey('promote-purpose')),
          share,
        ])];
      case 'add_friend':
        return [actionRow(c,[
          actionBtn(ExpoIcons.person_add_outlined,'Add friend',
            ()=>addFriend(c),
            key:const ValueKey('promote-purpose')),
          share,
        ])];
      default: // visibility, like, and any unknown purpose
        return [actionRow(c,[
          likeBtn(c),
          share,
          if(_link.isNotEmpty)
            actionBtn(ExpoIcons.campaign_outlined,'Visit',
              (){ event('visit'); openLink(_link); },
              key:const ValueKey('promote-purpose')),
        ])];
    }
  }
  @override Widget build(BuildContext c){
    if (internal &&
        ('${pr['post_id'] ?? ''}'.trim().isEmpty ||
         '${pr['author_id'] ?? ''}'.trim().isEmpty ||
         '${pr['name'] ?? ''}'.trim().isEmpty)) {
      return const SizedBox.shrink();
    }
    final media=ApiClient.instance
      .mediaUrl(pr['creative'] ?? pr['image']);
    final counts=countsRow(c);
    return MsCard(padding:const EdgeInsets.fromLTRB(14,11,14,4),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          // Promote header: avatar and name open the Promote
          // profile. Bundled logo always displays, zero
          // student data (the network avatar was blank on
          // Lite, same fix as SponsoredCard).
          Expanded(child:Semantics(button:true,
            label:'Open Promote profile',
            child:InkWell(key:const ValueKey('promote-profile-header'),
              onTap:()=>openPromoteProfile(c),
              borderRadius:BorderRadius.circular(12),
              child:Row(children:[
                ClipOval(child:Image.asset('assets/icon/icon-512.png',
                  width:36,height:36,fit:BoxFit.cover,cacheWidth:108)),
                const SizedBox(width:9),
                const Expanded(child:Column(
                  crossAxisAlignment:CrossAxisAlignment.start,children:[
                  VerifiedName(name:'Promote',size:14.5,
                    badge:true,pink:true),
                  Text('Admin - Sponsored',style:TextStyle(
                    color:MsColors.muted,fontSize:11.5,
                    fontWeight:FontWeight.w600)),
                ])),
              ])))),
          const SizedBox(width:8),
          Container(padding:const EdgeInsets.symmetric(
              horizontal:8,vertical:3),
            decoration:BoxDecoration(color:MsColors.grey,
              borderRadius:BorderRadius.circular(7)),
            child:const Text('Promoted',style:TextStyle(fontSize:10.5,
              fontWeight:FontWeight.w800,color:MsColors.black))),
        ]),
        const SizedBox(height:9),
        if(internal) ...[
          InkWell(
            onTap:()=>openAuthorProfile(c),
            child:Row(children:[
              MsAvatar(name:'${pr['name'] ?? 'Student'}',
                imageUrl:ApiClient.instance.userMedia(pr,'avatar'),radius:15),
              const SizedBox(width:8),
              Expanded(child:Column(
                crossAxisAlignment:CrossAxisAlignment.start,children:[
                VerifiedName(name:'${pr['name'] ?? 'Student'}',
                  size:13.5,badge:hasVerifiedBadge(
                    {'name':pr['name']}),
                  pink:isPinkBadge('${pr['name'] ?? ''}')),
                Text('${pr['class_level'] ?? ''} - ${pr['school'] ?? ''}',
                  maxLines:1,overflow:TextOverflow.ellipsis,
                  style:const TextStyle(color:MsColors.muted,
                    fontSize:11,fontWeight:FontWeight.w600)),
              ])),
            ])),
          if('${pr['text'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height:8),
            Text('${pr['text']}',style:const TextStyle(fontSize:13.5,
              height:1.38,fontWeight:FontWeight.w600))],
        ] else ...[
          if('${pr['business'] ?? ''}'.isNotEmpty)
            Text('${pr['business']}',style:const TextStyle(
              fontSize:14.5,fontWeight:FontWeight.w900)),
          if('${pr['promo_text'] ?? pr['text'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height:3),
            Text('${pr['promo_text'] ?? pr['text']}',style:const TextStyle(
              fontSize:13.5,height:1.38,fontWeight:FontWeight.w600))],
        ],
        if(media.isNotEmpty) ...[const SizedBox(height:9),
          ClipRRect(borderRadius:BorderRadius.circular(14),
            // Advert media shrinks way down (item 10): an
            // animated advert decodes at 360 wide with Data
            // Saver OFF and is a still picture with it ON;
            // an advert video uses the 360p-class rendition
            // and poster plus tap under Data Saver.
            child:isVideoMediaUrl(media)
              ? PostVideo(url:media,advert:true)
              : MsCachedImage(url:media,
                  fit:BoxFit.contain,width:double.infinity,
                  decodeWidth:720,
                  animatedDecodeWidth:kAnimatedAdvertDecodeWidth,
                  shrinkAnimated:true,stillWhenDataSaver:true,
                  // Reserve this creative's own remembered
                  // aspect while loading: a fixed tall frame
                  // collapsing to the real shape on
                  // scroll-back looped the feed.
                  reserveAspect:true,
                  // Advert banner must display: bundled
                  // artwork fallback inside the reserved
                  // frame, never a blank gap, zero data.
                  errorBuilder:()=>const Image(
                    image:AssetImage(
                      'assets/art/promote-visibility.png'),
                    fit:BoxFit.contain,
                    width:double.infinity,
                    height:double.infinity)))],
        if(counts!=null) counts,
        ...actionRows(c),
      ]));
  }
}

/// Approved Advertisement Sponsored card (ui-approved/home):
/// Advertisement pill + Sponsored, Back-to-School Essentials,
/// black Learn More pill, yellow school-supplies artwork.
/// The Smart Link opens only from that Learn More tap - never a
/// popup, never auto-opened.
class SponsoredCard extends StatefulWidget {
  const SponsoredCard({super.key});
  @override State<SponsoredCard> createState()=>_SponsoredCardState();
}
class _SponsoredCardState extends State<SponsoredCard> {
  // Adsterra Smart Link, opened only from Learn More inside this card.
  String smartLink='https://full-measure.org/4/4162804160d7424f0df76e48c546cc29';
  // Lite: every Sponsored card used to fetch /api/ad/like itself,
  // so one feed scroll fired the same request again and again.
  // One shared fetch per app session for all cards, scopes alike.
  static Future<String?>? _sharedLink;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    _sharedLink ??= () async {
      try{ final r=await ApiClient.instance.getJson('/api/ad/like');
        final backendLink='${(r as Map)['smartLink'] ?? r['smart_link'] ?? ''}';
        return backendLink.startsWith('https://') ? backendLink : null;
      }catch(_){ _sharedLink=null; return null; }
    }();
    final link=await _sharedLink;
    if(link!=null && mounted) setState(()=>smartLink=link);
  }
  Future<void> openSmartLink() async {
    // Smart Link only from this card tap, never popup/auto.
    final uri=Uri.tryParse(smartLink);
    if(uri!=null && uri.scheme=='https'){
      await launchUrl(uri,mode:LaunchMode.externalApplication);
    } else if(mounted) {
      snack(context,'Advertisement link is opening soon.');
    }
  }
  @override Widget build(BuildContext c){
    final dark=Theme.of(c).brightness==Brightness.dark;
    return MsCard(padding:const EdgeInsets.fromLTRB(14,11,14,12),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          // Advert profile picture: bundled logo, always displays,
          // zero student data (network avatar was blank on Lite).
          ClipOval(child:Image.asset('assets/icon/icon-512.png',
            width:36,height:36,fit:BoxFit.cover,cacheWidth:108)),
          const SizedBox(width:9),
          Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
            decoration:BoxDecoration(
              color:dark?const Color(0xFF1E1E1E):MsColors.grey,
              borderRadius:BorderRadius.circular(7)),
            child:const Text('Advertisement',style:TextStyle(fontSize:10.5,
              fontWeight:FontWeight.w800))),
          const SizedBox(width:8),
          const Text('Sponsored',style:TextStyle(color:MsColors.muted,
            fontSize:11.5,fontWeight:FontWeight.w600)),
          const Spacer(),
          const Icon(ExpoIcons.more_horiz,color:MsColors.muted,size:18),
        ]),
        const SizedBox(height:10),
        Row(crossAxisAlignment:CrossAxisAlignment.center,children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              const Text('Back-to-School\nEssentials',
                style:TextStyle(fontSize:18.5,height:1.08,
                  fontWeight:FontWeight.w900,letterSpacing:-0.5)),
              const SizedBox(height:5),
              const Text('Notebooks, pens, bags\n& more from \u20A6500.',
                style:TextStyle(color:MsColors.muted,fontSize:12,height:1.35,
                  fontWeight:FontWeight.w600)),
              const SizedBox(height:11),
              Material(color:MsColors.black,
                borderRadius:BorderRadius.circular(999),
                clipBehavior:Clip.antiAlias,
                child:InkWell(onTap:openSmartLink,
                  child:const Padding(padding:EdgeInsets.symmetric(
                      horizontal:14,vertical:8),
                    child:Row(mainAxisSize:MainAxisSize.min,children:[
                      Text('Learn More',style:TextStyle(color:Colors.white,
                        fontSize:12.5,fontWeight:FontWeight.w900)),
                      SizedBox(width:6),
                      Icon(ExpoIcons.arrow_forward,size:14,color:Colors.white),
                    ])))),
            ])),
          const SizedBox(width:12),
          // Yellow blob artwork with school supplies, as approved.
          SizedBox(width:118,height:100,child:Stack(children:[
            Positioned.fill(child:Container(decoration:const BoxDecoration(
              color:MsColors.yellow,
              borderRadius:BorderRadius.only(
                topLeft:Radius.circular(64),topRight:Radius.circular(28),
                bottomLeft:Radius.circular(28),
                bottomRight:Radius.circular(64))))),
            Positioned(right:10,top:8,child:Container(width:28,height:28,
              decoration:const BoxDecoration(color:Color(0xFFFFD968),
                shape:BoxShape.circle))),
            const Positioned(right:10,top:12,child:Text('SCHOOL\nSUPPLIES',
              textAlign:TextAlign.right,
              style:TextStyle(fontSize:7.5,height:1.15,
                fontWeight:FontWeight.w900,color:MsColors.black))),
            const Positioned(left:16,bottom:20,
              child:Icon(ExpoIcons.edit_outlined,size:28,color:MsColors.black)),
            const Positioned(right:22,bottom:26,
              child:Icon(ExpoIcons.backpack_outlined,size:52,
                color:MsColors.black)),
            const Positioned(left:30,bottom:10,
              child:Icon(ExpoIcons.menu_book_outlined,size:26,
                color:MsColors.black)),
          ])),
        ]),
      ]));
  }
}
