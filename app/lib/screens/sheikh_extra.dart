import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../clock.dart';
import '../daily.dart';
import '../logic.dart';
import '../repo.dart';
import 'my_exams.dart';
import 'ui.dart';
import 'widgets.dart';

const arMonths = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];

DateTime? examTime(Map<String, dynamic> e) {
  final t = e['createdAt'];
  return t is Timestamp ? Clock.gz(t.toDate()) : null;
}

String examStepLabel(Map<String, dynamic> e) {
  final tp = (e['type'] as num?)?.toInt() ?? 1;
  final sj = (e['startJuz'] as num?)?.toInt() ?? 1, ej = (e['endJuz'] as num?)?.toInt() ?? sj;
  return juzLabel(sj, ej, type: tp, dir: (e['pathDir'] ?? 'desc').toString());
}

double _n(dynamic v) => v is num ? v.toDouble() : 0;

Widget _monthNav(BuildContext context, int offset, ValueChanged<int> set) {
  final n = Clock.now();
  final m = DateTime(n.year, n.month - offset, 1);
  return Panel(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    child: Row(children: [
      IconButton(
        tooltip: 'الشهر السابق',
        onPressed: () {
          haptic();
          set(offset + 1);
        },
        icon: Transform.flip(flipX: true, child: Icon(Symbols.chevron_left_rounded, color: context.accent)),
      ),
      Expanded(
        child: Column(children: [
          Text('${arMonths[m.month - 1]} ${m.year}',
              textAlign: TextAlign.center, style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 15.5)),
          if (offset == 0) Text('هذا الشهر', style: TextStyle(color: context.sub, fontSize: 11.5)),
        ]),
      ),
      IconButton(
        tooltip: 'الشهر التالي',
        onPressed: offset == 0
            ? null
            : () {
                haptic();
                set(offset - 1);
              },
        icon: Icon(Symbols.chevron_left_rounded, color: offset == 0 ? context.line : context.accent),
      ),
    ]),
  );
}

Widget _kpi(BuildContext context, String n, String l, {Color? color}) => Expanded(
      child: Panel(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Column(children: [
          FittedBox(child: Text(n, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: color ?? context.ink))),
          Text(l, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: context.sub)),
        ]),
      ),
    );

// ===================== نتائج اختبارات الحلقة =====================
class HalaqaExamsScreen extends StatefulWidget {
  final String halaqaName;
  final List<Student> students;
  final List<Map<String, dynamic>> exams;
  const HalaqaExamsScreen({super.key, required this.halaqaName, required this.students, required this.exams});

  @override
  State<HalaqaExamsScreen> createState() => _HalaqaExamsScreenState();
}

