// حسابات الحلقة بدون واجهة: الأيام الفائتة، اختبار اليوم، الجلسات قبل يوم
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/clock.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/halaqa_day.dart';
import 'package:taqwa_exams/repo.dart';

String ago(int n) {
  final d = Clock.now();
  return dayKey(DateTime(d.year, d.month, d.day - n));
}

HalaqaDay hd(List<Map<String, dynamic>> logs, {List<Map<String, dynamic>> exams = const [], List<Map<String, dynamic>> holidays = const [], List<int> days = const [0, 1, 2, 3, 4, 5, 6]}) =>
    HalaqaDay(
      halaqaId: 'h1',
      logs: logs,
      exams: exams,
      holidays: holidays,
      progressOf: (_) => {'fresh': true},
      sessionDays: days,
      minNew: 1,
      today: ago(0),
    );

Map<String, dynamic> lg(String d, [String st = 'recited']) => {'id': 's1_$d', 'studentId': 's1', 'date': d, 'status': st};

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  final s = Student('s1', 'طالب', 'h1', false);
  test('الأيام الفائتة: بعد أول تسجيل فقط، وبدون الإجازة ويوم الاختبار', () {
    final d = hd([lg(ago(5)), lg(ago(2))],
        holidays: [{'id': 'h1_${ago(4)}', 'halaqaId': 'h1', 'date': ago(4)}],
        exams: [{'studentId': 's1', 'createdAt': Timestamp.fromDate(DateTime.parse('${ago(3)} 10:00:00'))}]);
    expect(d.missingDays(s), [ago(1)]);
  });
  test('أيام ليست أيام تحفيظ لا تُعدّ فائتة إلا بجلسة إضافية', () {
    final d = hd([lg(ago(6))], days: const []);
    expect(d.missingDays(s), isEmpty);
    final x = hd([lg(ago(6))], days: const [], holidays: [{'id': 'x_h1_${ago(2)}', 'halaqaId': 'h1', 'date': ago(2), 'kind': 'extra'}]);
    expect(x.missingDays(s), [ago(2)]);
  });
  test('الجلسات قبل يوم مرتبة الأحدث أولًا، ووجود تسجيل بعده', () {
    final d = hd([lg(ago(5)), lg(ago(3)), lg(ago(1))]);
    expect(d.before('s1', ago(1)).map((l) => l['date']), [ago(3), ago(5)]);
    expect(d.hasLogAfter('s1', ago(3)), isTrue);
    expect(d.hasLogAfter('s1', ago(1)), isFalse);
  });
}
