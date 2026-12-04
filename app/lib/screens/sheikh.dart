import 'package:material_symbols_icons/symbols.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../bio.dart';
import '../daily.dart';
import '../logic.dart';
import '../quran_data.dart';
import '../repo.dart';
import '../update_check.dart';
import 'gate.dart';
import 'ui.dart';
import 'sheikh_extra.dart';
import 'weekly.dart';
import 'widgets.dart';
import '../clock.dart';
import '../halaqa_day.dart';
import '../labels.dart';

// شاشة الشيخ مقسّمة لأجزاء من نفس المكتبة (تشترك في الأسماء الخاصة)
part 'sheikh_login.dart';
part 'sheikh_day.dart';
part 'sheikh_widgets.dart';

// ===================== شاشة الحلقة لليوم =====================
/// بيانات ثابتة لفحص الشاشة تلقائيًا دون قاعدة بيانات (لا تُستخدم في التطبيق)
class SheikhTestData {
  final List<Student> students;
  final List<Map<String, dynamic>> logs, exams, progress, holidays;
  final Map<String, dynamic> settings;
  const SheikhTestData({
    required this.students,
    this.logs = const [],
    this.exams = const [],
    this.progress = const [],
    this.holidays = const [],
    this.settings = const {},
  });
}

class SheikhHomeScreen extends StatefulWidget {
  final Map<String, dynamic> sheikh;
  final SheikhTestData? testData;
  const SheikhHomeScreen({super.key, required this.sheikh, this.testData});

  @override
  State<SheikhHomeScreen> createState() => _SheikhHomeScreenState();
}

class _SheikhHomeScreenState extends State<SheikhHomeScreen> {
  final List<StreamSubscription> _subs = [];
  List<Student> _students = [];
  List<Map<String, dynamic>> _logs = [], _progress = [], _exams = [], _holidays = [], _sheikhs = [];
  Map<String, dynamic> _settings = {};
  String _halaqaName = '';
  bool _loaded = false;
  int? _tab; // 0 الباقي، 1 تم (null = تلقائي)
  bool _searchOn = false;
  late bool _showLast;
  String _q = '';
  /// اختيارات سورة البداية قبل وصولها من قاعدة البيانات
  final Map<String, Map<String, String>> _ordLocal = {};

  String get _halaqaId => (widget.sheikh['halaqaId'] ?? '').toString();
  String get _sheikhName => (widget.sheikh['name'] ?? '').toString();
  String get _today => dayKey(Clock.now());

  List<int> get _sessionDays {
    final v = _settings['sessionDays'];
    if (v is List && v.isNotEmpty) return v.whereType<num>().map((e) => e.toInt()).toList();
    return const [6, 0, 2, 4];
  }

  double get _minNew => (_settings['minNewPages'] as num?)?.toDouble() ?? 1;
  double get _minReview => (_settings['minReviewPages'] as num?)?.toDouble() ?? 7;
  bool get _isSessionDay => _sessionDays.contains(jsDay(Clock.now()));
  bool get _holidayAll => _holidays.any((h) => h['id'] == 'all_$_today');
  bool get _holidayHalaqa => _holidays.any((h) => h['id'] == '${_halaqaId}_$_today');
  /// جلسة تحفيظ إضافية للحلقة كاملة في يوم ليس يوم تحفيظ (يُحسب فيها الغياب)
  bool get _extraHalaqa => _holidays.any((h) => h['id'] == 'x_${_halaqaId}_$_today');
  /// يوم ليس يوم تحفيظ ولا جلسة للحلقة: التسجيل مقفل إلا التسميع الإضافي لطالب
  bool get _locked => !_isSessionDay && !_extraHalaqa;