class _HalaqaExamsScreenState extends State<HalaqaExamsScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final ids = {for (final s in widget.students) s.id};
    final all = widget.exams.where((e) => ids.contains(e['studentId']) || ids.isEmpty).toList()
      ..sort((a, b) => (examTime(b) ?? DateTime(2000)).compareTo(examTime(a) ?? DateTime(2000)));
    final list = _q.isEmpty ? all : all.where((e) => (e['studentName'] ?? '').toString().contains(_q)).toList();
    final real = all.where((e) => e['approval'] != true && e['closed'] != true).toList();
    final pass = real.where((e) => e['passed'] == true).length;
    final rate = real.isEmpty ? null : (pass * 100 / real.length).round();
    final items = <Widget>[];
    String? lastMonth;
    for (final e in list) {
      final d = examTime(e);
      final m = d == null ? '' : '${arMonths[d.month - 1]} ${d.year}';
      if (m != lastMonth) {
        lastMonth = m;
        items.add(SectionLabel(m, color: context.accent));
      }
      items.add(_tile(e, d));
    }
    return Scaffold(
      appBar: AppBar(title: const BrandTitle('نتائج الاختبارات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          Row(children: [
            _kpi(context, '${all.length}', 'اختبار'),
            const SizedBox(width: 8),
            _kpi(context, '$pass', 'ناجح', color: context.okFg),
            const SizedBox(width: 8),
            _kpi(context, rate == null ? '—' : '$rate%', 'نسبة النجاح', color: context.accent),
          ]),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(hintText: 'بحث باسم الطالب', prefixIcon: Icon(Symbols.search_rounded), isDense: true),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          if (list.isEmpty)
            EmptyState(
              icon: Symbols.workspace_premium_rounded,
              title: _q.isEmpty ? 'لا توجد اختبارات لطلاب الحلقة بعد' : 'لا توجد نتائج',
            ),
          ...items,
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> e, DateTime? d) {
    final ap = e['approval'] == true, closed = e['closed'] == true, passed = e['passed'] == true;
    final (Color fg, Color bg) = ap || passed
        ? (context.okFg, context.okBg)
        : closed
            ? (context.goldFg, context.goldBg)
            : (context.badFg, context.badBg);
    final name = (e['studentName'] ?? '').toString();
    return Panel(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      onTap: () => MyExamsScreen.details(context, e),
      child: Row(children: [
        NameAvatar(name, color: fg, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$name${e['isRetest'] == true ? ' (إعادة)' : ''}',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: context.ink)),
            Text(examStepLabel(e), style: TextStyle(fontSize: 12.5, color: context.sub)),
            if (d != null)
              Text('${dayName(d)} ${d.day}/${d.month}${(e['examinerName'] ?? '').toString().isEmpty ? '' : ' · ${e['examinerName']}'}',
                  style: TextStyle(fontSize: 12, color: context.sub)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(children: [
          if (!ap && !closed)
            Text(fmt(e['total']), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: fg)),
          Tag(MyExamsScreen.resultText(e), fg: fg, bg: bg),
        ]),
      ]),
    );
  }
}

// ===================== تقرير الحلقة الشهري =====================
class StudentMonth {
  final Student s;
  int present = 0, absent = 0, excused = 0, passed = 0, exams = 0;
  double newPages = 0, reviewPages = 0;
  StudentMonth(this.s);
  int get counted => present + absent + excused;
  int? get att => counted == 0 ? null : (present * 100 / counted).round();
}

class MonthReport {
  final List<StudentMonth> rows;
  final String title;
  MonthReport(this.rows, this.title);

  int get present => rows.fold(0, (a, r) => a + r.present);
  int get counted => rows.fold(0, (a, r) => a + r.counted);
  int? get att => counted == 0 ? null : (present * 100 / counted).round();
  double get newPages => rows.fold(0.0, (a, r) => a + r.newPages);
  double get reviewPages => rows.fold(0.0, (a, r) => a + r.reviewPages);
  int get passed => rows.fold(0, (a, r) => a + r.passed);
  int get exams => rows.fold(0, (a, r) => a + r.exams);

  static MonthReport build(List<Student> students, List<Map<String, dynamic>> logs, List<Map<String, dynamic>> exams, int offset) {
    final n = Clock.now();
    final m = DateTime(n.year, n.month - offset, 1);
    final mk = dayKey(m).substring(0, 7);
    final by = {for (final s in students) s.id: StudentMonth(s)};
    final logDays = <String>{};
    for (final l in logs) {
      final d = (l['date'] ?? '').toString();
      final r = by[l['studentId']];
      if (r == null || !d.startsWith(mk)) continue;
      logDays.add('${l['studentId']}_$d');
      final extraOnly = l['extraDay'] == true && l['extraHalaqa'] != true;
      final st = l['status'];
      if (st == 'recited' || st == 'norecite') {
        if (!extraOnly) r.present++;
      } else if (l['holiday'] != true) {
        if (st == 'absent') r.absent++;
        if (st == 'excused') r.excused++;
      }
      r.newPages += _n(l['newPages']);
      r.reviewPages += _n(l['reviewPages']);
    }
    final examDays = <String>{};
    for (final e in exams) {
      final r = by[e['studentId']];
      final d = examTime(e);
      if (r == null || d == null || !dayKey(d).startsWith(mk) || e['approval'] == true) continue;
      r.exams++;
      if (e['passed'] == true) r.passed++;
      // يوم اختبار بدون تسجيل تسميع = حضور
      final k = '${e['studentId']}_${dayKey(d)}';
      if (!logDays.contains(k) && examDays.add(k)) r.present++;
    }
    final rows = by.values.toList()..sort((a, b) => a.s.name.compareTo(b.s.name));
    return MonthReport(rows, '${arMonths[m.month - 1]} ${m.year}');
  }

