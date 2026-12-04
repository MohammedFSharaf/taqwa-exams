// فحوصات محرك السجل اليومي: الحفظ، المراجعة الإجبارية، الجاهزية، المهلة، والتوقيت
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/clock.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/logic.dart';

Map<String, dynamic> rec(String date, int a, int b, {bool? split, List<Map<String, dynamic>> reviews = const []}) => {
      'date': date,
      'status': 'recited',
      'newMem': {'fromG': a, 'toG': b, if (split != null) 'split': split},
      'reviews': reviews,
    };

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  final k = juzOrdKey('desc', 29);
  final pr = {'lastG': null, 'fresh': true, 'juzOrder': {'$k': 'first'}};
  final passed30 = {'1|30'};

  group('خطة المركز', () {
    for (final dir in ['desc', 'asc']) {
      test('الوحدات تغطي كل آية مرة واحدة ($dir)', () {
        final seen = List<int>.filled(6237, 0);
        for (final u in unitsOf(dir)) {
          for (var g = u.a; g <= u.b; g++) {
            seen[g]++;
          }
        }
        expect(seen.skip(1).every((x) => x == 1), isTrue);
      });
      test('ترتيب الحفظ تبديل كامل لكل الآيات ($dir)', () {
        final o = memOrder(dir);
        expect(o.order.length, 6236);
        expect(o.order.toSet().length, 6236);
      });
      test('المسار ينتهي باختبار القرآن كامل ($dir)', () {
        final p = buildPath(dir);
        expect(p.last.type, 30);
        expect(p.map((x) => x.key).toSet().length, p.length);
      });
    }
  });

  group('الحفظ اليومي', () {
    test('طالب جديد من الناس يبدأ بسورة الناس', () {
      final d = dailyStatus('desc', 30, {}, [], {'fresh': true, 'lastG': null}, 1);
      expect(d.mode, 'memorize');
      expect(posLabel(d.fromG!), 'الناس 1');
    });
    test('بدون نقطة بداية ولا سجل ← يحتاج تحديد موضع الحفظ', () {
      expect(dailyStatus('desc', 30, {}, [], null, 1).mode, 'needs_start');
    });
    test('سورة حُفظت على يومين ← مراجعتها كاملة إجبارية', () {
      final d = dailyStatus('desc', 30, passed30, [rec('2026-11-22', gidOf(67, 1), gidOf(67, 15)), rec('2026-11-23', gidOf(67, 16), gidOf(68, 10))], pr, 1);
      expect(d.mode, 'review_surah');
      expect(posLabel(d.segFrom!), 'الملك 1');
    });
    test('بعد مراجعة السورة كاملة يكمل الحفظ من حيث وقف', () {
      final d = dailyStatus('desc', 30, passed30, [
        rec('2026-11-22', gidOf(67, 1), gidOf(67, 15)),
        rec('2026-11-23', gidOf(67, 16), gidOf(68, 10)),
        {'date': '2026-11-24', 'status': 'recited', 'reviews': [{'fromG': gidOf(67, 1), 'toG': gidOf(67, 30)}]},
      ], pr, 1);
      expect(d.mode, 'memorize');
      expect(posLabel(d.fromG!), 'القلم 11');
    });
    test('سورة متصلة في جلسة واحدة لا تحتاج مراجعة، وعلى دفعات تحتاج', () {
      expect(dailyStatus('desc', 30, passed30, [rec('2026-11-23', gidOf(67, 1), gidOf(68, 10), split: false)], pr, 1).mode, 'memorize');
      expect(dailyStatus('desc', 30, passed30, [rec('2026-11-23', gidOf(67, 1), gidOf(68, 10), split: true)], pr, 1).mode, 'review_surah');
    });
    test('سؤال «كيف سمّعها» للسورة المكتملة فقط', () {
      final ord = {k: 'first'};
      expect(splitSegsLabel(splitQuestionSegs('desc', gidOf(67, 1), gidOf(68, 10), ord)), 'سورة الملك');
      expect(splitQuestionSegs('desc', gidOf(67, 5), gidOf(68, 10), ord), isEmpty);
    });
    test('إتمام الجزء ← مرحلة المراجعة للاختبار', () {
      final o = memOrder('desc');
      final d = dailyStatus('desc', 30, {}, [rec('2026-11-20', o.order[o.jStart[30]], o.order[o.jEnd[30]], split: false)], {'fresh': true}, 1);
      expect(d.mode, 'review_exam');
      expect(d.step?.key, '1|30');
    });
    test('مراجعات متفرقة تغطي المدى', () {
      expect(reviewsCoverRange([{'fromG': 1, 'toG': 50}, {'fromG': 51, 'toG': 100}], 1, 100), isTrue);
      expect(reviewsCoverRange([{'fromG': 1, 'toG': 50}, {'fromG': 52, 'toG': 100}], 1, 100), isFalse);
    });
  });

  group('مهلة المراجعة', () {
    String ago(int n) {
      final d = Clock.now();
      return dayKey(DateTime(d.year, d.month, d.day - n));
    }

    final o = memOrder('desc');
    final logs = [rec(ago(5), o.order[o.jStart[30]], o.order[o.jEnd[30]], split: false)];
    final st = dailyStatus('desc', 30, {}, logs, {'fresh': true}, 1);
    test('أسبوع للجزء يبدأ من يوم إتمام الحفظ', () {
      expect(reviewDaysLeft('desc', st, logs, ''), 2);
    });
    test('أيام الإجازة لا تُحسب من المهلة', () {
      expect(reviewDaysLeft('desc', st, logs, '', holidays: {ago(3), ago(1)}), 4);
      // إجازة قبل بداية المهلة أو في يومها لا تؤثر
      expect(reviewDaysLeft('desc', st, logs, '', holidays: {ago(9), ago(5)}), 2);
    });
    test('أيام الإجازة للحلقة وللمركز فقط (ليس الجلسات الإضافية)', () {
      final h = holidayDaysOf([
        {'halaqaId': 'all', 'date': '2026-12-01'},
        {'halaqaId': 'h1', 'date': '2026-12-02'},
        {'halaqaId': 'h2', 'date': '2026-12-03'},
        {'halaqaId': 'h1', 'date': '2026-12-04', 'kind': 'extra'},
      ], 'h1');
      expect(h, {'2026-12-01', '2026-12-02'});
    });
  });

  group('توقيت غزة', () {
    test('صيفي بين آخر سبت في مارس وآخر سبت في أكتوبر', () {
      expect(Clock.approxOffset(DateTime.utc(2026, 7, 1)), const Duration(hours: 3));
      expect(Clock.approxOffset(DateTime.utc(2026, 12, 4)), const Duration(hours: 2));
      expect(Clock.approxOffset(DateTime.utc(2026, 1, 15)), const Duration(hours: 2));
    });
  });
}
