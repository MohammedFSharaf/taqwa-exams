import 'package:cloud_firestore/cloud_firestore.dart';

import 'clock.dart';
import 'daily.dart';
import 'repo.dart';

/// وقت الاختبار بتوقيت غزة (أو null)
DateTime? examTime(Map<String, dynamic> e) {
  final t = e['createdAt'];
  return t is Timestamp ? Clock.gz(t.toDate()) : null;
}

int _ms(dynamic t) => t is Timestamp ? t.millisecondsSinceEpoch : 0;

String _date(Map<String, dynamic> l) => (l['date'] ?? '').toString();

/// حسابات حلقة واحدة (بدون واجهة): حالة كل طالب، الجاهزية، المهلة، الأيام الفائتة…
/// تُبنى من البيانات الحالية للحلقة، وتُفحص لوحدها بدون شاشة.
class HalaqaDay {
  final String halaqaId;
  final List<Map<String, dynamic>> logs, exams, holidays;
  final Map<String, dynamic>? Function(String sid) progressOf;
  final List<int> sessionDays;
  final double minNew;
  final String today;

  HalaqaDay({
    required this.halaqaId,
    required this.logs,
    required this.exams,
    required this.holidays,
    required this.progressOf,
    required this.sessionDays,
    required this.minNew,
    required this.today,
  });

  List<Map<String, dynamic>> logsOf(String sid) => logs.where((l) => l['studentId'] == sid).toList();

  Map<String, dynamic>? logAt(String sid, String date) {
    for (final l in logs) {
      if (l['studentId'] == sid && l['date'] == date) return l;
    }
    return null;
  }

  Set<String> passedOf(String sid) => {
        for (final e in exams)
          if (e['studentId'] == sid && e['passed'] == true) '${e['type']}|${e['startJuz']}'
      };

  String _dayOfMs(int m) => m == 0 ? '' : dayKey(Clock.gz(DateTime.fromMillisecondsSinceEpoch(m)));

  /// تاريخ آخر اختبار للطالب (أي نتيجة)
  String lastExamDate(String sid) {
    var m = 0;
    for (final e in exams) {
      if (e['studentId'] != sid) continue;
      final x = _ms(e['createdAt']);
      if (x > m) m = x;
    }
    return _dayOfMs(m);
  }

  /// تاريخ آخر اختبار نجح فيه الطالب
  String lastPassDate(String sid) {
    var m = 0;
    for (final e in exams) {
      if (e['studentId'] != sid || e['passed'] != true) continue;
      final x = _ms(e['createdAt']);
      if (x > m) m = x;
    }
    return _dayOfMs(m);
  }

  /// اختبار الطالب في يوم (ليس اعتمادًا إداريًا) — الأحدث
  Map<String, dynamic>? examOn(String sid, String date) {
    Map<String, dynamic>? best;
    var bestMs = -1;
    for (final e in exams) {
      if (e['studentId'] != sid || e['approval'] == true) continue;
      final d = examTime(e);
      if (d == null || dayKey(d) != date) continue;
      final m = _ms(e['createdAt']);
      if (m > bestMs) {
        bestMs = m;
        best = e;
      }
    }
    return best;
  }

  /// جلسات الطالب قبل يوم (الأحدث أولًا)
  List<Map<String, dynamic>> before(String sid, String date) =>
      logsOf(sid).where((l) => _date(l).compareTo(date) < 0).toList()..sort((a, b) => _date(b).compareTo(_date(a)));

  bool hasLogAfter(String sid, String date) => logs.any((l) => l['studentId'] == sid && _date(l).compareTo(date) > 0);

  /// حالة الطالب من كل سجله
  DailyStatus status(Student s) =>
      dailyStatus(s.pathDir, s.pathStart, passedOf(s.id), logsOf(s.id), progressOf(s.id), minNew, fromKey: s.pathFrom);

  /// حالة الطالب كما كانت قبل يوم معيّن
  DailyStatus statusBefore(Student s, List<Map<String, dynamic>> before) =>
      dailyStatus(s.pathDir, s.pathStart, passedOf(s.id), before, progressOf(s.id), minNew, fromKey: s.pathFrom);

  /// الحالة بعد إضافة تسجيل (للمطلوب للجلسة القادمة)
  DailyStatus Function(Map<String, dynamic> draft) nextAfter(Student s, List<Map<String, dynamic>> before) {
    final passed = passedOf(s.id);
    return (draft) =>
        dailyStatus(s.pathDir, s.pathStart, passed, [...before, draft], progressOf(s.id), minNew, fromKey: s.pathFrom);
  }

  /// شرط الاختبار من السجل اليومي
  ExamReady readiness(Student s, List<Map<String, dynamic>> logs) =>
      examReadiness(s.pathDir, s.pathStart, passedOf(s.id), logs, progressOf(s.id), lastExamDate(s.id), fromKey: s.pathFrom);

  Set<String> get holidayDays => holidayDaysOf(holidays, halaqaId);

  /// الأيام المتبقية من مهلة المراجعة (أيام الإجازة لا تُحسب)
  int? deadline(Student s, DailyStatus st, List<Map<String, dynamic>> logs) => st.mode == 'review_exam'
      ? reviewDaysLeft(s.pathDir, st, logs, lastPassDate(s.id), holidays: holidayDays)
      : null;

  bool isHoliday(String date) => holidays.any((h) => h['id'] == 'all_$date' || h['id'] == '${halaqaId}_$date');
  bool isExtraSession(String date) => holidays.any((h) => h['id'] == 'x_${halaqaId}_$date');
  bool isSessionWeekday(DateTime d) => sessionDays.contains(jsDay(d));

  /// أيام تحفيظ من آخر 7 أيام لم يُسجَّل فيها الطالب (بعد أول تسجيل له، وليست إجازة، ولم يختبر فيها)
  List<String> missingDays(Student s) {
    final mine = logsOf(s.id);
    if (mine.isEmpty) return const [];
    final first = mine.map(_date).reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final n = DateTime.tryParse(today) ?? Clock.now();
    final out = <String>[];
    for (var i = 1; i <= 6; i++) {
      final d = DateTime(n.year, n.month, n.day - i);
      final k = dayKey(d);
      if (k.compareTo(first) < 0) continue;
      if (!isSessionWeekday(d) && !isExtraSession(k)) continue;
      if (isHoliday(k)) continue;
      if (mine.any((l) => l['date'] == k)) continue;
      if (examOn(s.id, k) != null) continue;
      out.add(k);
    }
    return out;
  }
}
