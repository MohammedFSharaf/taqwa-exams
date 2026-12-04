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

  // فهرسة مرة واحدة لكل نسخة (النسخة تُبنى من جديد عند تغيّر البيانات) بدل تصفية كل السجل لكل طالب
  late final Map<String, List<Map<String, dynamic>>> _logsBy = () {
    final m = <String, List<Map<String, dynamic>>>{};
    for (final l in logs) {
      (m[(l['studentId'] ?? '').toString()] ??= []).add(l);
    }
    return m;
  }();
  late final Map<String, List<Map<String, dynamic>>> _examsBy = () {
    final m = <String, List<Map<String, dynamic>>>{};
    for (final e in exams) {
      (m[(e['studentId'] ?? '').toString()] ??= []).add(e);
    }
    return m;
  }();
  final Map<String, DailyStatus> _status = {};

  List<Map<String, dynamic>> logsOf(String sid) => [...?_logsBy[sid]];
  List<Map<String, dynamic>> _examsOf(String sid) => _examsBy[sid] ?? const [];

  Map<String, dynamic>? logAt(String sid, String date) {
    for (final l in _logsBy[sid] ?? const <Map<String, dynamic>>[]) {
      if (l['date'] == date) return l;
    }
    return null;
  }

  Set<String> passedOf(String sid) => {
        for (final e in _examsOf(sid))
          if (e['passed'] == true) '${e['type']}|${e['startJuz']}'
      };

  String _dayOfMs(int m) => m == 0 ? '' : dayKey(Clock.gz(DateTime.fromMillisecondsSinceEpoch(m)));

  /// تاريخ آخر اختبار للطالب (أي نتيجة)
  String lastExamDate(String sid) {
    var m = 0;
    for (final e in _examsOf(sid)) {
      final x = _ms(e['createdAt']);
      if (x > m) m = x;
    }
    return _dayOfMs(m);
  }

  /// تاريخ آخر اختبار نجح فيه الطالب
  String lastPassDate(String sid) {
    var m = 0;
    for (final e in _examsOf(sid)) {
      if (e['passed'] != true) continue;
      final x = _ms(e['createdAt']);
      if (x > m) m = x;
    }
    return _dayOfMs(m);
  }

  /// اختبار الطالب في يوم (ليس اعتمادًا إداريًا) — الأحدث
  Map<String, dynamic>? examOn(String sid, String date) {
    Map<String, dynamic>? best;
    var bestMs = -1;
    for (final e in _examsOf(sid)) {
      if (e['approval'] == true) continue;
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

  bool hasLogAfter(String sid, String date) => (_logsBy[sid] ?? const []).any((l) => _date(l).compareTo(date) > 0);

  /// حالة الطالب من كل سجله
  DailyStatus status(Student s) => _status[s.id] ??=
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
