part of 'sheikh.dart';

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
