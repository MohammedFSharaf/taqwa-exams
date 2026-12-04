// فحص شاشة الشيخ: تُفتح بكل حالات الطلاب دون أن تتعطل (شاشة بيضاء)
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/logic.dart';
import 'package:taqwa_exams/repo.dart';
import 'package:taqwa_exams/screens/sheikh.dart';
import 'package:taqwa_exams/clock.dart';

const h = 'h1';
final today = dayKey(DateTime.now());
final students = [
  Student('s1', 'طالب سمّع', h, false),
  Student('s2', 'طالب غائب', h, false),
  Student('s3', 'طالب اختبر فقط', h, false),
  Student('s4', 'طالب لم يُسجَّل', h, false),
  Student('s5', 'طالب له اعتماد إداري اليوم', h, false),
  Student('s6', 'طالب لم يجتز اليوم', h, false),
  Student('s7', 'طالب اختبر وسمّع', h, false),
  Student('s8', 'طالب أُغلق اختباره', h, false),
  Student('s9', 'طالب من البقرة', h, false, pathDir: 'asc'),
  Student('s10', 'طالب جديد', h, true),
];
Map<String, dynamic> log(String sid, String status, {bool withMem = true}) => {
      'id': '${sid}_$today',
      'studentId': sid,
      'halaqaId': h,
      'date': today,
      'status': status,
      if (status == 'recited' && withMem) 'newMem': {'label': 'الناس 1–6', 'fromG': 6231, 'toG': 6236, 'pages': 0.5},
      'reviews': [],
      'newPages': status == 'recited' ? 0.5 : 0,
      'reviewPages': 0,
    };
Map<String, dynamic> exam(String sid, {bool passed = true, bool closed = false, bool approval = false, DateTime? at}) => {
      'studentId': sid,
      'halaqaId': h,
      'type': 1,
      'startJuz': 30,
      'endJuz': 30,
      'pathDir': 'desc',
      'passed': passed,
      'closed': closed,
      'total': approval || closed ? null : (passed ? 96 : 70),
      if (approval) 'approval': true,
      'createdAt': Timestamp.fromDate(at ?? DateTime.now()),
    };
final logs = [log('s1', 'recited'), log('s2', 'absent'), log('s7', 'recited', withMem: false)];
final exams = [
  exam('s3'),
  exam('s5', approval: true),
  exam('s6', passed: false),
  exam('s7'),
  exam('s8', passed: false, closed: true),
  exam('s4', at: DateTime.now().subtract(const Duration(days: 3))),
];
final allDays = [0, 1, 2, 3, 4, 5, 6];
final notToday = allDays.where((d) => d != jsDay(DateTime.now())).toList();

Future<void> open(WidgetTester t, SheikhTestData d) async {
  t.view.physicalSize = const Size(1080, 16000); // طويلة: كل الصفوف تُبنى (القائمة كسولة)
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: SheikhHomeScreen(sheikh: const {'id': 'k1', 'name': 'شيخ', 'halaqaId': h}, testData: d),
    ),
  ));
  await t.pump();
}

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  testWidgets('يوم تحفيظ: كل الحالات بدون تعطل، ومن اختبر فقط في قسمه', (t) async {
    await open(t, SheikhTestData(students: students, logs: logs, exams: exams, settings: {'sessionDays': allDays}));
    expect(t.takeException(), isNull);
    // الباقي: s4، s5 (اعتماد لا يُعدّ حضورًا)، s9، s10
    expect(find.textContaining('الباقي 4'), findsOneWidget);
    expect(find.text('تسجيل متتالي'), findsOneWidget);
    // «تم»: سمّع/غائب/اختبر وسمّع + من اختبر فقط (s3، s6، s8)
    await t.tap(find.textContaining('تم 6'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('✓ اختبر'), findsNWidgets(3));
    // القائمة ⋯ فيها تسجيل الباقين غائبين
    await t.tap(find.byKey(const Key('homeMenu')));
    await t.pumpAndSettle();
    expect(find.textContaining('تسجيل الباقين غائبين'), findsOneWidget);
  });
  testWidgets('يوم ليس يوم تحفيظ (مقفل)', (t) async {
    await open(t, SheikhTestData(students: students, logs: logs, exams: exams, settings: {'sessionDays': notToday}));
    expect(t.takeException(), isNull);
  });
  testWidgets('إجازة الحلقة', (t) async {
    await open(t, SheikhTestData(students: students, logs: logs, exams: exams, settings: {'sessionDays': allDays},
        holidays: [{'id': '${h}_$today', 'halaqaId': h, 'date': today}]));
    expect(t.takeException(), isNull);
  });
  testWidgets('الكل سجّل أو اختبر', (t) async {
    await open(t, SheikhTestData(students: students.take(3).toList(), logs: logs, exams: exams, settings: {'sessionDays': allDays}));
    expect(t.takeException(), isNull);
    expect(find.textContaining('سجّلت كل الطلاب'), findsOneWidget);
  });
  testWidgets('حلقة فارغة وبيانات ناقصة', (t) async {
    await open(t, SheikhTestData(students: const [], settings: const {}));
    expect(t.takeException(), isNull);
    await open(t, SheikhTestData(students: students, exams: [
      {'studentId': 's1'}, // اختبار ناقص الحقول
      {'studentId': 's2', 'createdAt': null, 'passed': true},
    ]));
    expect(t.takeException(), isNull);
  });
}
