import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/expo_icons.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Correction 2 (Zenas, 2026-12-30): the Class section and
/// My Classes are different sections. Class is the class
/// community (header, classmates, composer, class posts).
/// My Classes is your class plus the whole week's timetable,
/// exactly like the PWA. The timetable lives here and is
/// rendered only by My Classes, never inside the Class feed.

const timetableDays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];

/// Timetable rows for one day, in server (period) order.
List<Map<String, dynamic>> timetableForDay(
        List<dynamic> timetable, String day) =>
    [
      for (final e in timetable)
        if ('${(e as Map)['day'] ?? ''}' == day)
          Map<String, dynamic>.from(e)
    ];

/// Today in Africa/Lagos (fixed UTC+1, no daylight saving),
/// as a timetable day name. Saturday and Sunday have no
/// school timetable, so they answer null and no day is
/// highlighted.
String? msLagosTimetableToday(DateTime now) {
  final lagos = now.toUtc().add(const Duration(hours: 1));
  if (lagos.weekday > 5) return null;
  return timetableDays[lagos.weekday - 1];
}

/// Whole-week timetable for My Classes: every day Monday to
/// Friday in one list, today highlighted, subjects in server
/// order. Everyone views; only the class rep sees Add/Edit
/// per day (the server also enforces rep-only on save).
class MsTimetableWeek extends StatelessWidget {
  final List<dynamic> timetable;
  final bool isClassRep;
  final String? repName;
  final String? today;
  final ValueChanged<String>? onEditDay;
  const MsTimetableWeek({
    super.key,
    required this.timetable,
    required this.isClassRep,
    this.repName,
    this.today,
    this.onEditDay,
  });

  @override
  Widget build(BuildContext c) {
    const bars = [MsColors.yellow, MsColors.red, MsColors.green];
    const tints = [Color(0xFFFFF0B8), Color(0xFFFFE0DE), Color(0xFFDDF3E4)];
    const icons = [
      ExpoIcons.calculate_outlined,
      ExpoIcons.menu_book_outlined,
      ExpoIcons.eco_outlined
    ];
    final dark = Theme.of(c).brightness == Brightness.dark;
    final todayName = today ?? msLagosTimetableToday(DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final day in timetableDays) ...[
        Builder(builder: (_) {
          final items = timetableForDay(timetable, day);
          final isToday = day == todayName;
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: isToday
                  ? Border.all(color: MsColors.black, width: 1.6)
                  : null,
            ),
            child: MsCard(
              padding: const EdgeInsets.all(13),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Row(children: [
                              Flexible(
                                  child: Text(day,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.4))),
                              if (isToday) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                      color: MsColors.black,
                                      borderRadius: BorderRadius.circular(20)),
                                  child: const Text('Today',
                                      style: TextStyle(
                                          color: MsColors.yellow,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900)),
                                ),
                              ],
                            ]),
                            const SizedBox(height: 2),
                            Text(
                                items.length == 1
                                    ? '1 subject'
                                    : '${items.length} subjects',
                                style: const TextStyle(
                                    color: MsColors.muted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600)),
                          ])),
                      if (isClassRep && onEditDay != null)
                        Material(
                            color: MsColors.black,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                                onTap: () => onEditDay!(day),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 7),
                                    child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(ExpoIcons.edit_outlined,
                                              size: 13, color: Colors.white),
                                          const SizedBox(width: 6),
                                          Text(items.isEmpty ? 'Add' : 'Edit',
                                              style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white)),
                                        ])))),
                    ]),
                    const SizedBox(height: 6),
                    if (items.isEmpty)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                              isClassRep
                                  ? 'No lessons for $day yet. Tap Add to set them.'
                                  : (repName == null || repName!.isEmpty)
                                      ? 'No lessons for $day yet.'
                                      : 'No lessons for $day yet. Your class rep ($repName) adds them.',
                              style: const TextStyle(
                                  color: MsColors.muted,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600))),
                    for (var i = 0; i < items.length; i++)
                      Builder(builder: (_) {
                        final t = items[i];
                        final period = '${t['period'] ?? ''}'.trim();
                        return Column(children: [
                          if (i > 0)
                            Divider(
                                height: 1,
                                thickness: 1,
                                indent: 14,
                                color: dark
                                    ? const Color(0xFF2A2A2A)
                                    : MsColors.line),
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(children: [
                                Container(
                                    width: 4,
                                    height: 42,
                                    decoration: BoxDecoration(
                                        color: bars[i % 3],
                                        borderRadius:
                                            BorderRadius.circular(3))),
                                const SizedBox(width: 11),
                                Container(
                                    width: 50,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 6, horizontal: 2),
                                    decoration: BoxDecoration(
                                        color: dark
                                            ? const Color(0xFF1E1E1E)
                                            : MsColors.grey,
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                    child: Text(
                                        period.isNotEmpty
                                            ? period
                                            : 'Period ${i + 1}',
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 11.5,
                                            height: 1.2))),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text('${t['subject'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: -0.2)),
                                      if ('${t['teacher'] ?? ''}'
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 1),
                                        Text('${t['teacher']}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: MsColors.muted,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600)),
                                      ],
                                    ])),
                                Container(
                                    width: 36,
                                    height: 36,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                        color: tints[i % 3],
                                        shape: BoxShape.circle),
                                    child: Icon(icons[i % 3],
                                        size: 18, color: MsColors.black)),
                              ])),
                        ]);
                      }),
                  ]),
            ),
          );
        }),
        const SizedBox(height: 10),
      ],
    ]);
  }
}

