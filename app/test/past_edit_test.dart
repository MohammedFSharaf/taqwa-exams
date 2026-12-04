// تعديل يوم سابق من سجل الأسبوع: آخر تسجيل يُعدَّل كاملًا، وما بعده تسجيلات يُقفل الحفظ
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/repo.dart';
import 'package:taqwa_exams/screens/sheikh.dart';
import 'package:taqwa_exams/screens/weekly.dart';
import 'package:taqwa_exams/screens/sheikh_extra.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taqwa_exams/clock.dart';

String ago(int n) {
  final d = DateTime.now();
  return dayKey(DateTime(d.year, d.month, d.day - n));
}

Map<String, dynamic> lg(String date, String status, {Map<String, dynamic>? mem}) => {
      'id': 's1_$date', 'studentId': 's1', 'halaqaId': 'h1', 'date': date, 'status': status,
      'studentName': 'طالب', 'sheikhName': 'شيخ', 'newMem': mem, 'reviews': [],
      'newPages': mem == null ? 0 : 0.5, 'reviewPages': 0,
    };

final st = Student('s1', 'طالب', 'h1', false);
final logs = [
  lg(ago(3), 'recited', mem: {'fromG': 6231, 'toG': 6236, 'pages': 0.5, 'label': 'الناس'}),
  lg(ago(2), 'absent'),
  lg(ago(1), 'recited', mem: {'fromG': 6225, 'toG': 6230, 'pages': 0.5, 'label': 'الفلق'}),
];

Future<dynamic> home(WidgetTester t, [List<Map<String, dynamic>>? data]) async {
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SheikhHomeScreen(
          sheikh: const {'id': 'k1', 'name': 'شيخ', 'halaqaId': 'h1'},
          testData: SheikhTestData(students: [st], logs: data ?? logs, settings: {'sessionDays': [0, 1, 2, 3, 4, 5, 6]})),
    ),
  ));
  await t.pump();
  return t.state(find.byType(SheikhHomeScreen));
}

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  testWidgets('آخر تسجيل للطالب (أمس): تعديل كامل', (t) async {
    final s = await home(t);
    s.editDay(st, ago(1));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('تعديل تسجيل'), findsOneWidget);
    expect(find.text('✓ سمّع'), findsOneWidget);
    expect(find.text('ما سُجّل'), findsNothing);
  });
  testWidgets('يوم بعده تسجيلات: الحفظ مقفل', (t) async {
    final s = await home(t);
    s.editDay(st, ago(3));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('ما سُجّل'), findsOneWidget);
    expect(find.textContaining('يكون من الإدارة'), findsOneWidget);
  });
  testWidgets('غائب وبعده تسجيلات: يختار بين الحالات بدون سمّع', (t) async {
    final s = await home(t);
    s.editDay(st, ago(2));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('بعذر'), findsOneWidget);
    expect(find.text('سمّع'), findsNothing);
  });
  testWidgets('سجل الطالب الأسبوعي: أيقونة التعديل', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    String? opened;
    await t.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: StudentWeekScreen(
            student: st, halaqaId: 'h1', offset: 0, onEdit: (_, d) => opened = d, testLogs: Stream.value(logs)),
      ),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final days = logs.where((l) => (l['date'] as String).compareTo(dayKey(weekStart(0))) >= 0).length;
    if (days > 0) {
      expect(find.textContaining('اضغط على أي يوم'), findsOneWidget);
      await t.tap(find.textContaining('اضغط على أي يوم'));
      await t.tap(find.byType(InkWell).last);
      await t.pump();
      expect(opened, isNotNull);
    }
  });

  testWidgets('يوم فائت بدون تسجيل وبعده تسجيل: غياب فقط', (t) async {
    final s = await home(t, [logs[0], logs[2]]);
    final miss = s.missingDays(st) as List<String>;
    expect(miss, contains(ago(2)));
    expect(miss, isNot(contains(ago(5)))); // قبل أول تسجيل للطالب
    s.editDay(st, ago(2));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.textContaining('تسجيل يوم فائت'), findsOneWidget);
    expect(find.text('سمّع'), findsNothing);
  });
  testWidgets('تقرير الشهر ونتائج الاختبارات', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    final ex = [
      {'studentId': 's1', 'studentName': 'طالب', 'type': 1, 'startJuz': 30, 'endJuz': 30, 'passed': true, 'total': 92,
        'createdAt': Timestamp.now()},
      {'studentId': 's1', 'studentName': 'طالب', 'approval': true, 'passed': true, 'type': 1, 'startJuz': 29, 'endJuz': 29,
        'createdAt': Timestamp.now()},
    ];
    final r = MonthReport.build([st], [lg(ago(0), 'recited'), lg(ago(0).replaceRange(8, 10, '01'), 'absent')], ex, 0);
    expect(r.rows.first.passed, 1);
    expect(r.text('حلقة'), contains('طالب'));
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
        child: MonthReportScreen(halaqaName: 'حلقة', students: [st], logs: logs, exams: ex))));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
        child: HalaqaExamsScreen(halaqaName: 'حلقة', students: [st], exams: ex))));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('معتمد'), findsOneWidget);
    expect(find.text('ناجح'), findsWidgets);
    final rk = HalaqaRanking.build([st], [lg(ago(0), 'recited', mem: {'pages': 1})], ex, 0);
    expect(rk.topExams.length, 1); // الاعتماد لا يدخل
    expect(rk.text('حلقة'), contains('لوحة الشرف'));
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl,
        child: HalaqaRankingScreen(halaqaName: 'حلقة', students: [st], logs: logs, exams: ex))));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