  @override
  void initState() {
    super.initState();
    final t = widget.testData;
    if (t != null) {
      _showLast = false;
      _students = t.students;
      _logs = t.logs;
      _exams = t.exams;
      _progress = t.progress;
      _holidays = t.holidays;
      _settings = t.settings;
      _halaqaName = 'حلقة تجريبية';
      _loaded = true;
      return;
    }
    _showLast = Repo.I.prefs.getBool('sheikh_show_last') ?? false;
    WidgetsBinding.instance.addPostFrameCallback((_) => checkForUpdate(context));
    void on<T>(Stream<T> s, void Function(T) f) => _subs.add(s.listen((v) {
          _hdCache = null; // بيانات جديدة ← إعادة الحساب
          if (mounted) setState(() => f(v));
        }, onError: (_) {}));
    on(Repo.I.students(_halaqaId), (List<Student> v) {
      _students = v;
      _loaded = true;
    });
    on(Repo.I.halaqaLogs(_halaqaId), (List<Map<String, dynamic>> v) => _logs = v);
    on(Repo.I.halaqaProgress(_halaqaId), (List<Map<String, dynamic>> v) {
      _progress = v;
      _ordLocal.clear(); // نسخة السيرفر تشمل اختيار الشيخ (وأي تعديل من الإدارة بعده)
    });
    on(Repo.I.halaqaExams(_halaqaId), (List<Map<String, dynamic>> v) => _exams = v);
    on(Repo.I.holidays(), (List<Map<String, dynamic>> v) => _holidays = v);
    on(Repo.I.settings(), (Map<String, dynamic> v) => _settings = v);
    on(Repo.I.sheikhs(), (List<Map<String, dynamic>> v) => _sheikhs = v);
    on(Repo.I.halaqat(), (List<Halaqa> v) {
      final h = v.where((x) => x.id == _halaqaId);
      _halaqaName = h.isEmpty ? '' : h.first.name;
    });
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  /// حسابات الحلقة (بدون واجهة) من البيانات الحالية
  HalaqaDay? _hdCache;
  /// تُبنى مرة وتُعاد ما دامت البيانات واليوم لم يتغيرا
  HalaqaDay get _hd {
    final c = _hdCache;
    if (c != null && c.today == _today) return c;
    return _hdCache = _newHd();
  }

  HalaqaDay _newHd() => HalaqaDay(
        halaqaId: _halaqaId,
        logs: _logs,
        exams: _exams,
        holidays: _holidays,
        progressOf: _prOf,
        sessionDays: _sessionDays,
        minNew: _minNew,
        today: _today,
      );

  /// شرط الاختبار من السجل اليومي (تسميع الجزء كاملًا في جلسة)
  ExamReady _readiness(Student s, List<Map<String, dynamic>> logs) => _hd.readiness(s, logs);

  /// مستند progress للطالب مع اختيارات سورة البداية المحلية
  Map<String, dynamic>? _prOf(String sid) {
    final pr = _progress.where((p) => p['id'] == sid);
    final base = pr.isEmpty ? null : pr.first;
    final loc = _ordLocal[sid];
    if (loc == null) return base;
    final jo = <String, dynamic>{};
    final old = base?['juzOrder'];
    if (old is Map) old.forEach((k, v) => jo['$k'] = v);
    jo.addAll(loc);
    return {...?base, 'juzOrder': jo};
  }

  /// حفظ سورة البداية في جزء
  void _pickJuzStart(Student s, int j, String v) {
    final k = juzOrdKey(s.pathDir, j);
    _hdCache = null;
    setState(() => (_ordLocal[s.id] ??= {})['$k'] = v);
    Repo.I.setJuzStart(s.id, _halaqaId, k, v, _sheikhName);
  }

  /// يحتاج اختيار سورة البداية قبل الحفظ في الجزء الحالي
  bool _needsStartChoice(Student s, DailyStatus st) =>
      st.juzNotStarted && juzHasChoice(s.pathDir, st.juz) && !st.ord.containsKey(juzOrdKey(s.pathDir, st.juz));

  List<Map<String, dynamic>> _logsOf(String sid) => _hd.logsOf(sid);

  /// تاريخ آخر اختبار نجح فيه الطالب
  String _lastPassDate(String sid) => _hd.lastPassDate(sid);

  /// اختبار الطالب اليوم (ليس اعتمادًا إداريًا): يُعدّ حضورًا، ولا يُسجَّل غائبًا مع الباقين
  Map<String, dynamic>? _todayExam(String sid) => _hd.examOn(sid, _today);

  static String examResultShort(Map<String, dynamic> e) => e['closed'] == true
      ? 'أُغلق'
      : e['passed'] == true
          ? 'ناجح ${fmt(e['total'])}'
          : 'لم يجتز ${fmt(e['total'])}';

  Map<String, dynamic>? _todayLog(String sid) => _hd.logAt(sid, _today);

  DailyStatus _statusOf(Student s) => _hd.status(s);

  Map<String, dynamic> _base(Student s, DailyStatus st) => {
        'halaqaId': _halaqaId,
        'studentName': s.name,
        'sheikhId': widget.sheikh['id'],
        'sheikhName': _sheikhName,
        'extraDay': !_isSessionDay,
        if (!_isSessionDay) 'extraHalaqa': _extraHalaqa,
        'holiday': _holidayAll || _holidayHalaqa,
        'mode': st.mode,
        'dir': s.pathDir,
        'notes': '',
      };

  void _quickRecite(Student s, DailyStatus st) {
    final p = memRangePages(s.pathDir, st.fromG!, st.suggestToG!, st.ord);
    Repo.I.saveLog(s.id, _today, prev: _todayLog(s.id), {
      ..._base(s, st),
      'status': 'recited',
      'newMem': {
        'fromG': st.fromG,
        'toG': st.suggestToG,
        'pages': p,
        'label': memRangeLabel(s.pathDir, st.fromG!, st.suggestToG!, st.ord),
      },
      'reviews': <Map<String, dynamic>>[],
      'newPages': p,
      'reviewPages': 0,
    });
  }

  void _quickStatus(Student s, DailyStatus st, String status) {
    Repo.I.saveLog(s.id, _today, prev: _todayLog(s.id), {
      ..._base(s, st),
      'status': status,
      'newMem': null,
      'reviews': <Map<String, dynamic>>[],
      'newPages': 0,
      'reviewPages': 0,
    });
  }

  static String statusText(String? s) => statusLabel(s);

  String? _warning(Map<String, dynamic> l, DailyStatus st) {
    if (l['status'] != 'recited' || l['holiday'] == true) return null;
    final np = ((l['newPages'] ?? 0) as num).toDouble();
    final rp = ((l['reviewPages'] ?? 0) as num).toDouble();
    if (l['newMem'] is Map && np < _minNew - 1e-9) return 'أقل من الحد الأدنى للحفظ (${fmt(_minNew)} صفحة)';
    if (l['newMem'] == null && st.isReview && rp < _minReview - 1e-9) {
      return 'أقل من الحد الأدنى للمراجعة (${fmt(_minReview)} صفحات)';
    }
    return null;
  }

  Future<void> _toggleHoliday() async {
    final on = !_holidayHalaqa;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(on ? 'اعتبار اليوم إجازة للحلقة؟' : 'إلغاء إجازة اليوم؟'),
        content: Text(on ? 'لن يُحسب غياب ولا تنبيهات على طلاب الحلقة اليوم.' : 'سيعود اليوم يوم تحفيظ عادي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok == true) Repo.I.setHalaqaHoliday(_halaqaId, _today, on, _sheikhName);
  }

  /// فتح أو إلغاء جلسة تحفيظ إضافية للحلقة كاملة
  Future<void> _toggleExtra() async {
    final on = !_extraHalaqa;
    if (!on && _logs.any((l) => l['date'] == _today)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا يمكن إلغاء الجلسة بعد التسجيل فيها — احذف التسجيلات أولًا من لوحة الإدارة')));
      return;
    }
    final ok = await showAppSheet<bool>(
      context,
      title: on ? 'جلسة تحفيظ للحلقة كاملة؟' : 'إلغاء جلسة التحفيظ الإضافية؟',
      builder: (ctx, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
            on
                ? '• يصبح اليوم يوم تحفيظ لهذه الحلقة.\n• يُسجَّل الحضور والغياب لكل الطلاب، ويُحسب الغياب كأي يوم تحفيظ.\n• يظهر في التقارير «جلسة إضافية».'
                : 'يعود اليوم يومًا ليس فيه تحفيظ، ويُقفل التسجيل.',
            style: TextStyle(color: ctx.txt, height: 1.8, fontSize: 14.5)),
        const SizedBox(height: 16),
        NavyButton(text: on ? 'نعم، ابدأ الجلسة' : 'نعم، ألغِ الجلسة', onPressed: () => Navigator.pop(ctx, true)),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.pop(ctx, false),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: const Text('إلغاء'),
        ),
      ]),
    );
    if (ok == true) Repo.I.setHalaqaExtra(_halaqaId, _today, on, _sheikhName);
  }

  /// لون نص ثانوي أوضح قليلًا (للقراءة بالشمس والأعمار الكبيرة)
  Color get _sub2 => Color.lerp(context.sub, context.txt, .28)!;

  Widget _header(DateTime now, int done, int recited, int absent, int tested, int pending, int total) {
    final nameList = _sheikhs
        .where((x) => x['halaqaId'] == _halaqaId)
        .map((x) => (x['name'] ?? '').toString())
        .where((n) => n.isNotEmpty)
        .toList();
    if (nameList.isEmpty && _sheikhName.isNotEmpty) nameList.add(_sheikhName);
    final holiday = _holidayAll || _holidayHalaqa;
    const months = arMonths;
    Widget card;
    if (_locked) {
      card = Panel(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const IconTile(Symbols.lock_rounded, tone: Tone.navy, size: 50),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('اليوم ليس يوم تحفيظ', style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 17)),
                Text(done == 0 ? 'لا غياب اليوم. التسميع إضافي فقط' : 'تسميع إضافي اليوم: ${studentsCount(done)}',
                    style: TextStyle(color: _sub2, fontSize: 13.5, height: 1.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          NavyButton(text: 'بدء جلسة تحفيظ للحلقة كاملة', onPressed: _toggleExtra),
        ]),
      );
    } else if (holiday) {
      card = Panel(
        color: context.goldBg,
        borderColor: context.goldBg,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const IconTile(Symbols.event_busy_rounded, tone: Tone.gold, size: 50),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_holidayAll ? 'إجازة للمركز اليوم' : 'إجازة للحلقة اليوم',
                    style: TextStyle(color: context.goldFg, fontWeight: FontWeight.w800, fontSize: 17)),
                Text('لا يُحسب غياب اليوم. من يسمّع يُسجَّل له حفظه ومراجعته.',
                    style: TextStyle(color: context.goldFg, fontSize: 13.5, height: 1.5)),
              ]),
            ),
          ]),
          if (!_holidayAll) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _toggleHoliday,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(46),
                foregroundColor: context.goldFg,
                side: BorderSide(color: context.goldFg.withOpacity(.5)),
              ),
              child: const Text('إلغاء الإجازة', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      );
    } else {
      Widget num(int n, String t) => Expanded(
            child: Column(children: [
              Text('$n', style: TextStyle(color: context.ink, fontSize: 23, fontWeight: FontWeight.w800, height: 1.2)),
              Text(t, style: TextStyle(color: _sub2, fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          );
      Widget sep() => Container(width: 1, height: 36, color: context.line);
      card = Panel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(children: [
          Row(children: [
            SizedBox(
              width: 66,
              height: 66,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: total == 0 ? 0 : done / total,
                    strokeWidth: 7,
                    strokeCap: StrokeCap.round,
                    backgroundColor: context.line,
                    color: okGreen,
                  ),
                ),
                Text('$done/$total', style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 15)),
              ]),
            ),
            const SizedBox(width: 14),
            num(recited, 'سمّع'),
            sep(),
            num(absent, 'غائب'),
            sep(),
            num(tested, 'اختبر'),
          ]),
          if (!_isSessionDay && _extraHalaqa)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Tag('جلسة تحفيظ إضافية للحلقة', fg: context.goldFg, bg: context.goldBg),
                const Spacer(),
                InkWell(
                  onTap: _toggleExtra,
                  child: Text('إلغاء الجلسة', style: TextStyle(color: context.accent, fontSize: 13.5, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          if (pending > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('لم يُرسل بعد: $pending — يُرسل تلقائيًا عند الاتصال',
                  style: TextStyle(color: context.goldFg, fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_halaqaName.isEmpty ? 'الحلقة' : _halaqaName,
                  style: TextStyle(color: context.ink, fontSize: 22, fontWeight: FontWeight.w800, height: 1.35)),
              Text('${dayName(now)} · ${now.day} ${months[now.month - 1]}',
                  style: TextStyle(color: context.accent, fontSize: 14, fontWeight: FontWeight.w700, height: 1.4)),
              if (nameList.isNotEmpty)
                Text('${nameList.length == 1 ? 'الشيخ' : 'المشايخ'}: ${nameList.join('، ')}',
                    style: TextStyle(color: _sub2, fontSize: 13, height: 1.4)),
            ]),
          ),
          Material(
            color: context.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: context.line)),
            child: InkWell(
              key: const Key('homeMenu'),
              borderRadius: BorderRadius.circular(14),
              onTap: _menu,
              child: SizedBox(width: 46, height: 46, child: Icon(Symbols.more_horiz_rounded, color: context.ink, weight: 600)),
            ),
          ),
        ]),
      ),
      card,
    ]);
  }

  /// قائمة «⋯»: الخيارات التي تُستعمل أحيانًا
  Future<void> _menu() async {
    haptic();
    final all = [..._students];
    bool tested(Student s) => _todayLog(s.id) == null && _todayExam(s.id) != null;
    final rest = all.where((s) => _todayLog(s.id) == null && !tested(s)).toList();
    final holiday = _holidayAll || _holidayHalaqa;
    Widget item(IconData ic, String t, {String? sub, Color? color, Tone tone = Tone.blue, Widget? trailing, VoidCallback? onTap}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              IconTile(ic, tone: tone, size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, style: TextStyle(color: color ?? context.ink, fontWeight: FontWeight.w700, fontSize: 16)),
                  if (sub != null) Text(sub, style: TextStyle(color: _sub2, fontSize: 12.5)),
                ]),
              ),
              if (trailing != null) trailing,
            ]),
          ),
        );
    await showAppSheet<void>(
      context,
      title: _halaqaName.isEmpty ? 'الحلقة' : _halaqaName,
      builder: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        item(Symbols.search_rounded, 'بحث عن طالب', onTap: () {
          Navigator.pop(ctx);
          setState(() => _searchOn = true);
        }),
        item(Symbols.checklist_rounded, 'سجل الأسبوع', tone: Tone.purple, sub: 'حضور وحفظ كل طالب خلال الأسبوع', onTap: () {
          Navigator.pop(ctx);
          _openWeek();
        }),
        item(Symbols.assignment_rounded, 'تقرير الشهر', tone: Tone.green, sub: 'حضور وحفظ الطلاب — إرسال واتساب', onTap: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => MonthReportScreen(
                  halaqaName: _halaqaName, students: [..._students], logs: [..._logs], exams: [..._exams])));
        }),
        item(Symbols.workspace_premium_rounded, 'ترتيب الحلقة', tone: Tone.gold, sub: 'لوحة الشرف: الأكثر حفظًا وحضورًا وأعلى العلامات', onTap: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => HalaqaRankingScreen(
                  halaqaName: _halaqaName, students: [..._students], logs: [..._logs], exams: [..._exams])));
        }),
        item(Symbols.assignment_turned_in_rounded, 'نتائج الاختبارات', tone: Tone.blue, sub: 'اختبارات طلاب الحلقة وعلاماتهم', onTap: () {
          Navigator.pop(ctx);
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => HalaqaExamsScreen(halaqaName: _halaqaName, students: [..._students], exams: [..._exams])));
        }),
        item(Symbols.history_rounded, 'آخر تسميع تحت كل طالب',
            trailing: Switch(
              value: _showLast,
              onChanged: (v) {
                _setShowLast(v);
                setSheet(() {});
              },
            ),
            onTap: () {
              _setShowLast(!_showLast);
              setSheet(() {});
            }),
        if (!_isSessionDay)
          item(Symbols.add_rounded, tone: Tone.green, _extraHalaqa ? 'إلغاء جلسة التحفيظ الإضافية' : 'جلسة تحفيظ إضافية للحلقة', onTap: () {
            Navigator.pop(ctx);
            _toggleExtra();
          }),
        if (!_holidayAll && !_locked)
          item(Symbols.event_busy_rounded, tone: Tone.gold, _holidayHalaqa ? 'إلغاء إجازة الحلقة' : 'إجازة للحلقة اليوم', onTap: () {
            Navigator.pop(ctx);
            _toggleHoliday();
          }),
        if (rest.isNotEmpty && !holiday && !_locked)
          item(Symbols.close_rounded, 'تسجيل الباقين غائبين', sub: studentsCount(rest.length), color: context.badFg, tone: Tone.red, onTap: () {
            Navigator.pop(ctx);
            _markRestAbsent(rest);
          }),
      ]),
    );
  }

  /// شو سمّع الطالب بالضبط وكم صفحة
  String _shortSummary(Map<String, dynamic> l) {
    if (l['status'] != 'recited') return '';
    final lines = <String>[if (l['holiday'] == true) 'جلسة بيوم إجازة'];
    final nm = l['newMem'];
    if (nm is Map) {
      lines.add('سمّع: ${nm['label'] ?? ''} (${fmtPages(((l['newPages'] ?? 0) as num).toDouble())} ص)');
    }
    final revs = ((l['reviews'] as List?) ?? []).whereType<Map>().toList();
    if (revs.isNotEmpty) {
      final labels = revs.map((r) => (r['label'] ?? '').toString()).join('، ');
      lines.add('${l['reviewOnly'] == true ? 'مراجعة فقط' : 'راجع'}: $labels (${fmtPages(((l['reviewPages'] ?? 0) as num).toDouble())} ص)');
    }
    return lines.isEmpty ? 'سمّع' : lines.join('\n');
  }

  Future<void> _longPress(Student s, DailyStatus st, Map<String, dynamic>? l) async {
    haptic();
    final r = await showAppSheet<String>(
      context,
      title: s.name,
      builder: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in const {'absent': 'غائب', 'excused': 'غائب بعذر', 'norecite': 'حضر ولم يسمّع'}.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => Navigator.pop(ctx, e.key),
                child: Text(e.value, style: TextStyle(fontSize: 16, color: ctx.ink, fontWeight: FontWeight.w700)),
              ),
            ),
          const SizedBox(height: 4),
          NavyButton(text: 'تسجيل مفصّل', onPressed: () => Navigator.pop(ctx, 'details')),
        ],
      ),
    );
    if (r == null) return;
    if (r == 'details') {
      _open(s, st, l);
    } else {
      _quickStatus(s, st, r);
      if (mounted) showSavedTick(context, sub: s.name);
    }
  }

  Future<void> _markRestAbsent(List<Student> todo) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الباقين غائبين؟'),
        content: Text('سيُسجَّل غياب ${studentsCount(todo.length)} لهذا اليوم. يمكن تعديل أي واحد بعدها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
    if (ok != true) return;
    for (final s in todo) {
      _quickStatus(s, _statusOf(s), 'absent');
    }
    if (mounted) showSavedTick(context, sub: 'سُجّل غياب ${studentsCount(todo.length)}');
  }

  /// نقطة البداية (نافذة من تحت)
  Future<void> _startSheet(Student s, DailyStatus st) async {
    final j = st.juz;
    if (j <= 0) return;
    final dir = s.pathDir;
    final hasChoice = juzHasChoice(dir, j);
    var start = juzStartOf(dir, j, st.ord);
    List<int> surahsNow() => surahsOfJuz(dir, j, {juzOrdKey(dir, j): start});
    List<int> ayahsIn(int x) {
      final r = unitRange(dir, j);
      final lo = r[0] > surahFirst(x) ? r[0] : surahFirst(x);
      final hi = r[1] < surahEnd(x) ? r[1] : surahEnd(x);
      return [for (var g = lo; g <= hi; g++) ayahNo(g)];
    }

    var fresh = true;
    var sel = surahsNow().first;
    var ay = ayahsIn(sel).last;
    final res = await showAppSheet<(int, String)?>(
      context,
      title: 'من أين يبدأ «${s.name}»؟',
      subtitle: 'مرة واحدة فقط، ثم يكمل التطبيق تلقائيًا',
      builder: (ctx, setS) {
        Widget opt(String t, bool on, VoidCallback f) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: on ? ctx.soft : ctx.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: on ? ctx.accent : ctx.line, width: on ? 2 : 1),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    haptic();
                    setS(f);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    child: Row(children: [
                      Icon(on ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                          color: on ? ctx.accent : ctx.sub, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ctx.ink))),
                    ]),
                  ),
                ),
              ),
            );
        final surahs = surahsNow();
        if (!surahs.contains(sel)) sel = surahs.first;
        final ayahs = ayahsIn(sel);
        if (!ayahs.contains(ay)) ay = ayahs.last;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasChoice) ...[
              Text('سورة البداية في الجزء ${unitNum(dir, j)}',
                  style: TextStyle(color: ctx.ink, fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 8),
              for (final v in const ['last', 'first'])
                opt('البدء بسورة ${juzStartSurahName(dir, j, v)}', start == v, () {
                  start = v;
                  sel = surahsNow().first;
                  ay = ayahsIn(sel).last;
                }),
              const SizedBox(height: 6),
            ],
            opt('يبدأ الجزء ${unitNum(dir, j)} من أوله', fresh, () => fresh = true),
            opt('حفظ حتى آية معيّنة', !fresh, () => fresh = false),
            if (!fresh) ...[
              Row(children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<int>(
                    value: sel,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'السورة'),
                    items: [for (final x in surahs) DropdownMenuItem(value: x, child: Text(surahName(x)))],
                    onChanged: (v) => setS(() {
                      sel = v ?? sel;
                      ay = ayahsIn(sel).last;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<int>(
                    value: ay,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'الآية'),
                    items: [for (final x in ayahs) DropdownMenuItem(value: x, child: Text('$x'))],
                    onChanged: (v) => setS(() => ay = v ?? ay),
                  ),
                ),
              ]),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('آخر آية حفظها. إذا أنهى الجزء كاملًا اختر آخر آية فيه.',
                    style: TextStyle(color: ctx.sub, fontSize: 12.5)),
              ),
            ],
            const SizedBox(height: 16),
            NavyButton(text: 'حفظ', onPressed: () => Navigator.pop(ctx, (fresh ? 0 : gidOf(sel, ay), start))),
          ],
        );
      },
    );
    if (res == null) return;
    if (hasChoice) _pickJuzStart(s, j, res.$2);
    Repo.I.setProgress(s.id, _halaqaId, res.$1 == 0 ? null : res.$1, _sheikhName);
    if (mounted) showSavedTick(context, title: 'تم تحديد موضع الحفظ', sub: s.name);
  }

  void _setShowLast(bool v) {
    haptic();
    Repo.I.prefs.setBool('sheikh_show_last', v);
    setState(() => _showLast = v);
  }

  /// جلسات الطالب قبل اليوم (الأحدث أولًا)
  List<Map<String, dynamic>> _before(String sid) => _hd.before(sid, _today);

  void _openWeek() {
    haptic();
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WeeklyScreen(
            halaqaId: _halaqaId, halaqaName: _halaqaName, students: [..._students], onEdit: editDay, missing: missingDays)));
  }

  /// تعديل تسجيل يوم سابق (آخر 7 أيام) من سجل الأسبوع
  /// أيام تحفيظ من آخر 7 أيام لم يُسجَّل فيها الطالب (بعد أول تسجيل له)
  List<String> missingDays(Student s) => _hd.missingDays(s);

  void editDay(Student s, String date) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => StudentDayScreen(
          student: s,
          ctxFn: (x) => _ctxAt(x, date),
          order: [s],
          halaqaId: _halaqaId,
          sheikhName: _sheikhName,
          minNew: _minNew,
          minReview: _minReview,
          date: date,
          builder: _dayScreen,
          onPickStart: _pickJuzStart,
        )));
  }

  /// سياق تعديل يوم سابق: الحالة محسوبة مما قبله، وإن كان بعده تسجيلات يُقفل الحفظ والتسميع
  DayCtx _ctxAt(Student s, String date) {
    final hd = _hd;
    final before = hd.before(s.id, date);
    final day = hd.logAt(s.id, date);
    final later = hd.hasLogAfter(s.id, date);
    final st = hd.statusBefore(s, before);
    final sessionDay = hd.isSessionWeekday(DateTime.tryParse(date) ?? Clock.now());
    final base = <String, dynamic>{
      ...(day == null
          ? {
              ..._base(s, st),
              'extraDay': !sessionDay,
              'extraHalaqa': !sessionDay,
              'holiday': false,
            }
          : day)
    }
      ..removeWhere((k, _) => const {
            'id', '_pending', 'updatedAt', 'clientAt', 'status', 'newMem', 'reviews', 'newPages', 'reviewPages', 'notes', 'reviewOnly'
          }.contains(k));
    base['editedBy'] = _sheikhName;
    if (!later) base['mode'] = st.mode;
    return DayCtx(st, day, base, before.take(5).toList(),
        ready: st.mode == 'review_exam' ? hd.readiness(s, before) : null,
        deadline: hd.deadline(s, st, before),
        next: later ? null : hd.nextAfter(s, before),
        extraOnly: day?['extraDay'] == true && day?['extraHalaqa'] != true,
        pastLocked: later);
  }

  void _logout() {
    Repo.I.setSheikhId(null);
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const GateScreen()), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final now = Clock.now();
    final all = [..._students];
    final numbers = {for (var i = 0; i < all.length; i++) all[i].id: i + 1};
    final students = _q.isEmpty ? all : all.where((s) => s.name.contains(_q)).toList();
    // من اختبر اليوم ولا جلسة له: حاضر، في قسم مستقل بلا زر تسجيل
    bool tested(Student s) => _todayLog(s.id) == null && _todayExam(s.id) != null;
    final todo = students.where((s) => _todayLog(s.id) == null && !tested(s)).toList();
    final testedList = students.where(tested).toList();
    final done = students.where((s) => _todayLog(s.id) != null).toList();
    final doneAll = all.where((s) => _todayLog(s.id) != null || tested(s)).toList();
    final todoAll = all.where((s) => _todayLog(s.id) == null && !tested(s)).toList();
    final absent = doneAll.where((s) {
      final l = _todayLog(s.id);
      return l != null && (l['status'] == 'absent' || l['status'] == 'excused');
    }).length;
    final pending = _logs.where((l) => l['_pending'] == true).length;
    final holiday = _holidayAll || _holidayHalaqa;
    final recitedN = doneAll.where((s) => _todayLog(s.id)?['status'] == 'recited').length;
    final testedN = all.where(tested).length;
    final searching = _q.isNotEmpty;
    // تبويبان: الباقي / تم (التلقائي: الباقي ما دام فيه طلاب)
    final tab = _tab ?? (todo.isNotEmpty ? 0 : 1);
    final doneShown = [...done, ...testedList];
    final shown = searching ? students : (tab == 0 ? todo : doneShown);
    final readyN = todoAll.where((s) {
      final st = _statusOf(s);
      return st.mode == 'review_exam' && _readiness(s, _logsOf(s.id)).ok;
    }).length;
    final canRun = !_locked && !holiday && todoAll.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const BrandTitle('السجل اليومي'),
        actions: [
          const SettingsButton(),
          TextButton(onPressed: _logout, child: Text('خروج', style: TextStyle(color: context.sub))),
        ],
      ),
      bottomNavigationBar: !_loaded || !canRun || searching
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(14, 6, 14, 12),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: brandNavy,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                onPressed: () => _runSequence(todoAll),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Text('تسجيل متتالي', style: TextStyle(fontFamily: 'Cairo', fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                    decoration: BoxDecoration(color: goldButton, borderRadius: BorderRadius.circular(10)),
                    child: Text('${todoAll.length}',
                        style: const TextStyle(color: goldInk, fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                ]),
              ),
            ),
      body: Column(children: [
        const OfflineBanner(),
        const ClockBanner(),
        Expanded(
          child: !_loaded
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                  children: [
                    _header(now, doneAll.length, recitedN, absent, testedN, pending, all.length),
                    if (_searchOn || searching)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          autofocus: _q.isEmpty,
                          decoration: InputDecoration(
                            hintText: 'بحث عن طالب',
                            prefixIcon: const Icon(Symbols.search_rounded),
                            isDense: true,
                            suffixIcon: IconButton(
                              icon: const Icon(Symbols.close_rounded),
                              onPressed: () => setState(() {
                                _q = '';
                                _searchOn = false;
                              }),
                            ),
                          ),
                          onChanged: (v) => setState(() => _q = v.trim()),
                        ),
                      ),
                    if (all.isEmpty)
                      const EmptyState(
                        icon: Symbols.groups_rounded,
                        title: 'لا يوجد طلاب في الحلقة',
                        text: 'تضيف الإدارة الطلاب من لوحة الإدارة، ويظهرون هنا مباشرة.',
                      ),
                    if (readyN > 0 && !searching && !_locked)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(color: context.goldBg, borderRadius: BorderRadius.circular(14)),
                        child: Text(readyN == 1 ? 'طالب جاهز للاختبار' : (readyN == 2 ? 'طالبان جاهزان للاختبار' : '$readyN طلاب جاهزون للاختبار'),
                            style: TextStyle(color: context.goldFg, fontWeight: FontWeight.w800, fontSize: 14)),
                      ),
                    if (all.isNotEmpty && !searching)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: PillChoice(
                          items: [
                            '${_locked ? 'الطلاب' : 'الباقي'} ${todo.length}',
                            '${_locked ? 'سمّعوا إضافيًا' : 'تم'} ${doneShown.length}',
                          ],
                          selected: tab,
                          onChanged: (i) {
                            haptic();
                            setState(() => _tab = i);
                          },
                        ),
                      ),
                    if (!_locked && all.isNotEmpty && todo.isEmpty && doneShown.isNotEmpty && !searching)
                      Panel(
                        color: context.okBg,
                        child: Row(children: [
                          Icon(Symbols.check_circle_rounded, color: context.okFg),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('سجّلت كل الطلاب اليوم — بارك الله فيك',
                                style: TextStyle(color: context.okFg, fontWeight: FontWeight.w800)),
                          ),
                        ]),
                      ),
                    if (shown.isNotEmpty)
                      Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: context.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: context.line),
                        ),
                        child: Column(children: [
                          for (var i = 0; i < shown.length; i++) ...[
                            if (i > 0) Divider(height: 1, thickness: 1, color: context.line),
                            _studentRow(shown[i], numbers[shown[i].id] ?? 0),
                          ],
                        ]),
                      ),
                    if (searching && shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text('لا يوجد طالب بهذا الاسم', textAlign: TextAlign.center, style: TextStyle(color: _sub2)),
                      ),
                    if (shown.isNotEmpty && !searching && !(holiday && tab == 0))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                        child: Text(
                            tab == 1
                                ? 'اضغط على أي طالب لتعديل تسجيله'
                                : _locked
                                    ? 'اضغط على طالب لتسميع إضافي له وحده'
                                    : holiday
                                        ? 'لا يُحسب غياب اليوم. من يسمّع يُسجَّل له حفظه ومراجعته.'
                                        : 'اضغط مطوّلًا على الطالب لتسجيل الغياب',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5, color: holiday && tab == 0 ? context.goldFg : _sub2)),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }

  /// تسجيل متتالي: يفتح الباقين واحدًا بعد الآخر (زر «التالي» في شاشة الطالب)
  void _runSequence(List<Student> rest) {
    if (rest.isEmpty) return;
    haptic();
    final order = [...rest];
    late Widget Function(Student) b;
    b = (s) => StudentDayScreen(
          student: s,
          ctxFn: _ctx,
          order: order,
          halaqaId: _halaqaId,
          sheikhName: _sheikhName,
          minNew: _minNew,
          minReview: _minReview,
          date: _today,
          builder: b,
          onPickStart: _pickJuzStart,
        );
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => b(order.first)));
  }

  Widget _studentRow(Student s, int number) {
    final st = _statusOf(s);
    final l = _todayLog(s.id);
    final exToday = _todayExam(s.id);
    final warn = l == null ? null : _warning(l, st);
    final status = l == null ? null : (l['status'] ?? '').toString();
    final (Color stFg, Color stBg) = switch (status) {
      'recited' => (context.okFg, context.okBg),
      'absent' => (context.badFg, context.badBg),
      'excused' => (context.goldFg, context.goldBg),
      'norecite' => (context.badFg, context.badBg),
      _ => (context.sub, context.field),
    };
    final Color avatar = l == null && _todayExam(s.id) != null ? okGreen : switch (status) {
      'recited' => okGreen,
      'absent' => badRed,
      'excused' => warnAmber,
      'norecite' => softRed,
      _ => mutedGrey,
    };
    final needChoice = l == null && _needsStartChoice(s, st);
    // الحفظ المقترح يُكمل سورة أكبر من صفحة ← تُفتح شاشة الطالب ليُسأل «كيف سمّعها؟»
    final askSplit = l == null && st.mode == 'memorize' && st.fromG != null && st.suggestToG != null &&
        splitQuestionSegs(s.pathDir, st.fromG!, st.suggestToG!, st.ord).isNotEmpty;
    final canQuick = !needChoice && !askSplit && l == null && st.mode == 'memorize' && st.fromG != null && st.suggestToG != null;
    String sub = st.title;
    Color subColor = context.sub;
    String? nextLine;
    if (canQuick || askSplit) {
      nextLine = 'التالي: ${memRangeLabel(s.pathDir, st.fromG!, st.suggestToG!, st.ord)}';
    } else if (needChoice) {
      nextLine = 'تحديد سورة البداية في الجزء';
    } else if (l != null && status == 'recited') {
      sub = _shortSummary(l);
      final np = nextPlan(s.pathDir, st, _minReview);
      if (np != null) nextLine = np.short;
    } else if (l != null) {
      sub = statusText(status);
    }
    if (st.mode == 'review_surah' && l == null) subColor = context.badFg;
    var ready = false;
    if (st.mode == 'review_exam') {
      final r = _readiness(s, _logsOf(s.id));
      ready = r.ok;
      if (l == null) {
        sub += r.ok
            ? ' · جاهز للاختبار ✓'
            : ' · قبل الاختبار: ${st.juzFrom == st.juzTo ? 'تسميع الجزء كاملًا في جلسة' : 'تسميع كل جزء كاملًا'}';
      }
    }
    final prog = l == null ? juzProgress(s.pathDir, st) : null;
    final deadline = _hd.deadline(s, st, _logsOf(s.id));
    final holiday = _holidayAll || _holidayHalaqa;
    Widget action;
    if (l == null && exToday != null) {
      action = Tag('✓ اختبر', fg: context.okFg, bg: context.okBg);
    } else if (_locked && l == null) {
      action = const SizedBox.shrink();
    } else if (_locked && l != null) {
      action = Tag(status == 'recited' ? '✓ إضافي' : statusText(status), fg: stFg, bg: stBg);
    } else if (l == null && holiday && st.mode == 'needs_start') {
      action = Tag('إجازة', fg: context.sub, bg: context.field);
    } else if (l != null) {
      action = Tag(statusText(status), fg: stFg, bg: stBg);
    } else if (st.mode == 'needs_start') {
      action = FilledButton.tonal(onPressed: () => _startSheet(s, st), child: const Text('تحديد موضع الحفظ'));
    } else if (needChoice) {
      action = FilledButton.tonal(onPressed: () => _open(s, st, l), child: const Text('سورة البداية'));
    } else if (askSplit) {
      action = FilledButton.tonal(onPressed: () => _open(s, st, l), child: const Text('تسجيل'));
    } else if (canQuick) {
      action = FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: brandBlue,
          foregroundColor: Colors.white,
          minimumSize: const Size(76, 46),
          textStyle: const TextStyle(fontFamily: 'Cairo', fontSize: 17, fontWeight: FontWeight.w800),
        ),
        onPressed: () {
          _quickRecite(s, st);
          showSavedTick(context, sub: s.name);
        },
        child: const Text('سمّع'),
      );
    } else {
      action = FilledButton.tonal(
        style: FilledButton.styleFrom(backgroundColor: context.soft, foregroundColor: context.accent),
        onPressed: () => _open(s, st, l),
        child: const Text('تسجيل'),
      );
    }
    final Color numBg = l == null && exToday == null ? context.soft : avatar.withOpacity(context.dark ? .28 : .14);
    final Color numFg = l == null && exToday == null ? context.accent : avatar;
    return InkWell(
      onTap: () {
        if (st.mode == 'needs_start' && l == null) {
          _startSheet(s, st);
        } else {
          _open(s, st, l);
        }
      },
      onLongPress: _locked ? null : () => _longPress(s, st, l),
      child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: numBg, shape: BoxShape.circle),
            child: Text('$number', style: TextStyle(color: numFg, fontWeight: FontWeight.w800, fontSize: 16)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                  Text(s.name + (s.pending ? ' (جديد)' : ''),
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.ink)),
                  if (ready && l == null) Tag('جاهز ✓', fg: context.okFg, bg: context.okBg),
                ]),
                if (nextLine != null && l == null)
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: needChoice ? '' : 'اليوم: '),
                      TextSpan(text: nextLine.replaceFirst('التالي: ', ''), style: TextStyle(color: context.accent, fontWeight: FontWeight.w800)),
                    ]),
                    style: TextStyle(color: _sub2, fontSize: 14, height: 1.5),
                  ),
                if (sub.isNotEmpty && !(l == null && canQuick))
                  Text(sub, style: TextStyle(color: subColor == context.sub ? _sub2 : subColor, fontSize: 13.5, height: 1.5)),
                if (l != null && nextLine != null)
                  Text(nextLine, style: TextStyle(color: context.accent, fontSize: 13, fontWeight: FontWeight.w700, height: 1.5)),
                if (_showLast && l == null)
                  () {
                    final rec = _before(s.id);
                    return rec.isEmpty
                        ? Text('لا يوجد تسميع سابق', style: TextStyle(color: context.sub, fontSize: 12))
                        : Padding(padding: const EdgeInsets.only(top: 5), child: LastRecital(recent: rec, compact: true));
                  }(),
                if (exToday != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Tag(l == null ? 'نتيجة الاختبار: ${examResultShort(exToday)}' : 'اختبر اليوم · ${examResultShort(exToday)}',
                        fg: exToday['passed'] == true ? context.okFg : context.badFg,
                        bg: exToday['passed'] == true ? context.okBg : context.badBg),
                  ),
                if (warn != null) Text(warn, style: TextStyle(color: context.goldFg, fontSize: 12)),
                if (deadline != null && st.step != null) DeadlineTag(deadline, st.step!.reviewDays),
                if (l != null && l['_pending'] == true)
                  Text('لم يُرسل بعد', style: TextStyle(color: context.goldFg, fontSize: 11.5)),
                if (prog != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 7, left: 40),
                    child: MiniBar(prog, color: ready ? okGreen : goldButton, height: 5),
                  ),
              ],
            ),
          ),
          if (action is! SizedBox) ...[
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: FittedBox(fit: BoxFit.scaleDown, child: action),
            ),
          ],
        ],
      ),
      ),
    );
  }

  /// بيانات الطالب لشاشة التسجيل: الحالة محسوبة بدون تسجيل اليوم (حتى يظهر المطلوب لليوم نفسه عند التعديل)
  DayCtx _ctx(Student s) {
    final hd = _hd;
    final before = hd.before(s.id, _today);
    final st = hd.statusBefore(s, before);
    return DayCtx(st, _todayLog(s.id), _base(s, st), before.take(5).toList(),
        ready: st.mode == 'review_exam' ? hd.readiness(s, before) : null,
        deadline: hd.deadline(s, st, before),
        next: hd.nextAfter(s, before),
        extraOnly: _locked);
  }

  void _open(Student s, DailyStatus st, Map<String, dynamic>? l) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _dayScreen(s)));
  }

  Widget _dayScreen(Student s) => StudentDayScreen(
        student: s,
        ctxFn: _ctx,
        order: [..._students],
        halaqaId: _halaqaId,
        sheikhName: _sheikhName,
        minNew: _minNew,
        minReview: _minReview,
        date: _today,
        builder: _dayScreen,
        onPickStart: _pickJuzStart,
      );
}

