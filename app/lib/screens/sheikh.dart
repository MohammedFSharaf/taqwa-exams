import 'package:material_symbols_icons/symbols.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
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

// ===================== دخول الشيخ (نموذج داخل شاشة الدخول) =====================
class SheikhLoginForm extends StatefulWidget {
  const SheikhLoginForm({super.key});

  @override
  State<SheikhLoginForm> createState() => _SheikhLoginFormState();
}

class _SheikhLoginFormState extends State<SheikhLoginForm> {
  String? _id = Repo.I.sheikhId;
  final _pin = TextEditingController();
  String? _error;

  bool _autoBio = false, _bioAvail = false, _bioWant = false, _showPin = false, _busy = false;

  @override
  void initState() {
    super.initState();
    Bio.available().then((v) {
      if (mounted) setState(() => _bioAvail = v);
    });
  }

  Future<void> _login(List<Map<String, dynamic>> list) async {
    final sh = list.where((x) => x['id'] == _id).toList();
    if (sh.isEmpty) {
      setState(() => _error = 'اختر اسمك');
      return;
    }
    final pin = _pin.text.trim();
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await sheikhLogin(_id!, pin, legacyPin: sh.first['pin']?.toString(), name: sh.first['name']?.toString());
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    if (Bio.sheikhId != null || (_bioAvail && _bioWant)) await Bio.setSheikh(_id, pin);
    if (!mounted) return;
    _enter(sh.first);
  }

  /// الدخول بالبصمة للشيخ
  Future<void> _bioLogin(List<Map<String, dynamic>> list) async {
    if (!await Bio.auth() || !mounted) return;
    final sh = list.where((x) => x['id'] == Bio.sheikhId).toList();
    String? err = sh.isEmpty ? 'x' : null;
    if (sh.isNotEmpty) {
      setState(() => _busy = true);
      err = await sheikhLogin(Bio.sheikhId!, Bio.sheikhPin ?? '',
          legacyPin: sh.first['pin']?.toString(), name: sh.first['name']?.toString());
      if (!mounted) return;
      setState(() => _busy = false);
    }
    if (err != null && err.startsWith('لا يوجد اتصال')) {
      setState(() {
        _showPin = true;
        _error = err;
      });
      return;
    }
    if (err != null) {
      await Bio.setSheikh(null, null);
      setState(() {
        _showPin = true;
        _error = 'تغيّر رمز الدخول — أدخله مرة واحدة لإعادة تفعيل البصمة';
      });
      return;
    }
    _id = Bio.sheikhId;
    _enter(sh.first);
  }