  String text(String halaqa) {
    final b = StringBuffer()
      ..writeln('📋 تقرير $halaqa — $title')
      ..writeln('الحضور: ${att == null ? '—' : '$att%'} · الحفظ: ${fmtPages(newPages)} ص · المراجعة: ${fmtPages(reviewPages)} ص')
      ..writeln('الاختبارات: $exams (ناجح $passed)')
      ..writeln();
    var i = 0;
    for (final r in rows) {
      i++;
      b.writeln('$i. ${r.s.name}: حضر ${r.present}${r.absent > 0 ? ' · غاب ${r.absent}' : ''}${r.excused > 0 ? ' · بعذر ${r.excused}' : ''}'
          ' · حفظ ${fmtPages(r.newPages)} ص · مراجعة ${fmtPages(r.reviewPages)} ص${r.passed > 0 ? ' · نجح في ${r.passed} اختبار' : ''}');
    }
    b.write('\nمركز التقوى لتعليم وتحفيظ القرآن الكريم');
    return b.toString();
  }
}

class MonthReportScreen extends StatefulWidget {
  final String halaqaName;
  final List<Student> students;
  final List<Map<String, dynamic>> logs, exams;
  const MonthReportScreen(
      {super.key, required this.halaqaName, required this.students, required this.logs, required this.exams});

  @override
  State<MonthReportScreen> createState() => _MonthReportScreenState();
}

class _MonthReportScreenState extends State<MonthReportScreen> {
  int _offset = 0;

  String get _hq => widget.halaqaName.isEmpty ? 'الحلقة' : widget.halaqaName;