/// Rep-only day editor: period / subject / teacher rows saved
/// in one bulk call (POST /api/class/timetable/bulk). Removing
/// a row here removes it on save, because bulk replaces the
/// whole day server-side. Answers true when saved.
Future<bool> editTimetableDaySheet(
    BuildContext context, String day, List<dynamic> timetable) async {
  final existing = timetableForDay(timetable, day);
  final rows = <({
    TextEditingController period,
    TextEditingController subject,
    TextEditingController teacher
  })>[
    for (final t in existing)
      (
        period: TextEditingController(text: '${t['period'] ?? ''}'),
        subject: TextEditingController(text: '${t['subject'] ?? ''}'),
        teacher: TextEditingController(text: '${t['teacher'] ?? ''}')
      ),
    if (existing.isEmpty)
      (
        period: TextEditingController(),
        subject: TextEditingController(),
        teacher: TextEditingController()
      ),
  ];
  final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
          builder: (sheet, setSheet) => SafeArea(
              child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      16, 2, 16, 16 + MediaQuery.of(sheet).viewInsets.bottom),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$day timetable',
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 3),
                        const Text('Only you, the class rep, can edit this.',
                            style: TextStyle(
                                color: MsColors.muted, fontSize: 12.5)),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 380),
                            child: ListView.builder(
                                shrinkWrap: true,
                                itemCount: rows.length,
                                itemBuilder: (_, i) => Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Row(children: [
                                      SizedBox(
                                          width: 76,
                                          child: TextField(
                                              controller: rows[i].period,
                                              decoration: const InputDecoration(
                                                  hintText: 'Period',
                                                  isDense: true))),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child: TextField(
                                              controller: rows[i].subject,
                                              decoration: const InputDecoration(
                                                  hintText: 'Subject',
                                                  isDense: true))),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child: TextField(
                                              controller: rows[i].teacher,
                                              decoration: const InputDecoration(
                                                  hintText: 'Teacher',
                                                  isDense: true))),
                                      IconButton(
                                          icon: const Icon(ExpoIcons.close,
                                              size: 18,
                                              color: MsColors.muted),
                                          onPressed: rows.length <= 1
                                              ? null
                                              : () => setSheet(
                                                  () => rows.removeAt(i))),
                                    ])))),
                        if (rows.length < 15)
                          TextButton.icon(
                              onPressed: () => setSheet(() => rows.add((
                                    period: TextEditingController(),
                                    subject: TextEditingController(),
                                    teacher: TextEditingController()
                                  ))),
                              icon: const Icon(ExpoIcons.add, size: 16),
                              label: const Text('Add subject')),
                        const SizedBox(height: 8),
                        SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: MsColors.black,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(14))),
                                onPressed: () async {
                                  final items = [
                                    for (final r in rows)
                                      if (r.subject.text.trim().isNotEmpty)
                                        {
                                          'period': r.period.text.trim(),
                                          'subject': r.subject.text.trim(),
                                          'teacher': r.teacher.text.trim()
                                        }
                                  ];
                                  if (items.isEmpty) {
                                    snack(sheet, 'Add at least one subject.');
                                    return;
                                  }
                                  try {
                                    await ApiClient.instance.postJson(
                                        '/api/class/timetable/bulk',
                                        {'day': day, 'items': items});
                                    if (sheet.mounted) {
                                      Navigator.pop(sheet, true);
                                    }
                                  } catch (e) {
                                    if (sheet.mounted) snack(sheet, '$e');
                                  }
                                },
                                child: Text('Save $day timetable',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900)))),
                      ])))));
  // Dispose after the sheet exit animation finishes;
  // disposing now crashes the still-building TextFields.
  Future.delayed(const Duration(milliseconds: 400), () {
    for (final r in rows) {
      r.period.dispose();
      r.subject.dispose();
      r.teacher.dispose();
    }
  });
  return saved == true;
}