  void _enter(Map<String, dynamic> sheikh) {
    Repo.I.setSheikhId(_id);
    Repo.I.setLastRole('sheikh');
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => SheikhHomeScreen(sheikh: sheikh)),
      (r) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Halaqa>>(
      stream: Repo.I.halaqat(),
      builder: (context, hs) {
        final hNames = {for (final h in hs.data ?? <Halaqa>[]) h.id: h.name};
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: Repo.I.sheikhs(),
          builder: (context, snap) {
            final list = [...(snap.data ?? <Map<String, dynamic>>[])]
              ..sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
            if (list.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  snap.connectionState == ConnectionState.waiting
                      ? 'جارٍ التحميل...'
                      : 'لا توجد حسابات مشايخ — تضيفها الإدارة من لوحة الإدارة.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              );
            }
            final valid = list.any((x) => x['id'] == _id) ? _id : null;
            final bioOn = Bio.sheikhId != null && list.any((x) => x['id'] == Bio.sheikhId);
            if (bioOn && !_autoBio) {
              _autoBio = true;
              WidgetsBinding.instance.addPostFrameCallback((_) => _bioLogin(list));
            }
            if (bioOn && !_showPin) {
              final me = list.firstWhere((x) => x['id'] == Bio.sheikhId);
              return Column(children: [
                Text('${me['name'] ?? ''}', style: TextStyle(color: context.sub, fontWeight: FontWeight.w700)),
                BioPad(
                  onTap: () => _bioLogin(list),
                  passText: 'الدخول برمز الدخول',
                  onPassword: () => setState(() => _showPin = true),
                ),
              ]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: valid,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'اسم الشيخ'),
                  items: [
                    for (final x in list)
                      DropdownMenuItem(
                        value: x['id'] as String,
                        child: Text('${x['name'] ?? ''} — ${hNames[x['halaqaId']] ?? ''}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _id = v),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(labelText: 'رمز الدخول', prefixIcon: Icon(Symbols.lock_rounded)),
                  onSubmitted: (_) => _login(list),
                ),
                if (_bioAvail && Bio.sheikhId == null)
                  BioCheck(value: _bioWant, onChanged: (v) => setState(() => _bioWant = v)),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: context.badFg, fontWeight: FontWeight.w700)),
                  ),
                const SizedBox(height: 18),
                _busy
                    ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
                    : BigButton(icon: Symbols.login_rounded, text: 'دخول', onPressed: () => _login(list), gold: true),
              ],
            );
          },
        );
      },
    );
  }
}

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

  /// شرط الاختبار من السجل اليومي (تسميع الجزء كاملًا في جلسة)
  ExamReady _readiness(Student s, List<Map<String, dynamic>> logs) {
    final mine = _exams.where((e) => e['studentId'] == s.id);
    final passed = {
      for (final e in mine)
        if (e['passed'] == true) '${e['type']}|${e['startJuz']}'
    };
    var m = 0;
    for (final e in mine) {
      final t = e['createdAt'];
      final ms = t is Timestamp ? t.millisecondsSinceEpoch : 0;
      if (ms > m) m = ms;
    }
    final last = m == 0 ? '' : dayKey(Clock.gz(DateTime.fromMillisecondsSinceEpoch(m)));
    return examReadiness(s.pathDir, s.pathStart, passed, logs, _prOf(s.id), last, fromKey: s.pathFrom);
  }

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
    setState(() => (_ordLocal[s.id] ??= {})['$k'] = v);
    Repo.I.setJuzStart(s.id, _halaqaId, k, v, _sheikhName);
  }

  /// يحتاج اختيار سورة البداية قبل الحفظ في الجزء الحالي
  bool _needsStartChoice(Student s, DailyStatus st) =>
      st.juzNotStarted && juzHasChoice(s.pathDir, st.juz) && !st.ord.containsKey(juzOrdKey(s.pathDir, st.juz));

  List<Map<String, dynamic>> _logsOf(String sid) => _logs.where((l) => l['studentId'] == sid).toList();

  /// تاريخ آخر اختبار نجح فيه الطالب
  String _lastPassDate(String sid) {
    var m = 0;
    for (final e in _exams) {
      if (e['studentId'] != sid || e['passed'] != true) continue;
      final t = e['createdAt'];
      final ms = t is Timestamp ? t.millisecondsSinceEpoch : 0;
      if (ms > m) m = ms;
    }
    return m == 0 ? '' : dayKey(Clock.gz(DateTime.fromMillisecondsSinceEpoch(m)));
  }
  /// اختبار الطالب اليوم (ليس اعتمادًا إداريًا): يُعدّ حضورًا، ولا يُسجَّل غائبًا مع الباقين
  Map<String, dynamic>? _todayExam(String sid) {
    Map<String, dynamic>? best;
    var bestMs = -1;
    for (final e in _exams) {
      if (e['studentId'] != sid || e['approval'] == true) continue;
      final t = e['createdAt'];
      if (t is! Timestamp) continue;
      final d = Clock.gz(t.toDate());
      if (dayKey(d) != _today) continue;
      if (d.millisecondsSinceEpoch > bestMs) {
        bestMs = d.millisecondsSinceEpoch;
        best = e;
      }
    }
    return best;
  }

  static String examResultShort(Map<String, dynamic> e) => e['closed'] == true
      ? 'أُغلق'
      : e['passed'] == true
          ? 'ناجح ${fmt(e['total'])}'
          : 'لم يجتز ${fmt(e['total'])}';

  Map<String, dynamic>? _todayLog(String sid) {
    final x = _logs.where((l) => l['id'] == '${sid}_$_today');
    return x.isEmpty ? null : x.first;
  }

  DailyStatus _statusOf(Student s) {
    final passed = {
      for (final e in _exams)
        if (e['studentId'] == s.id && e['passed'] == true) '${e['type']}|${e['startJuz']}'
    };
    return dailyStatus(s.pathDir, s.pathStart, passed, _logsOf(s.id), _prOf(s.id), _minNew,
        fromKey: s.pathFrom);
  }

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

  static String statusText(String? s) => switch (s) {
        'recited' => 'سمّع',
        'norecite' => 'لم يسمّع',
        'absent' => 'غائب',
        'excused' => 'غائب بعذر',
        _ => '',
      };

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
    const months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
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
  List<Map<String, dynamic>> _before(String sid) => _logsOf(sid)
      .where((l) => (l['date'] ?? '').toString().compareTo(_today) < 0)
      .toList()
    ..sort((a, b) => (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()));

  void _openWeek() {
    haptic();
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WeeklyScreen(
            halaqaId: _halaqaId, halaqaName: _halaqaName, students: [..._students], onEdit: editDay, missing: missingDays)));
  }

  /// تعديل تسجيل يوم سابق (آخر 7 أيام) من سجل الأسبوع
  /// أيام تحفيظ من آخر 7 أيام لم يُسجَّل فيها الطالب (بعد أول تسجيل له)
  List<String> missingDays(Student s) {
    final mine = _logsOf(s.id);
    if (mine.isEmpty) return const [];
    final first = mine.map((l) => (l['date'] ?? '').toString()).reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
    final n = Clock.now();
    final out = <String>[];
    for (var i = 1; i <= 6; i++) {
      final d = DateTime(n.year, n.month, n.day - i);
      final k = dayKey(d);
      if (k.compareTo(first) < 0) continue;
      final session = _sessionDays.contains(jsDay(d)) || _holidays.any((h) => h['id'] == 'x_${_halaqaId}_$k');
      if (!session) continue;
      if (_holidays.any((h) => h['id'] == 'all_$k' || h['id'] == '${_halaqaId}_$k')) continue;
      if (mine.any((l) => l['date'] == k)) continue;
      if (_exams.any((e) => e['studentId'] == s.id && e['approval'] != true && examTime(e) != null && dayKey(examTime(e)!) == k)) continue;
      out.add(k);
    }
    return out;
  }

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
    final all = _logsOf(s.id);
    final before = all.where((l) => (l['date'] ?? '').toString().compareTo(date) < 0).toList()
      ..sort((a, b) => (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()));
    final dl = all.where((l) => l['date'] == date);
    final day = dl.isEmpty ? null : dl.first;
    final later = all.any((l) => (l['date'] ?? '').toString().compareTo(date) > 0);
    final passed = {
      for (final e in _exams)
        if (e['studentId'] == s.id && e['passed'] == true) '${e['type']}|${e['startJuz']}'
    };
    final st = dailyStatus(s.pathDir, s.pathStart, passed, before, _prOf(s.id), _minNew, fromKey: s.pathFrom);
    final dd = DateTime.tryParse(date) ?? Clock.now();
    final sessionDay = _sessionDays.contains(jsDay(dd));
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
            'id', 'updatedAt', 'clientAt', 'status', 'newMem', 'reviews', 'newPages', 'reviewPages', 'notes', 'reviewOnly'
          }.contains(k));
    base['editedBy'] = _sheikhName;
    if (!later) base['mode'] = st.mode;
    return DayCtx(st, day, base, before.take(5).toList(),
        ready: st.mode == 'review_exam' ? _readiness(s, before) : null,
        deadline: st.mode == 'review_exam' ? reviewDaysLeft(s.pathDir, st, before, _lastPassDate(s.id), holidays: holidayDaysOf(_holidays, _halaqaId)) : null,
        next: later
            ? null
            : (draft) => dailyStatus(s.pathDir, s.pathStart, passed, [...before, draft], _prOf(s.id), _minNew,
                fromKey: s.pathFrom),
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
                        style: const TextStyle(color: Color(0xFF3B2C00), fontWeight: FontWeight.w800, fontSize: 14)),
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
      'absent' => const Color(0xFFC0392B),
      'excused' => const Color(0xFFC88A12),
      'norecite' => const Color(0xFFE57373),
      _ => const Color(0xFF9AAAB6),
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
    final deadline = st.mode == 'review_exam' ? reviewDaysLeft(s.pathDir, st, _logsOf(s.id), _lastPassDate(s.id), holidays: holidayDaysOf(_holidays, _halaqaId)) : null;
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
    final all = _logsOf(s.id);
    final before = all.where((l) => (l['date'] ?? '').toString().compareTo(_today) < 0).toList()
      ..sort((a, b) => (b['date'] ?? '').toString().compareTo((a['date'] ?? '').toString()));
    final passed = {
      for (final e in _exams)
        if (e['studentId'] == s.id && e['passed'] == true) '${e['type']}|${e['startJuz']}'
    };
    final st = dailyStatus(s.pathDir, s.pathStart, passed, before, _prOf(s.id), _minNew,
        fromKey: s.pathFrom);
    return DayCtx(st, _todayLog(s.id), _base(s, st), before.take(5).toList(),
        ready: st.mode == 'review_exam' ? _readiness(s, before) : null,
        deadline: st.mode == 'review_exam' ? reviewDaysLeft(s.pathDir, st, before, _lastPassDate(s.id), holidays: holidayDaysOf(_holidays, _halaqaId)) : null,
        next: (draft) => dailyStatus(s.pathDir, s.pathStart, passed, [...before, draft], _prOf(s.id), _minNew,
            fromKey: s.pathFrom),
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

/// سياق تسجيل طالب
class DayCtx {
  final DailyStatus st;
  final Map<String, dynamic>? todayLog;
  final Map<String, dynamic> base;
  final List<Map<String, dynamic>> recent; // آخر الجلسات قبل اليوم (الأحدث أولًا)
  final ExamReady? ready; // شرط الاختبار (قبل تسجيل اليوم)
  final int? deadline; // الأيام المتبقية من مهلة المراجعة
  final DailyStatus Function(Map<String, dynamic> draft)? next; // الحالة بعد تسجيل اليوم
  final bool extraOnly; // تسميع إضافي لطالب في يوم ليس يوم تحفيظ (بدون غياب)
  final bool pastLocked; // يوم سابق بعده تسجيلات: تعديل الحضور (بدون تسميع) والملاحظة فقط
  DayCtx(this.st, this.todayLog, this.base, this.recent,
      {this.ready, this.deadline, this.next, this.extraOnly = false, this.pastLocked = false});
}

// ===================== تسجيل طالب لليوم =====================
class StudentDayScreen extends StatefulWidget {
  final Student student;
  final DayCtx Function(Student) ctxFn;
  final List<Student> order;
  final String halaqaId, sheikhName, date;
  final double minNew, minReview;
  final Widget Function(Student) builder;
  final void Function(Student, int, String) onPickStart;
  const StudentDayScreen({
    super.key,
    required this.student,
    required this.ctxFn,
    required this.order,
    required this.halaqaId,
    required this.sheikhName,
    required this.minNew,
    required this.minReview,
    required this.date,
    required this.builder,
    required this.onPickStart,
  });

  @override
  State<StudentDayScreen> createState() => _StudentDayScreenState();
}

class _StudentDayScreenState extends State<StudentDayScreen> {
  late final DayCtx _c = widget.ctxFn(widget.student);
  String _att = 'recited';
  bool _hasNew = false;
  int? _from, _to;
  final List<Map<String, dynamic>> _reviews = [];
  final _notes = TextEditingController();
  bool _showNote = false;

  // نقطة البداية
  int? _startSurah, _startAyah;
  // سورة البداية في الجزء
  String? _startSel;
  bool _editStart = false;
  // كيف سمّع السورة: true على دفعات، false متصلة، null لم يُحدَّد
  bool? _split;

  String get _dir => widget.student.pathDir;
  DailyStatus get _st => _c.st;
  MemOrder get _o => memOrder(_dir, _st.ord);
  JuzOrd get _ord => _st.ord;

  /// السور التي يُسأل عنها «كيف سمّعها؟» (إن وُجدت)
  List<List<int>>? get _splitSeg {
    final withNew = _att == 'recited' && _hasNew && _canNew && _from != null && _to != null;
    if (!withNew) return null;
    final segs = splitQuestionSegs(_dir, _from!, _to!, _ord);
    return segs.isEmpty ? null : segs;
  }

  bool get _juzChoice => _st.juz > 0 && juzHasChoice(_dir, _st.juz) && _st.step?.type == 1;
  bool get _startChosen => _ord.containsKey(juzOrdKey(_dir, _st.juz));
  bool get _startLocked => !_st.juzNotStarted || _c.todayLog?['newMem'] is Map;
  /// يظهر اختيار سورة البداية بدل بطاقة التسميع
  bool get _askStart => _juzChoice && !_startLocked && (!_startChosen || _editStart);

  /// خيارا سورة البداية (للجزء j)
  Widget _startTiles(int j, String cur, ValueChanged<String> on) {
    Widget tile(String v) {
      final sel = cur == v;
      final ss = surahsOfJuz(_dir, j, {juzOrdKey(_dir, j): v});
      final seq = ss.length <= 4
          ? ss.map(surahName).join(' ← ')
          : '${ss.take(3).map(surahName).join(' ← ')} … ← ${surahName(ss.last)}';
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: sel ? context.soft : context.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: sel ? context.chosen : context.line, width: sel ? 2 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              haptic();
              on(v);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Icon(sel ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                    color: sel ? context.chosen : context.sub, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('البدء بسورة ${juzStartSurahName(_dir, j, v)}',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: context.ink)),
                    const SizedBox(height: 2),
                    Text(seq, style: TextStyle(fontSize: 12.5, color: context.sub, height: 1.5)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return Column(children: [tile('last'), tile('first')]);
  }

  /// بطاقة تحديد سورة البداية عند الانتقال إلى جزء جديد
  Widget _startChoiceCard() {
    final j = _st.juz;
    final cur = _startSel ?? juzStartOf(_dir, j, _ord);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _box('انتقل إلى الجزء ${unitNum(_dir, j)} (${unitDesc(_dir, j)})', context.goldBg, context.goldFg),
        const SizedBox(height: 4),
        Text('تحديد سورة البداية في الجزء ${unitNum(_dir, j)}',
            style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 10),
        _startTiles(j, cur, (v) => setState(() => _startSel = v)),
        Text('يمكن تعديل الاختيار حتى تسجيل أول حفظ في الجزء.', style: TextStyle(color: context.sub, fontSize: 12.5)),
        const SizedBox(height: 14),
        GoldButton(
          text: 'اعتماد',
          onPressed: () {
            widget.onPickStart(widget.student, j, cur);
            showSavedTick(context, title: 'تم اعتماد سورة البداية', sub: 'سورة ${juzStartSurahName(_dir, j, cur)}');
            Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => widget.builder(widget.student)));
          },
        ),
      ]),
    );
  }

  @override
  void initState() {
    super.initState();
    final l = _c.todayLog;
    if (l != null) {
      _att = (l['status'] ?? 'recited').toString();
      if (_c.extraOnly) _att = 'recited'; // يوم مقفل: تسميع إضافي فقط
      _notes.text = (l['notes'] ?? '').toString();
      for (final r in (l['reviews'] as List?) ?? []) {
        if (r is Map) _reviews.add(Map<String, dynamic>.from(r));
      }
      final nm = l['newMem'];
      if (nm is Map && nm['fromG'] is num && nm['toG'] is num) {
        _hasNew = true;
        _from = (nm['fromG'] as num).toInt();
        _to = (nm['toG'] as num).toInt();
        if (nm['split'] is bool) _split = nm['split'] as bool;
      }
    }
    if (l == null && _c.pastLocked) _att = 'absent'; // يوم سابق بعده تسجيلات: بدون تسميع
    if (_from == null && _st.mode == 'memorize' && _st.fromG != null) {
      _hasNew = l == null;
      _from = _st.fromG;
      _to = _st.suggestToG;
    }
  }

  int get _juz => _from != null ? juzOfG(_dir, _from!) : _st.juz;

  bool get _surahReviewDone {
    if (_st.mode != 'review_surah') return true;
    return reviewsCoverRange(_reviews, _st.segFrom!, _st.segTo!);
  }

  bool get _canNew {
    if (_c.todayLog?['newMem'] is Map) return true;
    if (_st.mode == 'memorize') return true;
    return _st.mode == 'review_surah' && _surahReviewDone;
  }

  void _ensureNewAfterSurahReview() {
    if (_from != null || _st.mode != 'review_surah' || !_surahReviewDone) return;
    final p = _o.pos[_st.segTo!] + 1;
    final j = _st.juz;
    if (p > _o.jEnd[j]) return;
    _from = _o.order[p];
    _to = _toForPages(widget.minNew);
    _hasNew = true;
  }

  /// "إلى" بحيث يكون الحفظ بعدد صفحات معيّن (ضمن الجزء)
  int _toForPages(double pages) {
    final p = _o.pos[_from!];
    final end = _o.jEnd[_juz];
    var t = 0.0;
    var toPos = p;
    for (var i = p; i <= end; i++) {
      t += ayahFrac(_o.order[i]);
      toPos = i;
      if (t >= pages - 1e-9) break;
    }
    return _o.order[toPos];
  }

  double get _newPages => (_hasNew && _from != null && _to != null) ? memRangePages(_dir, _from!, _to!, _ord) : 0;
  double get _reviewPages => _reviews.fold(0.0, (a, r) => a + ((r['pages'] ?? 0) as num).toDouble());

  List<int> _ayahsIn(int s, int j) {
    final r = unitRange(_dir, j);
    final lo = r[0] > surahFirst(s) ? r[0] : surahFirst(s);
    final hi = r[1] < surahEnd(s) ? r[1] : surahEnd(s);
    return [for (var g = lo; g <= hi; g++) g];
  }

  /// يقسم مجموعة آيات إلى مقاطع متصلة في المصحف
  List<List<int>> _chunks(Iterable<int> gs) {
    final l = gs.toList()..sort();
    final out = <List<int>>[];
    for (final g in l) {
      if (out.isNotEmpty && out.last[1] + 1 == g) {
        out.last[1] = g;
      } else {
        out.add([g, g]);
      }
    }
    return out;
  }

  Map<String, dynamic> _rev(String kind, int a, int b, [String? label]) =>
      {'kind': kind, 'fromG': a, 'toG': b, 'pages': pagesOfRange(a, b), 'label': label ?? rangeLabel(a, b)};

  Map<String, dynamic>? get _suggestedReview {
    if (_st.mode == 'review_exam') {
      final step = _st.step;
      if (step == null) return null;
      if (step.type == 1) {
        final r = unitRange(_dir, step.start);
        return _rev('juz', r[0], r[1], 'الجزء ${unitNum(_dir, step.start)}');
      }
      return _rev('juz', step.a, step.b, 'الأجزاء ${step.start}–${step.end}');
    }
    if (_st.mode == 'review_surah') return _rev('surah', _st.segFrom!, _st.segTo!);
    return null;
  }

  /// موضع آخر آية محفوظة قبل اليوم (في ترتيب الحفظ)
  int? get _cursorPos {
    if (_st.mode == 'memorize' && _st.fromG != null) return _o.pos[_st.fromG!] - 1;
    if (_st.mode == 'review_surah') return _o.pos[_st.segTo!];
    return null;
  }

  /// مراجعات سريعة: آخر ما حفظه (5 صفحات) والجزء الحالي من أوله
  List<MapEntry<String, List<Map<String, dynamic>>>> get _quickReviews {
    final cp = _cursorPos;
    if (cp == null) return [];
    final j = _st.juz;
    final js = _o.jStart[j];
    if (cp < js) return [];
    final last = <int>[];
    var t = 0.0;
    for (var i = cp; i >= js && t < 5 - 1e-9; i--) {
      last.add(_o.order[i]);
      t += ayahFrac(_o.order[i]);
    }
    final whole = [for (var i = js; i <= cp; i++) _o.order[i]];
    List<Map<String, dynamic>> toRevs(List<int> gs) => [for (final c in _chunks(gs)) _rev('ayat', c[0], c[1])];
    return [
      MapEntry('آخر ما حفظه (${fmtPages(t)} ص)', toRevs(last)),
      MapEntry('الجزء ${unitNum(_dir, j)} من أوله', toRevs(whole)),
    ];
  }

  /// نافذة «إضافة مراجعة»
  Future<void> _addReviewSheet() async {
    var kind = 'surah';
    var s = 1, a1 = 1, a2 = qCounts[0], j1 = _st.juz > 0 ? _st.juz : 30, j2 = _st.juz > 0 ? _st.juz : 30;
    final sugg = _suggestedReview;
    bool added(Map<String, dynamic> r) => _reviews.any((x) => x['fromG'] == r['fromG'] && x['toG'] == r['toG']);
    final quick = [
      if (sugg != null && !added(sugg)) MapEntry('المطلوبة: ${sugg['label']}', [sugg]),
      ..._quickReviews,
    ];
    final r = await showAppSheet<List<Map<String, dynamic>>>(
      context,
      title: 'إضافة مراجعة',
      builder: (ctx, setD) {
        Widget quickTile(MapEntry<String, List<Map<String, dynamic>>> q) {
          final p = q.value.fold(0.0, (a, r) => a + ((r['pages'] ?? 0) as num).toDouble());
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: ctx.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: ctx.line)),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.pop(ctx, q.value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(children: [
                    Expanded(
                        child: Text(q.key, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ctx.ink))),
                    Text('${fmtPages(p)} ص', style: TextStyle(color: ctx.sub, fontSize: 15)),
                  ]),
                ),
              ),
            ),
          );
        }

        Widget surahPick() => DropdownButtonFormField<int>(
              value: s,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'السورة'),
              items: [for (var i = 1; i <= 114; i++) DropdownMenuItem(value: i, child: Text('$i. ${surahName(i)}'))],
              onChanged: (v) => setD(() {
                s = v ?? 1;
                a1 = 1;
                a2 = qCounts[s - 1];
              }),
            );
        Widget ayahPick(String label, int v, void Function(int) f) => DropdownButtonFormField<int>(
              value: v,
              isExpanded: true,
              decoration: InputDecoration(labelText: label),
              items: [for (var i = 1; i <= qCounts[s - 1]; i++) DropdownMenuItem(value: i, child: Text('$i'))],
              onChanged: (x) => setD(() => f(x ?? v)),
            );
        Widget juzPick(String label, int v, void Function(int) f) => DropdownButtonFormField<int>(
              value: v,
              isExpanded: true,
              decoration: InputDecoration(labelText: label),
              items: [for (var i = 1; i <= 30; i++) DropdownMenuItem(value: i, child: Text('الجزء $i'))],
              onChanged: (x) => setD(() => f(x ?? v)),
            );
        const kinds = ['surah', 'ayat', 'juz'];
        final pickers = <Widget>[];
        if (kind == 'juz') {
          pickers.addAll([
            Row(children: [
              Expanded(child: juzPick('من الجزء', j1, (x) => j1 = x)),
              const SizedBox(width: 8),
              Expanded(child: juzPick('إلى الجزء', j2, (x) => j2 = x)),
            ]),
          ]);
        } else {
          pickers.add(surahPick());
          if (kind == 'ayat') {
            pickers.addAll([
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: ayahPick('من الآية', a1, (x) => a1 = x)),
                const SizedBox(width: 8),
                Expanded(child: ayahPick('إلى الآية', a2, (x) => a2 = x)),
              ]),
            ]);
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (quick.isNotEmpty) ...[
              Text('تسجيل سريع', style: TextStyle(color: ctx.sub, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final q in quick) quickTile(q),
              const SizedBox(height: 8),
              Text('أو حدّد', style: TextStyle(color: ctx.sub, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
            ],
            PillChoice(
              items: const ['سورة', 'آيات', 'جزء'],
              selected: kinds.indexOf(kind),
              onChanged: (i) => setD(() => kind = kinds[i]),
            ),
            const SizedBox(height: 12),
            ...pickers,
            const SizedBox(height: 16),
            NavyButton(
              text: 'إضافة',
              onPressed: () {
                int fromG, toG;
                String label;
                if (kind == 'juz') {
                  final lo = j1 < j2 ? j1 : j2, hi = j1 < j2 ? j2 : j1;
                  fromG = unitRange(_dir, lo)[0];
                  toG = unitRange(_dir, hi)[1];
                  label = unitOf(_dir, lo) == unitOf(_dir, hi) ? 'الجزء ${unitNum(_dir, lo)}' : 'الأجزاء $lo–$hi';
                } else if (kind == 'surah') {
                  fromG = surahFirst(s);
                  toG = surahEnd(s);
                  label = 'سورة ${surahName(s)}';
                } else {
                  final lo = a1 < a2 ? a1 : a2, hi = a1 < a2 ? a2 : a1;
                  fromG = gidOf(s, lo);
                  toG = gidOf(s, hi);
                  label = rangeLabel(fromG, toG);
                }
                Navigator.pop(ctx, [
                  {'kind': kind, 'fromG': fromG, 'toG': toG, 'pages': pagesOfRange(fromG, toG), 'label': label}
                ]);
              },
            ),
          ],
        );
      },
    );
    if (r == null) return;
    _offerReviewOnly(r);
    setState(() {
      for (final x in r) {
        if (!added(x)) _reviews.add(x);
      }
      _ensureNewAfterSurahReview();
    });
  }

  /// يوم حفظ: هل يمكن اختيار «مراجعة فقط»؟
  bool get _modeSwitchable => _att == 'recited' && _st.mode == 'memorize' && _from != null;

  void _setReviewOnly(bool on) {
    setState(() {
      if (on) {
        _hasNew = false;
      } else {
        _hasNew = true;
        _to ??= _toForPages(widget.minNew);
      }
    });
  }

  /// أضاف مراجعة من الجزء نفسه والحفظ الجديد ما زال مختارًا ← اقتراح مرة واحدة: مراجعة فقط؟
  bool _askedReviewOnly = false;
  bool _reviewOnlyHint = false;
  void _offerReviewOnly(List<Map<String, dynamic>> revs) {
    if (_askedReviewOnly || !_modeSwitchable || !_hasNew) return;
    final j = _juz;
    final same = revs.any((r) => r['fromG'] is num && juzOfG(_dir, (r['fromG'] as num).toInt()) == j);
    if (!same) return;
    _askedReviewOnly = true;
    _reviewOnlyHint = true;
  }

  Widget _reviewOnlyHintBox() => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
        decoration: BoxDecoration(color: context.goldBg, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(Symbols.info_rounded, size: 20, color: context.goldFg),
          const SizedBox(width: 8),
          Expanded(
            child: Text('راجع من نفس الجزء — مراجعة فقط اليوم؟',
                style: TextStyle(color: context.goldFg, fontWeight: FontWeight.w700, fontSize: 14, height: 1.4)),
          ),
          TextButton(
            onPressed: () {
              haptic();
              _reviewOnlyHint = false;
              _setReviewOnly(true);
            },
            child: Text('نعم', style: TextStyle(color: context.goldFg, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'إخفاء',
            onPressed: () => setState(() => _reviewOnlyHint = false),
            icon: Icon(Symbols.close_rounded, size: 18, color: context.goldFg),
          ),
        ]),
      );

  /// تعديل يوم سابق (من سجل الأسبوع)
  bool get _past => widget.date != dayKey(Clock.now());

  String get _pastDayText {
    final d = DateTime.tryParse(widget.date);
    return d == null ? widget.date : '${dayName(d)} ${d.day}/${d.month}';
  }

  Widget _pastBanner() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          IconTile(Symbols.edit_rounded, tone: Tone.purple, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${_c.todayLog == null ? 'تسجيل يوم فائت' : 'تعديل تسجيل'} $_pastDayText',
                style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
        ]),
      );

  /// يوم سابق بعده تسجيلات للطالب: الحفظ والتسميع من الإدارة، والشيخ يعدّل الحضور والملاحظة
  Widget _lockedView(AppBar appBar) {
    final l = _c.todayLog ?? const {};
    final wasRecited = l['status'] == 'recited';
    const atts = ['norecite', 'absent', 'excused'];
    final nm = l['newMem'];
    final revs = ((l['reviews'] as List?) ?? []).whereType<Map>().toList();
    Widget line(String a, String b) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$a: ', style: TextStyle(color: context.sub, fontWeight: FontWeight.w700)),
              TextSpan(text: b, style: TextStyle(color: context.txt, fontWeight: FontWeight.w700)),
            ]),
            style: const TextStyle(fontSize: 14.5, height: 1.5),
          ),
        );
    return Scaffold(
      appBar: appBar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
        children: [
          _pastBanner(),
          if (wasRecited)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(
                    child: Text('ما سُجّل', style: TextStyle(color: context.sub, fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                  Tag('سمّع', fg: context.okFg, bg: context.okBg),
                ]),
                if (nm is Map) line('حفظ', '${nm['label'] ?? ''}  (${fmtPages(((l['newPages'] ?? 0) as num).toDouble())} ص)'),
                if (revs.isNotEmpty)
                  line('مراجعة',
                      '${revs.map((r) => r['label'] ?? '').join('، ')}  (${fmtPages(((l['reviewPages'] ?? 0) as num).toDouble())} ص)'),
              ]),
            )
          else
            PillChoice(
              items: const ['لم يسمّع', 'غائب', 'بعذر'],
              selected: atts.indexOf(_att).clamp(0, 2),
              height: 50,
              fontSize: 15,
              onChanged: (i) => setState(() => _att = atts[i]),
            ),
          const SizedBox(height: 12),
          Panel(
            child: TextField(
              controller: _notes,
              decoration: const InputDecoration(hintText: 'ملاحظة (اختياري)', isDense: true),
            ),
          ),
          _box(
              wasRecited
                  ? 'بعد هذا اليوم تسجيلات للطالب، لذلك تعديل الحفظ والمراجعة والحضور يكون من الإدارة حتى لا يتأثر ترتيب الحفظ. يمكنك تعديل الملاحظة.'
                  : 'بعد هذا اليوم تسجيلات للطالب، لذلك تسجيله «سمّع» بهذا اليوم يكون من الإدارة حتى لا يتأثر ترتيب الحفظ.',
              context.goldBg,
              context.goldFg),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          decoration: BoxDecoration(
            color: context.surface,
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))],
          ),
          child: GoldButton(text: 'حفظ', onPressed: _saveLocked),
        ),
      ),
    );
  }

  void _saveLocked() {
    final l = _c.todayLog ?? const <String, dynamic>{};
    final wasRecited = l['status'] == 'recited';
    Repo.I.saveLog(widget.student.id, widget.date, prev: _c.todayLog, {
      ..._c.base,
      'status': wasRecited ? 'recited' : _att,
      'newMem': wasRecited ? l['newMem'] : null,
      'reviews': wasRecited ? (l['reviews'] ?? <Map<String, dynamic>>[]) : <Map<String, dynamic>>[],
      if (wasRecited && l['reviewOnly'] == true) 'reviewOnly': true,
      'newPages': wasRecited ? (l['newPages'] ?? 0) : 0,
      'reviewPages': wasRecited ? (l['reviewPages'] ?? 0) : 0,
      'notes': _notes.text.trim(),
    });
    showSavedTick(context, sub: widget.student.name);
    Navigator.of(context).pop();
  }

  int? get _nextIndex {
    final i = widget.order.indexWhere((x) => x.id == widget.student.id);
    for (var k = i + 1; k < widget.order.length; k++) {
      if (widget.ctxFn(widget.order[k]).todayLog == null) return k;
    }
    return null;
  }

  void _save({bool next = false}) {
    final recited = _att == 'recited';
    final withNew = recited && _hasNew && _canNew && _from != null && _to != null;
    final np = withNew ? _newPages : 0.0;
    final sq = _splitSeg;
    if (sq != null && _split == null) {
      haptic();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('حدّد كيف سمّع ${splitSegsLabel(sq)}: متصلة أو على دفعات')));
      return;
    }
    Repo.I.saveLog(widget.student.id, widget.date, prev: _c.todayLog, {
      ..._c.base,
      'status': _att,
      'newMem': withNew
          ? {
              'fromG': _from,
              'toG': _to,
              'pages': np,
              'label': memRangeLabel(_dir, _from!, _to!, _ord),
              if (sq != null) 'split': _split,
            }
          : null,
      'reviews': recited ? _reviews : <Map<String, dynamic>>[],
      'reviewOnly': recited && !withNew && _st.mode == 'memorize' && _reviews.isNotEmpty,
      'newPages': np,
      'reviewPages': recited ? _reviewPages : 0,
      'notes': _notes.text.trim(),
    });
    showSavedTick(context, sub: widget.student.name);
    final ni = next ? _nextIndex : null;
    if (ni != null) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => widget.builder(widget.order[ni])));
    } else {
      Navigator.of(context).pop();
    }
  }

  /// شرط الاختبار: تسميع الجزء كاملًا مراجعةً في جلسة واحدة
  Widget _readyBox() {
    final r = _c.ready!;
    final step = _st.step;
    String text;
    var ok = r.ok;
    if (r.ok) {
      text = 'جاهز للاختبار ✓ — سمّع المطلوب كاملًا';
    } else if (step != null && r.reason == 'review') {
      final nowDone = _att == 'recited' &&
          r.missing.any((j) => reviewsCoverRange(_reviews, unitRange(_dir, j)[0], unitRange(_dir, j)[1]));
      final left = r.missing
          .where((j) => !(_att == 'recited' && reviewsCoverRange(_reviews, unitRange(_dir, j)[0], unitRange(_dir, j)[1])))
          .toList();
      if (left.isEmpty) {
        ok = true;
        text = 'بهذا التسجيل يصبح جاهزًا للاختبار ✓';
      } else {
        text = step.type == 1
            ? 'المطلوب قبل الاختبار: تسميع الجزء ${unitNum(_dir, step.start)} كاملًا في جلسة واحدة (زر «الجزء من أوله» في المراجعة)'
            : 'المطلوب قبل الاختبار: تسميع كل جزء كاملًا في جلسة — بقي: ${left.map((j) => 'الجزء ${unitNum(_dir, j)}').join('، ')}';
        if (nowDone) text += '\nهذا التسجيل يُكمل جزءًا منها ✓';
      }
    } else {
      text = step != null ? r.message(step) : '';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: ok ? context.okBg : context.goldBg, borderRadius: BorderRadius.circular(12)),
      child: Text(text,
          style: TextStyle(
              color: ok ? context.okFg : context.goldFg, fontWeight: FontWeight.bold, fontSize: 13.5, height: 1.5)),
    );
  }

  // ---------- عناصر التصميم ----------
  Widget _tagPages(double p, {bool warn = false}) => Tag('${fmtPages(p)} ص',
      fg: warn ? context.goldFg : context.accent, bg: warn ? context.goldBg : context.soft);

  Widget _link(String t, VoidCallback f, {Color? color}) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          haptic();
          f();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Text(t, style: TextStyle(color: color ?? context.accent, fontWeight: FontWeight.w800, fontSize: 14.5)),
        ),
      );

  Widget _box(String text, Color bg, Color fg) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w700, height: 1.6, fontSize: 13.5)),
      );

  // ---------- آخر الجلسات بالتفصيل ----------
  void _recentSheet() {
    haptic();
    final rec = _c.recent;
    showAppSheet<void>(
      context,
      title: 'آخر الجلسات',
      subtitle: widget.student.name,
      builder: (ctx, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in rec)
            () {
              final d = DateTime.tryParse((l['date'] ?? '').toString());
              final when = d == null ? '' : '${dayName(d)} ${d.day}/${d.month}';
              final st = (l['status'] ?? '').toString();
              final (Color fg, Color bg) = switch (st) {
                'recited' => (ctx.okFg, ctx.okBg),
                'excused' => (ctx.goldFg, ctx.goldBg),
                _ => (ctx.badFg, ctx.badBg),
              };
              final nm = l['newMem'];
              final revs = ((l['reviews'] as List?) ?? []).whereType<Map>().toList();
              final np = ((l['newPages'] ?? 0) as num).toDouble();
              final rp = ((l['reviewPages'] ?? 0) as num).toDouble();
              final notes = (l['notes'] ?? '').toString();
              final by = (l['editedBy'] ?? l['sheikhName'] ?? '').toString();
              Widget line(String a, String b) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 56, child: Text(a, style: TextStyle(color: ctx.sub, fontSize: 13))),
                      Expanded(
                          child: Text(b,
                              style: TextStyle(color: ctx.ink, fontSize: 14, fontWeight: FontWeight.w700, height: 1.5))),
                    ]),
                  );
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: ctx.field,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(
                        child: Text(when, style: TextStyle(color: ctx.ink, fontWeight: FontWeight.w800, fontSize: 15))),
                    Tag(SheikhHomeScreenStateText.of(st), fg: fg, bg: bg),
                  ]),
                  if (l['holiday'] == true) line('', 'جلسة بيوم إجازة'),
                  if (nm is Map) line('الحفظ', '${nm['label'] ?? ''}  (${fmtPages(np)} ص)'),
                  if (revs.isNotEmpty)
                    line('المراجعة', '${revs.map((r) => r['label'] ?? '').join('، ')}  (${fmtPages(rp)} ص)'),
                  if (st == 'recited' && nm is! Map && revs.isEmpty) line('', 'سمّع بدون تفاصيل'),
                  if (notes.isNotEmpty) line('ملاحظة', notes),
                  if (by.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('سجّلها: $by', style: TextStyle(color: ctx.sub, fontSize: 12)),
                    ),
                ]),
              );
            }(),
        ],
      ),
    );
  }

  /// سؤال «كيف سمّع السورة؟»
  Widget _splitQuestion(List<List<int>> segs) {
    final fg = context.goldFg;
    Widget opt(String t, bool v) {
      final on = _split == v;
      return Expanded(
        child: Material(
          color: on ? fg : context.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: on ? fg : fg.withOpacity(0.35)),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              haptic();
              setState(() => _split = v);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Text(t,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: on ? context.surface : fg, fontWeight: FontWeight.w800, fontSize: 13.5)),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: context.goldBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('كيف سمّع ${splitSegsLabel(segs)}؟', style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 14.5)),
        const SizedBox(height: 8),
        Row(children: [opt('متصلة في جلسة واحدة', false), const SizedBox(width: 6), opt('على دفعات', true)]),
        const SizedBox(height: 6),
        Text('على دفعات ← يُطلب تسميعها كاملة في الجلسة القادمة قبل الانتقال',
            style: TextStyle(color: fg, fontSize: 12, height: 1.5)),
      ]),
    );
  }

  // ---------- المطلوب للجلسة القادمة ----------
  Widget _nextCard() {
    final fn = _c.next;
    if (fn == null) return const SizedBox.shrink();
    final recited = _att == 'recited';
    final withNew = recited && _hasNew && _canNew && _from != null && _to != null;
    final n = fn({
      'date': widget.date,
      'status': _att,
      'newMem': withNew ? {'fromG': _from, 'toG': _to, 'split': _split == true} : null,
      'reviews': recited ? _reviews : <Map<String, dynamic>>[],
    });
    final p = nextPlan(_dir, n, widget.minReview);
    if (p == null) return const SizedBox.shrink();
    final fg = context.okFg;
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 62, child: Text(k, style: TextStyle(color: fg, fontWeight: FontWeight.w800))),
            Expanded(child: Text(v, style: TextStyle(color: context.txt, height: 1.55, fontSize: 14.5))),
          ]),
        );
    return Panel(
      color: context.okBg,
      margin: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text('المطلوب للجلسة القادمة', style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 15.5)),
          ),
          Tag('حسب الخطة', fg: fg, bg: context.surface),
        ]),
        if (p.mem.isNotEmpty) row('حفظ:', p.mem),
        if (p.review.isNotEmpty) row('مراجعة:', p.review),
        const SizedBox(height: 6),
        Text('يتحدّث تلقائيًا حسب ما تسجّله اليوم.', style: TextStyle(color: context.sub, fontSize: 12)),
      ]),
    );
  }

  // ---------- السطر العلوي ----------
  Widget _topLine() {
    final pct = juzProgress(_dir, _st);
    final rec = _c.recent;
    var title = _st.title;
    if (_st.mode == 'memorize' && _st.fromG != null) title += ' · ${surahName(surahOf(_st.fromG!))}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
      child: Column(children: [
        if (_c.base['holiday'] == true)
          _box('يوم إجازة — التسجيل اختياري ولا يُحسب غياب', context.goldBg, context.goldFg),
        Text(title,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: _st.mode == 'review_surah' ? context.badFg : context.sub,
                fontSize: 13.5,
                fontWeight: _st.mode == 'review_surah' ? FontWeight.w800 : FontWeight.w500)),
        if (_juzChoice && _startChosen && !_askStart && (_st.mode == 'memorize' || _st.mode == 'review_surah'))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
              Tag('البداية: سورة ${juzStartSurahName(_dir, _st.juz, juzStartOf(_dir, _st.juz, _ord))}',
                  fg: context.ink, bg: context.soft),
              if (!_startLocked) _link('تغيير', () => setState(() => _editStart = true)),
            ]),
          ),
        if (pct != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(40, 8, 40, 0),
            child: MiniBar(pct, height: 7),
          ),
        if (_c.deadline != null && _st.step != null) DeadlineTag(_c.deadline!, _st.step!.reviewDays),
        if (_c.ready != null) Padding(padding: const EdgeInsets.only(top: 10), child: _readyBox()),
        if (rec.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: LastRecital(recent: rec, onTap: _recentSheet),
          ),
      ]),
    );
  }

  // ---------- تحديد نقطة البداية ----------
  Widget _startPointView() {
    final j = _st.juz;
    final hasChoice = juzHasChoice(_dir, j);
    final start = _startSel ?? juzStartOf(_dir, j, _ord);
    final surahs = surahsOfJuz(_dir, j, {juzOrdKey(_dir, j): start});
    void saveStart() {
      if (hasChoice) widget.onPickStart(widget.student, j, start);
    }
    final s = _startSurah ?? surahs.first;
    final ayahs = _ayahsIn(s, j).map(ayahNo).toList();
    final a = (_startAyah != null && ayahs.contains(_startAyah)) ? _startAyah! : ayahs.last;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _box('أول مرة للطالب في السجل اليومي.\nحدّد آخر آية حفظها في الجزء ${unitNum(_dir, j)} (${unitDesc(_dir, j)})، وبعدها يكمل التطبيق تلقائيًا.',
            context.goldBg, context.goldFg),
        if (hasChoice) ...[
          const SizedBox(height: 6),
          Text('سورة البداية في الجزء ${unitNum(_dir, j)}',
              style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 10),
          _startTiles(j, start, (v) => setState(() {
                _startSel = v;
                _startSurah = null;
                _startAyah = null;
              })),
        ],
        const SizedBox(height: 8),
        NavyButton(
          text: 'يبدأ الجزء ${unitNum(_dir, j)} من أوله',
          onPressed: () {
            saveStart();
            Repo.I.setProgress(widget.student.id, widget.halaqaId, null, widget.sheikhName);
            Navigator.of(context).pop();
            showSavedTick(context, title: 'تم تحديد موضع الحفظ', sub: widget.student.name);
          },
        ),
        const SizedBox(height: 18),
        Text('أو: آخر آية حفظها', style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          value: s,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'السورة'),
          items: [for (final x in surahs) DropdownMenuItem(value: x, child: Text(surahName(x)))],
          onChanged: (v) => setState(() {
            _startSurah = v;
            _startAyah = null;
          }),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          value: a,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'الآية'),
          items: [for (final x in ayahs) DropdownMenuItem(value: x, child: Text('$x'))],
          onChanged: (v) => setState(() => _startAyah = v),
        ),
        const SizedBox(height: 6),
        Text('إذا أنهى الجزء كاملًا اختر آخر آية فيه.', style: TextStyle(color: context.sub)),
        const SizedBox(height: 16),
        GoldButton(
          text: 'حفظ موضع الحفظ',
          onPressed: () {
            saveStart();
            Repo.I.setProgress(widget.student.id, widget.halaqaId, gidOf(s, a), widget.sheikhName);
            Navigator.of(context).pop();
            showSavedTick(context, title: 'تم تحديد موضع الحفظ', sub: widget.student.name);
          },
        ),
      ],
    );
  }

  // ---------- نافذة «تغيير» الحفظ الجديد ----------
  Future<void> _newMemSheet() async {
    if (_from == null) return;
    _to ??= _toForPages(widget.minNew);
    _hasNew = true;
    setState(() {});
    await showAppSheet<void>(
      context,
      title: 'الحفظ الجديد',
      builder: (ctx, setS) {
        void upd(VoidCallback f) {
          setState(f);
          setS(() {});
        }

        final o = _o;
        final j = _juz;
        final fromPos = o.pos[_from!];
        final surahs = surahsOfJuz(_dir, j, _ord).where((s) => _ayahsIn(s, j).any((x) => o.pos[x] >= fromPos)).toList();
        final toS = surahOf(_to!);
        final toAyahs = _ayahsIn(toS, j).where((g) => o.pos[g] >= fromPos).toList();
        final pages = _newPages;
        final idx = toAyahs.indexOf(_to!);
        const chips = [0.5, 1.0, 2.0, 3.0];
        final selChip = chips.indexWhere((v) => (pages - v).abs() < 0.26);
        Widget stepBtn(IconData ic, VoidCallback? f) => IconButton(
              onPressed: f == null
                  ? null
                  : () {
                      haptic();
                      f();
                    },
              icon: Icon(ic, color: f == null ? ctx.line : ctx.ink),
            );
        final p1 = pageOf(_from! < _to! ? _from! : _to!), p2 = pageOf(_from! < _to! ? _to! : _from!);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('من ${posLabel(_from!)}', style: TextStyle(color: ctx.sub, fontSize: 13)),
            const SizedBox(height: 8),
            PillChoice(
              items: const ['½ ص', '1 ص', '2 ص', '3 ص'],
              selected: selChip,
              height: 52,
              fontSize: 16,
              onChanged: (i) => upd(() => _to = _toForPages(chips[i])),
            ),
            const SizedBox(height: 14),
            Text('أو حدّد آخر آية سمّعها', style: TextStyle(color: ctx.sub, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                flex: 3,
                child: DropdownButtonFormField<int>(
                  value: surahs.contains(toS) ? toS : null,
                  isExpanded: true,
                  items: [for (final s in surahs) DropdownMenuItem(value: s, child: Text(surahName(s)))],
                  onChanged: (v) => upd(() {
                    if (v == null) return;
                    _to = _ayahsIn(v, j).where((g) => o.pos[g] >= fromPos).toList().last;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                      color: ctx.field, borderRadius: BorderRadius.circular(14), border: Border.all(color: ctx.line)),
                  child: Row(children: [
                    stepBtn(Symbols.add_rounded, idx >= 0 && idx < toAyahs.length - 1 ? () => upd(() => _to = toAyahs[idx + 1]) : null),
                    Expanded(
                      child: Text('${ayahNo(_to!)}',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ctx.ink)),
                    ),
                    stepBtn(Symbols.remove_rounded, idx > 0 ? () => upd(() => _to = toAyahs[idx - 1]) : null),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(color: ctx.soft, borderRadius: BorderRadius.circular(14)),
              child: Text(
                '${memRangeLabel(_dir, _from!, _to!, _ord)} · ${fmtPages(pages)} صفحة  (ص ${p1 == p2 ? '$p1' : '$p1–$p2'})',
                textAlign: TextAlign.center,
                style: TextStyle(color: ctx.accent, fontWeight: FontWeight.w800, fontSize: 15.5),
              ),
            ),
            if (pages < widget.minNew - 1e-9)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('أقل من الحد الأدنى للحفظ (${fmt(widget.minNew)} صفحة)',
                    textAlign: TextAlign.center, style: TextStyle(color: ctx.goldFg, fontSize: 12.5)),
              ),
            const SizedBox(height: 14),
            NavyButton(text: 'تم', onPressed: () => Navigator.pop(ctx)),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () {
                setState(() => _hasNew = false);
                Navigator.pop(ctx);
              },
              child: Text('لم يسمّع حفظًا جديدًا اليوم', style: TextStyle(color: ctx.badFg, fontWeight: FontWeight.w700)),
            ),
          ],
        );
      },
    );
  }

  // ---------- البطاقة الرئيسية: الحفظ + المراجعة ----------
  Widget _mainCard() {
    final rows = <Widget>[];
    Widget label(String t) =>
        Text(t, style: TextStyle(color: context.sub, fontSize: 13, fontWeight: FontWeight.w700));
    // الحفظ الجديد
    Widget newBody;
    Widget? newAction;
    if (_st.mode == 'review_surah' && !_surahReviewDone) {
      newBody = Text('يجب مراجعة ${rangeLabel(_st.segFrom!, _st.segTo!)} كاملة قبل الحفظ الجديد',
          style: TextStyle(color: context.badFg, fontWeight: FontWeight.w700, height: 1.5));
    } else if (_canNew && _from != null) {
      if (_hasNew && _to != null) {
        final pages = _newPages;
        newBody = Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
          Text(memRangeLabel(_dir, _from!, _to!, _ord),
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.ink)),
          _tagPages(pages, warn: pages < widget.minNew - 1e-9),
        ]);
      } else {
        newBody = Text(_modeSwitchable ? 'مراجعة فقط اليوم — الحفظ الجديد يبقى للجلسة القادمة' : 'لم يسمّع حفظًا جديدًا',
            style: TextStyle(color: context.sub, fontSize: 15, height: 1.5));
      }
      newAction = (_modeSwitchable && !_hasNew) ? null : _link('تغيير', _newMemSheet);
    } else {
      newBody = Text(
        _st.mode == 'review_exam'
            ? 'لا حفظ جديد — مرحلة المراجعة للاختبار'
            : _st.mode == 'hafiz'
                ? 'حافظ للقرآن — مراجعة فقط'
                : 'لا يوجد حفظ جديد متاح',
        style: TextStyle(color: context.sub, fontSize: 14.5),
      );
    }
    final sw = _modeSwitchable;
    rows.add(Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: label('الحفظ الجديد')),
            if (sw)
              SizedBox(
                height: 30,
                child: FittedBox(
                  child: Switch(
                    value: _hasNew,
                    onChanged: (v) {
                      haptic();
                      _reviewOnlyHint = false;
                      _setReviewOnly(!v);
                    },
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 4),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: sw && !_hasNew ? .75 : 1,
            child: newBody,
          ),
        ]),
      ),
      if (newAction != null) newAction,
    ]));
    final sq = _splitSeg;
    if (sq != null) rows.add(_splitQuestion(sq));
    rows.add(Divider(height: 26, color: context.line));
    // المراجعة
    final sugg = _suggestedReview;
    bool added(Map<String, dynamic> r) => _reviews.any((x) => x['fromG'] == r['fromG'] && x['toG'] == r['toG']);
    rows.add(Row(children: [
      Expanded(child: label('المراجعة')),
      if (_reviews.isNotEmpty) _tagPages(_reviewPages, warn: _st.isReview && _reviewPages < widget.minReview - 1e-9),
    ]));
    rows.add(const SizedBox(height: 4));
    if (_reviews.isEmpty) {
      rows.add(Text('لا مراجعة بعد', style: TextStyle(color: context.sub, fontSize: 15)));
    }
    for (var i = 0; i < _reviews.length; i++) {
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(
            child: Text('${_reviews[i]['label']}',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.ink)),
          ),
          Text('${fmtPages(((_reviews[i]['pages'] ?? 0) as num).toDouble())} ص',
              style: TextStyle(color: context.sub, fontSize: 13)),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'حذف',
            onPressed: () {
              haptic();
              setState(() => _reviews.removeAt(i));
            },
            icon: Icon(Symbols.close_rounded, size: 20, color: context.sub),
          ),
        ]),
      ));
    }
    if (_reviewOnlyHint && _hasNew && _modeSwitchable) rows.add(_reviewOnlyHintBox());
    // اقتراحات بضغطة
    final quick = [
      if (sugg != null && !added(sugg)) MapEntry('المطلوبة: ${sugg['label']}', [sugg]),
      for (final q in _quickReviews)
        if (!q.value.every(added)) q,
    ];
    if (quick.isNotEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final q in quick)
            ActionChip(
              avatar: Icon(Symbols.add_rounded, size: 18, color: context.accent),
              label: Text(q.key),
              labelStyle: TextStyle(color: context.accent, fontWeight: FontWeight.w700, fontFamily: 'Cairo'),
              backgroundColor: context.soft,
              side: BorderSide.none,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onPressed: () {
                haptic();
                _offerReviewOnly(q.value);
                setState(() {
                  for (final r in q.value) {
                    if (!added(r)) _reviews.add(r);
                  }
                  _ensureNewAfterSurahReview();
                });
              },
            ),
        ]),
      ));
    }
    rows.add(Divider(height: 26, color: context.line));
    rows.add(Wrap(alignment: WrapAlignment.start, children: [
      _link('+ إضافة مراجعة', _addReviewSheet),
      if (!_showNote && _notes.text.isEmpty)
        _link('+ ملاحظة', () => setState(() => _showNote = true)),
    ]));
    if (_showNote || _notes.text.isNotEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 6),
        child: TextField(
          controller: _notes,
          decoration: const InputDecoration(hintText: 'ملاحظة (اختياري)', isDense: true),
        ),
      ));
    }
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows));
  }

  List<String> get _warnings {
    final w = <String>[];
    if (_att != 'recited' || _c.base['holiday'] == true) return w;
    if (_hasNew && _canNew && _from != null && _newPages < widget.minNew - 1e-9) {
      w.add('الحفظ أقل من ${fmt(widget.minNew)} صفحة');
    }
    if (_st.isReview && _reviewPages < widget.minReview - 1e-9) w.add('المراجعة أقل من ${fmt(widget.minReview)} صفحات');
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final idx = widget.order.indexWhere((x) => x.id == s.id);
    final counter = _past ? '' : (idx >= 0 ? '${idx + 1} من ${widget.order.length}' : '');
    final appBar = AppBar(
      title: BrandTitle(s.name),
      actions: [
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 14),
          child: Center(child: Text(counter, style: TextStyle(color: context.sub, fontSize: 13))),
        ),
      ],
    );
    if (_c.pastLocked) return _lockedView(appBar);
    if (_st.mode == 'needs_start') {
      return Scaffold(appBar: appBar, body: _startPointView());
    }
    if (_askStart) {
      return Scaffold(
        appBar: appBar,
        body: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 20), children: [_topLine(), _startChoiceCard()]),
      );
    }
    const atts = ['recited', 'norecite', 'absent', 'excused'];
    final ai = atts.indexOf(_att);
    final recited = _att == 'recited';
    final hasNext = !_c.extraOnly && _nextIndex != null;
    final summary = recited
        ? [
            if (_hasNew && _canNew && _from != null && _to != null) 'سمّع ${fmtPages(_newPages)} ص',
            if (_modeSwitchable && !_hasNew) 'مراجعة فقط ${fmtPages(_reviewPages)} ص' else 'راجع ${fmtPages(_reviewPages)} ص',
          ].join(' · ')
        : SheikhHomeScreenStateText.of(_att);
    final warns = _warnings;
    return Scaffold(
      appBar: appBar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
        children: [
          if (_past) _pastBanner(),
          _topLine(),
          if (_c.extraOnly)
            Center(child: Tag('تسميع إضافي — اليوم ليس يوم تحفيظ', fg: context.goldFg, bg: context.goldBg))
          else
            PillChoice(
              items: [ai == 0 ? '✓ سمّع' : 'سمّع', 'لم يسمّع', 'غائب', 'بعذر'],
              selected: ai,
              height: 50,
              fontSize: 15,
              onChanged: (i) => setState(() => _att = atts[i]),
            ),
          const SizedBox(height: 12),
          if (recited) _mainCard() else const SizedBox.shrink(),
          if (!recited)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('سيُسجَّل: ${SheikhHomeScreenStateText.of(_att)}',
                    style: TextStyle(color: context.ink, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 10),
                TextField(
                  controller: _notes,
                  decoration: const InputDecoration(hintText: 'ملاحظة (اختياري)', isDense: true),
                ),
              ]),
            ),
          for (final w in warns) _box(w, context.goldBg, context.goldFg),
          _nextCard(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
          decoration: BoxDecoration(
            color: context.surface,
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(summary, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: context.sub)),
              const SizedBox(height: 6),
              GoldButton(
                text: hasNext ? 'حفظ والتالي ←' : 'حفظ',
                onPressed: () => _save(next: hasNext),
              ),
              if (hasNext)
                TextButton(
                  onPressed: () => _save(),
                  child: Text('حفظ فقط', style: TextStyle(color: context.accent, fontWeight: FontWeight.w800)),
                )
              else
                const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// نسبة إنجاز الجزء الحالي (للشريط الصغير)
double? juzProgress(String dir, DailyStatus st) {
  if (st.mode == 'review_exam') return st.juzFrom == st.juzTo ? 1.0 : null;
  final j = st.juz;
  if (j <= 0) return null;
  final o = memOrder(dir, st.ord);
  int? cp;
  if (st.mode == 'memorize' && st.fromG != null) cp = o.pos[st.fromG!] - 1;
  if (st.mode == 'review_surah' && st.segTo != null) cp = o.pos[st.segTo!];
  if (cp == null) return null;
  final js = o.jStart[j];
  var done = 0.0;
  for (var i = js; i <= cp; i++) {
    done += ayahFrac(o.order[i]);
  }
  final ur = unitRange(dir, j);
  final total = pagesOfRange(ur[0], ur[1]);
  return total == 0 ? 0 : (done / total).clamp(0.0, 1.0);
}

/// نصوص حالات الحضور
class SheikhHomeScreenStateText {
  static String of(String? s) => switch (s) {
        'recited' => 'سمّع',
        'norecite' => 'لم يسمّع',
        'absent' => 'غائب',
        'excused' => 'غائب بعذر',
        _ => '',
      };
}


/// آخر تسميع للطالب: آخر جلسة، وإن غاب فيها فآخر جلسة سمّع فيها
class LastRecital extends StatelessWidget {
  final List<Map<String, dynamic>> recent; // الأحدث أولًا
  final VoidCallback? onTap;
  final bool compact;
  const LastRecital({super.key, required this.recent, this.onTap, this.compact = false});

  static String _when(Map<String, dynamic> l) {
    final d = DateTime.tryParse((l['date'] ?? '').toString());
    return d == null ? '' : '${dayName(d)} ${d.day}/${d.month}';
  }

  static double _n(dynamic v) => v is num ? v.toDouble() : 0;

  /// سطرا الحفظ والمراجعة لجلسة
  static List<(String, String)> lines(Map<String, dynamic> l) {
    final out = <(String, String)>[];
    final nm = l['newMem'];
    if (nm is Map) out.add(('حفظ', '${nm['label'] ?? ''} (${fmtPages(_n(l['newPages']))} ص)'));
    final revs = ((l['reviews'] as List?) ?? []).whereType<Map>().map((r) => (r['label'] ?? '').toString()).toList();
    if (revs.isNotEmpty) out.add(('راجع', '${revs.join('، ')} (${fmtPages(_n(l['reviewPages']))} ص)'));
    if (out.isEmpty && l['status'] == 'recited') out.add(('', 'سمّع بدون تفاصيل'));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    if (recent.isEmpty) return const SizedBox.shrink();
    final last = recent.first;
    final st = (last['status'] ?? '').toString();
    final recited = st == 'recited';
    final prev = recited ? null : recent.where((l) => l['status'] == 'recited').firstOrNull;
    final fs = compact ? 12.0 : 14.0;
    Widget line((String, String) x, {Color? c}) => Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text.rich(
            TextSpan(children: [
              if (x.$1.isNotEmpty)
                TextSpan(text: '${x.$1}: ', style: TextStyle(color: context.sub, fontWeight: FontWeight.w700)),
              TextSpan(text: x.$2, style: TextStyle(color: c ?? context.ink, fontWeight: FontWeight.w700)),
            ]),
            style: TextStyle(fontSize: fs, height: 1.55),
          ),
        );
    final (Color fg, Color bg) = switch (st) {
      'recited' => (context.okFg, context.okBg),
      'excused' => (context.goldFg, context.goldBg),
      _ => (context.badFg, context.badBg),
    };
    final body = <Widget>[
      Row(children: [
        if (!compact) ...[Icon(Symbols.history_rounded, size: 18, color: context.accent), const SizedBox(width: 6)],
        Expanded(
          child: Text('آخر تسميع · ${_when(last)}',
              style: TextStyle(color: context.accent, fontWeight: FontWeight.w800, fontSize: compact ? 12 : 14.5)),
        ),
        if (!recited) Tag(SheikhHomeScreenStateText.of(st), fg: fg, bg: bg),
      ]),
      if (recited) for (final x in lines(last)) line(x),
      if (!recited && prev != null) ...[
        line(('', 'آخر مرة سمّع: ${_when(prev)}'), c: context.sub),
        for (final x in lines(prev)) line(x),
      ],
      if (!recited && prev == null && (last['notes'] ?? '').toString().isNotEmpty)
        line(('ملاحظة', (last['notes'] ?? '').toString())),
    ];
    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: context.soft, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: body),
      );
    }
    Widget dot(String? s) {
      final (Color c, String t) = switch (s) {
        'recited' => (okGreen, '✓'),
        'absent' => (const Color(0xFFC0392B), 'غ'),
        'excused' => (const Color(0xFFC88A12), 'ع'),
        'norecite' => (const Color(0xFFE57373), 'ل'),
        _ => (Colors.grey, '·'),
      };
      return Container(
        width: 20,
        height: 20,
        margin: const EdgeInsetsDirectional.only(end: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
      );
    }

    return Panel(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      color: context.soft,
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...body,
        const SizedBox(height: 8),
        Row(children: [
          for (final l in recent.reversed) dot(l['status'] as String?),
          const Spacer(),
          if (onTap != null) ...[
            Text('آخر الجلسات', style: TextStyle(color: context.accent, fontWeight: FontWeight.w800, fontSize: 12.5)),
            Icon(Symbols.chevron_left_rounded, size: 18, color: context.accent),
          ],
        ]),
      ]),
    );
  }
}