  @override
  Widget build(BuildContext context) {
    final r = MonthReport.build(widget.students, widget.logs, widget.exams, _offset);
    final any = r.counted > 0 || r.exams > 0;
    return Scaffold(
      appBar: AppBar(title: const BrandTitle('تقرير الشهر')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          _monthNav(context, _offset, (v) => setState(() => _offset = v)),
          Row(children: [
            _kpi(context, r.att == null ? '—' : '${r.att}%', 'الحضور', color: context.okFg),
            const SizedBox(width: 8),
            _kpi(context, fmtPages(r.newPages), 'صفحة حفظ'),
            const SizedBox(width: 8),
            _kpi(context, fmtPages(r.reviewPages), 'صفحة مراجعة'),
            const SizedBox(width: 8),
            _kpi(context, '${r.passed}/${r.exams}', 'نجح/اختبر', color: context.accent),
          ]),
          SectionLabel('$_hq (${r.rows.length})'),
          if (!any)
            const EmptyState(icon: Symbols.assignment_rounded, title: 'لا يوجد تسجيل بهذا الشهر')
          else
            for (final x in r.rows) _row(x),
        ],
      ),
      bottomNavigationBar: !any
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                decoration: BoxDecoration(
                  color: context.surface,
                  boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))],
                ),
                child: Row(children: [
                  Expanded(
                    child: GoldButton(
                      text: 'إرسال واتساب',
                      onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(r.text(_hq))}'),
                          mode: LaunchMode.externalApplication),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(96, 52)),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: r.text(_hq)));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ التقرير')));
                    },
                    child: Text('نسخ', style: TextStyle(color: context.ink, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget _row(StudentMonth x) {
    final a = x.att;
    final color = a == null ? const Color(0xFF9AAAB6) : (a >= 80 ? okGreen : a >= 50 ? const Color(0xFFC88A12) : const Color(0xFFC0392B));
    Widget chip(String t, Color fg, Color bg) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 6, top: 4),
          child: Tag(t, fg: fg, bg: bg),
        );
    return Panel(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        NameAvatar(x.s.name, color: color, size: 42),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x.s.name, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: context.ink)),
            Wrap(children: [
              chip('حضر ${x.present}', context.okFg, context.okBg),
              if (x.absent > 0) chip('غاب ${x.absent}', context.badFg, context.badBg),
              if (x.excused > 0) chip('بعذر ${x.excused}', context.goldFg, context.goldBg),
              if (x.passed > 0) chip('نجح ${x.passed}', context.accent, context.soft),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('حفظ ${fmtPages(x.newPages)} ص · مراجعة ${fmtPages(x.reviewPages)} ص',
                  style: TextStyle(fontSize: 12.5, color: context.sub, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ===================== ترتيب الحلقة الشهري (لوحة الشرف) =====================
class HalaqaRanking {
  final String title;
  final List<StudentMonth> topNew, topAtt;
  final List<Map<String, dynamic>> topExams;
  HalaqaRanking(this.title, this.topNew, this.topAtt, this.topExams);

  static HalaqaRanking build(List<Student> students, List<Map<String, dynamic>> logs, List<Map<String, dynamic>> exams, int offset) {
    final r = MonthReport.build(students, logs, exams, offset);
    final topNew = r.rows.where((x) => x.newPages > 0).toList()
      ..sort((a, b) {
        final c = b.newPages.compareTo(a.newPages);
        return c != 0 ? c : b.reviewPages.compareTo(a.reviewPages);
      });
    final topAtt = r.rows.where((x) => x.counted >= 3 && (x.att ?? 0) > 0).toList()
      ..sort((a, b) {
        var c = (b.att ?? 0).compareTo(a.att ?? 0);
        if (c == 0) c = b.counted.compareTo(a.counted);
        return c != 0 ? c : b.newPages.compareTo(a.newPages);
      });
    final n = Clock.now();
    final m = DateTime(n.year, n.month - offset, 1);
    final mk = dayKey(m).substring(0, 7);
    final ids = {for (final s in students) s.id};
    final topExams = exams.where((e) {
      final d = examTime(e);
      return ids.contains(e['studentId']) && d != null && dayKey(d).startsWith(mk) &&
          e['passed'] == true && e['approval'] != true && e['closed'] != true && e['total'] is num;
    }).toList()
      ..sort((a, b) => (b['total'] as num).compareTo(a['total'] as num));
    return HalaqaRanking(r.title, topNew.take(5).toList(), topAtt.take(5).toList(), topExams.take(5).toList());
  }

  bool get isEmpty => topNew.isEmpty && topAtt.isEmpty && topExams.isEmpty;

  String text(String halaqa) {
    String medal(int i) => i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}.';
    final b = StringBuffer()..writeln('🏆 لوحة الشرف — $halaqa — $title');
    if (topNew.isNotEmpty) {
      b..writeln()..writeln('📖 الأكثر حفظًا:');
      for (var i = 0; i < topNew.length; i++) {
        b.writeln('${medal(i)} ${topNew[i].s.name} — ${fmtPages(topNew[i].newPages)} صفحة');
      }
    }
    if (topAtt.isNotEmpty) {
      b..writeln()..writeln('✅ الأكثر التزامًا بالحضور:');
      for (var i = 0; i < topAtt.length; i++) {
        b.writeln('${medal(i)} ${topAtt[i].s.name} — ${topAtt[i].att}%');
      }
    }
    if (topExams.isNotEmpty) {
      b..writeln()..writeln('⭐ أعلى علامات الاختبارات:');
      for (var i = 0; i < topExams.length; i++) {
        b.writeln('${medal(i)} ${topExams[i]['studentName'] ?? ''} — ${fmt(topExams[i]['total'])} (${examStepLabel(topExams[i])})');
      }
    }
    b.write('\nبارك الله فيهم ونفع بهم 🌿\nمركز التقوى لتعليم وتحفيظ القرآن الكريم');
    return b.toString();
  }
}

class HalaqaRankingScreen extends StatefulWidget {
  final String halaqaName;
  final List<Student> students;
  final List<Map<String, dynamic>> logs, exams;
  const HalaqaRankingScreen(
      {super.key, required this.halaqaName, required this.students, required this.logs, required this.exams});

  @override
  State<HalaqaRankingScreen> createState() => _HalaqaRankingScreenState();
}

class _HalaqaRankingScreenState extends State<HalaqaRankingScreen> {
  int _offset = 0;
  String get _hq => widget.halaqaName.isEmpty ? 'الحلقة' : widget.halaqaName;

  static const _medals = [Color(0xFFE0A80E), Color(0xFF9AA7B2), Color(0xFFB86E3A)];

  @override
  Widget build(BuildContext context) {
    final r = HalaqaRanking.build(widget.students, widget.logs, widget.exams, _offset);
    return Scaffold(
      appBar: AppBar(title: const BrandTitle('ترتيب الحلقة')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          _monthNav(context, _offset, (v) => setState(() => _offset = v)),
          if (r.isEmpty)
            const EmptyState(icon: Symbols.workspace_premium_rounded, title: 'لا توجد بيانات لهذا الشهر')
          else ...[
            _section(Symbols.assignment_rounded, Tone.green, 'الأكثر حفظًا', [
              for (final x in r.topNew) (x.s.name, '${fmtPages(x.newPages)} ص', 'مراجعة ${fmtPages(x.reviewPages)} ص'),
            ]),
            _section(Symbols.check_circle_rounded, Tone.blue, 'الأكثر التزامًا بالحضور', [
              for (final x in r.topAtt) (x.s.name, '${x.att}%', 'حضر ${x.present} من ${x.counted} جلسة'),
            ], empty: 'يظهر من حضر 3 جلسات أو أكثر'),
            _section(Symbols.workspace_premium_rounded, Tone.gold, 'أعلى علامات الاختبارات', [
              for (final e in r.topExams) ((e['studentName'] ?? '').toString(), fmt(e['total']), examStepLabel(e)),
            ], empty: 'لا يوجد ناجحون في اختبارات هذا الشهر'),
          ],
        ],
      ),
      bottomNavigationBar: r.isEmpty
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                decoration: BoxDecoration(
                  color: context.surface,
                  boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))],
                ),
                child: Row(children: [
                  Expanded(
                    child: GoldButton(
                      text: 'إرسال لوحة الشرف واتساب',
                      onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(r.text(_hq))}'),
                          mode: LaunchMode.externalApplication),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(80, 52)),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: r.text(_hq)));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم النسخ')));
                    },
                    child: Text('نسخ', style: TextStyle(color: context.ink, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget _section(IconData ic, Tone tone, String title, List<(String, String, String)> rows, {String? empty}) {
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconTile(ic, tone: tone, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 16))),
        ]),
        const SizedBox(height: 6),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(empty ?? 'لا توجد بيانات', style: TextStyle(color: context.sub, fontSize: 13)),
          ),
        for (var i = 0; i < rows.length; i++)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: i == 0 ? context.goldBg : context.soft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: i < 3 ? _medals[i] : context.line, shape: BoxShape.circle),
                child: Text('${i + 1}',
                    style: TextStyle(color: i < 3 ? Colors.white : context.sub, fontWeight: FontWeight.w800, fontSize: 14)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(rows[i].$1, style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(rows[i].$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: context.sub, fontSize: 12)),
                ]),
              ),
              Text(rows[i].$2, style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 17)),
            ]),
          ),
      ]),
    );
  }
}
