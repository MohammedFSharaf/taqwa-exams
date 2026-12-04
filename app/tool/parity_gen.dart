// يولّد حالات عشوائية (ثابتة البذرة) لمحرك السجل اليومي ونتيجة محرك التطبيق لكل حالة،
// ثم tool/parity.mjs يشغّل محرك لوحة الإدارة على نفس الحالات ويقارن.
// الاستخدام: dart run tool/parity_gen.dart > cases.json
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/logic.dart';

Map<String, dynamic> summary(DailyStatus s) => {
      'mode': s.mode,
      'step': s.step == null ? null : '${s.step!.type}|${s.step!.start}',
      'juz': s.juz,
      'juzFrom': s.juzFrom,
      'juzTo': s.juzTo,
      'fromG': s.fromG,
      'suggestToG': s.suggestToG,
      'segFrom': s.segFrom,
      'segTo': s.segTo,
    };

dynamic clone(dynamic v) => jsonDecode(jsonEncode(v));

void main() {
  final r = Random(20261204);
  final out = <Map<String, dynamic>>[];
  for (var sc = 0; sc < 220; sc++) {
    final dir = r.nextBool() ? 'asc' : 'desc';
    final units = unitsOf(dir);
    final path = buildPath(dir);
    final start = r.nextInt(3) == 0 ? units[r.nextInt(units.length)].n1 : (dir == 'asc' ? 1 : 30);
    String? fromKey;
    if (r.nextInt(8) == 0) {
      final multi = path.where((p) => p.type > 1 && p.type < 30).toList();
      fromKey = multi[r.nextInt(multi.length)].key;
    }
    final passed = <String>{};
    final k = r.nextInt(4);
    for (var i = 0; i < k; i++) {
      final s = nextPathStep(dir, start, passed, fromKey);
      if (s != null) passed.add(s.key);
    }
    final ord = <String, String>{};
    if (r.nextInt(3) == 0) {
      for (var i = 0; i < 3; i++) {
        ord['${units[r.nextInt(units.length)].n1}'] = r.nextBool() ? 'first' : 'last';
      }
    }
    Map<String, dynamic>? progress;
    final pk = r.nextInt(5);
    if (pk == 0) {
      progress = ord.isEmpty ? null : {'juzOrder': ord};
    } else {
      progress = {'fresh': true, 'lastG': null, if (ord.isNotEmpty) 'juzOrder': ord};
    }
    final minNew = [0.5, 1.0, 1.0, 1.5, 2.0][r.nextInt(5)];
    final logs = <Map<String, dynamic>>[];
    var day = 1;
    void record(String tag) {
      final st = dailyStatus(dir, start, passed, logs, progress, minNew, fromKey: fromKey);
      out.add({
        'id': 's$sc-$tag',
        'dir': dir,
        'start': start,
        'passed': passed.toList(),
        'logs': clone(logs),
        'progress': clone(progress),
        'minNew': minNew,
        'fromKey': fromKey,
        'dart': summary(st),
      });
    }

    String date() => '2026-${(1 + day ~/ 28).toString().padLeft(2, '0')}-${(1 + day % 28).toString().padLeft(2, '0')}';
    for (var step = 0; step < 14; step++) {
      record('$step');
      final st = dailyStatus(dir, start, passed, logs, progress, minNew, fromKey: fromKey);
      final o = memOrder(dir, st.ord);
      switch (st.mode) {
        case 'needs_start':
          final j = st.juz;
          if (r.nextBool()) {
            progress = {'fresh': true, 'lastG': null, if (ord.isNotEmpty) 'juzOrder': ord};
          } else {
            final p = o.jStart[j] + r.nextInt(o.jEnd[j] - o.jStart[j] + 1);
            progress = {'lastG': o.order[p], if (ord.isNotEmpty) 'juzOrder': ord};
          }
        case 'memorize':
          final a = o.pos[st.fromG!];
          final end = o.jEnd[st.juz];
          final b = min(end, a + r.nextInt(r.nextInt(4) == 0 ? 400 : 60));
          logs.add({
            'date': date(),
            'status': 'recited',
            'newMem': {'fromG': st.fromG, 'toG': o.order[b], if (r.nextInt(5) == 0) 'split': r.nextBool()},
            'reviews': [
              if (r.nextInt(4) == 0)
                {'fromG': o.order[max(o.jStart[st.juz], a - 30)], 'toG': o.order[a > o.jStart[st.juz] ? a - 1 : a]}
            ],
          });
        case 'review_surah':
          final full = r.nextInt(10) < 7;
          logs.add({
            'date': date(),
            'status': 'recited',
            'reviews': [
              {'fromG': st.segFrom, 'toG': full ? st.segTo : st.segFrom! + (st.segTo! - st.segFrom!) ~/ 2}
            ],
          });
        case 'review_exam':
          if (r.nextInt(3) == 0 && st.step != null) {
            passed.add(st.step!.key);
          } else {
            logs.add({'date': date(), 'status': r.nextBool() ? 'recited' : 'absent', 'reviews': []});
          }
        default:
          break;
      }
      day++;
      if (st.mode == 'hafiz') break;
    }
  }
  stdout.write(jsonEncode(out));
}
