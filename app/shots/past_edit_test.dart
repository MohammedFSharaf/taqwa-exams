// لقطات: تعديل يوم سابق من سجل الأسبوع
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/repo.dart';
import 'package:taqwa_exams/screens/sheikh.dart';
import 'package:taqwa_exams/screens/weekly.dart';
import 'package:taqwa_exams/screens/sheikh_extra.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'review_only_test.dart' show loadFonts, shot;
import 'package:taqwa_exams/clock.dart';

String ago(int n) {
  final d = DateTime.now();
  return dayKey(DateTime(d.year, d.month, d.day - n));
}

Map<String, dynamic> lg(String date, String status, {Map<String, dynamic>? mem, List<Map<String, dynamic>> revs = const []}) => {
      'id': 's1_$date', 'studentId': 's1', 'halaqaId': 'h1', 'date': date, 'status': status,
      'studentName': 'زين كلوسة', 'sheikhName': 'شيخ', 'newMem': mem, 'reviews': revs,
      'newPages': mem == null ? 0 : (mem['pages'] as num), 'reviewPages': revs.isEmpty ? 0 : 3.0,
    };

final st = Student('s1', 'زين كلوسة', 'h1', false, pathDir: 'asc', pathStart: 1);
final logs = [
  lg(ago(3), 'recited', mem: {'fromG': 8, 'toG': 40, 'pages': 4.0, 'label': 'البقرة 1–33'},
      revs: [{'label': 'الفاتحة', 'fromG': 1, 'toG': 7, 'pages': 1.0}]),
  lg(ago(2), 'absent'),
  lg(ago(1), 'recited', mem: {'fromG': 41, 'toG': 60, 'pages': 2.5, 'label': 'البقرة 34–53'}),
];

Widget app(GlobalKey key, Widget child) => RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Cairo', useMaterial3: true),
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  testWidgets('تعديل يوم سابق', (t) async {
    await loadFonts();
    Directory('shots_out').createSync(recursive: true);
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(app(key, StudentWeekScreen(student: st, halaqaId: 'h1', offset: 0, onEdit: (_, __) {}, testLogs: Stream.value(logs))));
    await t.pumpAndSettle();
    await shot(t, key, 'p1_week');
    await t.pumpWidget(app(key, SheikhHomeScreen(
        sheikh: const {'id': 'k1', 'name': 'شيخ', 'halaqaId': 'h1'},
        testData: SheikhTestData(students: [st], logs: logs, settings: {'sessionDays': [0, 1, 2, 3, 4, 5, 6]}))));
    await t.pumpAndSettle();
    final dynamic s = t.state(find.byType(SheikhHomeScreen));
    s.editDay(st, ago(1));
    await t.pumpAndSettle();
    await shot(t, key, 'p2_latest');
    Navigator.of(t.element(find.byType(StudentDayScreen))).pop();
    await t.pumpAndSettle();
    s.editDay(st, ago(3));
    await t.pumpAndSettle();
    await shot(t, key, 'p3_locked');
    Navigator.of(t.element(find.byType(StudentDayScreen))).pop();
    await t.pumpAndSettle();
    s.editDay(st, ago(2));
    await t.pumpAndSettle();
    await shot(t, key, 'p4_absent');
    Navigator.of(t.element(find.byType(StudentDayScreen))).pop();
    await t.pumpAndSettle();
    // يوم فائت بدون تسجيل
    await t.pumpWidget(app(key, StudentWeekScreen(
        student: st, halaqaId: 'h1', offset: 0, onEdit: (_, __) {}, missing: (_) => [ago(2)],
        testLogs: Stream.value([logs[0], logs[2]]))));
    await t.pumpAndSettle();
    await shot(t, key, 'p5_missing');
    // تقرير الشهر
    final names = ['زين كلوسة', 'أنس محمود', 'يزن إبراهيم', 'عمر حسن', 'بلال يوسف'];
    final sts = [for (var i = 0; i < names.length; i++) Student('s$i', names[i], 'h1', false)];
    final ml = <Map<String, dynamic>>[];
    final ex = <Map<String, dynamic>>[];
    final n = DateTime.now();
    for (var i = 0; i < sts.length; i++) {
      for (var d = 1; d <= 12; d++) {
        final k = dayKey(DateTime(n.year, n.month, 1).add(Duration(days: d * 2 % 28)));
        final abs = (d + i) % (3 + i) == 0;
        ml.add({'id': 's${i}_$k', 'studentId': 's$i', 'date': k, 'status': abs ? (i == 2 ? 'excused' : 'absent') : 'recited',
          'newPages': abs ? 0 : 1.0 + i * .3, 'reviewPages': abs ? 0 : 6.0 + i});
      }
      if (i != 3) {
        ex.add({'studentId': 's$i', 'studentName': names[i], 'type': 1, 'startJuz': 30 - i, 'endJuz': 30 - i, 'pathDir': 'desc',
          'passed': i != 1, 'total': i == 1 ? 79 : 96 - i, 'examinerName': 'أ. فادي',
          'createdAt': Timestamp.fromDate(DateTime(n.year, n.month, 1 + i * 3, 10))});
      }
    }
    ex.add({'studentId': 's1', 'studentName': names[1], 'type': 1, 'startJuz': 29, 'endJuz': 29, 'pathDir': 'desc', 'passed': true,
      'total': 91, 'isRetest': true, 'examinerName': 'أ. حسام', 'createdAt': Timestamp.fromDate(DateTime(n.year, n.month - 1, 20, 10))});
    await t.pumpWidget(app(key, MonthReportScreen(halaqaName: 'حلقة أبي بكر', students: sts, logs: ml, exams: ex)));
    await t.pumpAndSettle();
    await shot(t, key, 'p6_month');
    await t.pumpWidget(app(key, HalaqaExamsScreen(halaqaName: 'حلقة أبي بكر', students: sts, exams: ex)));
    await t.pumpAndSettle();
    await shot(t, key, 'p7_exams');
    await t.pumpWidget(app(key, HalaqaRankingScreen(halaqaName: 'حلقة أبي بكر', students: sts, logs: ml, exams: ex)));
    await t.pumpAndSettle();
    await shot(t, key, 'p9_rank');
    // القائمة
    await t.pumpWidget(app(key, SheikhHomeScreen(
        sheikh: const {'id': 'k1', 'name': 'شيخ', 'halaqaId': 'h1'},
        testData: SheikhTestData(students: sts, logs: ml, settings: {'sessionDays': [0, 1, 2, 3, 4, 5, 6]}))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('homeMenu')));
    await t.pumpAndSettle();
    await shot(t, key, 'p8_menu');
    expect(t.takeException(), isNull);
  });
}
