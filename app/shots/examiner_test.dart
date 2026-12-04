// لقطات شاشات المختبر: التصحيح أثناء الاختبار، والتجويد والأداء
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/clock.dart';
import 'package:taqwa_exams/logic.dart';
import 'package:taqwa_exams/screens/exam.dart';
import 'package:taqwa_exams/screens/finish.dart';

import 'home_test.dart' show fonts, snap;

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  testWidgets('شاشات المختبر', (t) async {
    await fonts();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    final setup = ExamSetup(
        dir: 'desc', halaqaId: 'h1', halaqaName: 'حلقة أبي بكر', studentId: 's1', studentName: 'زين كلوسة',
        type: 1, startJuz: 29, endJuz: 29, isRetest: false, createdAt: DateTime.now().subtract(const Duration(minutes: 7)));
    Widget app(Widget c, {bool dark = false}) => RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(fontFamily: 'Cairo', useMaterial3: true, brightness: dark ? Brightness.dark : Brightness.light),
            home: Directionality(textDirection: TextDirection.rtl, child: c),
          ),
        );
    await t.pumpWidget(app(ExamScreen(setup: setup)));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    await snap(t, key, 'x1_exam');
    final qs = [for (var i = 0; i < qCount; i++) QuestionMark()];
    qs[0].errors = 1;
    qs[1].alerts = 2;
    await t.pumpWidget(app(FinishScreen(setup: setup, questions: qs)));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    await snap(t, key, 'x2_finish');
  });
}
