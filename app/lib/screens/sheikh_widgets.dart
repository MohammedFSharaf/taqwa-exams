part of 'sheikh.dart';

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
  static String of(String? s) => statusLabel(s);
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
