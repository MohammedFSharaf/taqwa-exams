// لقطات شاشة حقيقية لتسجيل الطالب (تُطبع كـ base64 في سجل CI للمعاينة)
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/repo.dart';
import 'package:taqwa_exams/screens/sheikh.dart';
import 'package:taqwa_exams/clock.dart';

Future<void> loadFonts() async {
  final l = FontLoader('Cairo');
  for (final w in ['400Regular', '600SemiBold', '700Bold', '800ExtraBold']) {
    l.addFont(rootBundle.load('assets/fonts/Cairo_$w.ttf'));
  }
  await l.load();
  for (final path in ['packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf', 'packages/material_symbols_icons/fonts/MaterialSymbolsRounded.ttf']) {
    try {
      final d = await rootBundle.load(path);
      final ms = FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(Future.value(d));
      await ms.load();
      // ignore: avoid_print
      print('MSFONT ok $path');
      break;
    } catch (_) {}
  }
}

Future<void> shot(WidgetTester t, GlobalKey key, String name) async {
  await t.runAsync(() async {
    final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    File('shots_out/$name.png').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('SHOT[$name]${base64Encode(bytes)}');
  });
}

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  testWidgets('شاشة التسجيل: حفظ + مراجعة / مراجعة فقط', (t) async {
    await loadFonts();
    Directory('shots_out').createSync(recursive: true);
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final today = DateTime.now();
    final y = dayKey(today.subtract(const Duration(days: 1)));
    final key = GlobalKey();
    final st = Student('s1', 'زين كلوسة', 'h1', false, pathDir: 'asc', pathStart: 1);
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: 'Cairo', useMaterial3: true),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SheikhHomeScreen(
            sheikh: const {'id': 'k1', 'name': 'شيخ', 'halaqaId': 'h1'},
            testData: SheikhTestData(students: [st], settings: {'sessionDays': [0, 1, 2, 3, 4, 5, 6]}, logs: [
              {
                'id': 's1_$y', 'studentId': 's1', 'halaqaId': 'h1', 'date': y, 'status': 'recited',
                'newMem': {'fromG': 8, 'toG': 40, 'pages': 4.0, 'label': 'البقرة 1–33'},
                'reviews': [], 'newPages': 4.0, 'reviewPages': 0,
              }
            ]),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('زين كلوسة').first);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await shot(t, key, '1_default');
    // إضافة مراجعة من الجزء نفسه ← يظهر الاقتراح
    final chip = find.textContaining('آخر ما حفظه');
    if (chip.evaluate().isNotEmpty) {
      await t.tap(chip.first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 400));
      // ignore: avoid_print
      print('PROMPT=${find.textContaining('مراجعة فقط اليوم؟').evaluate().length}');
      await shot(t, key, '2_prompt');
    }
    await t.tap(find.text('نعم').first);
    await t.pumpAndSettle(const Duration(seconds: 9));
    expect(t.takeException(), isNull);
    await shot(t, key, '3_review_only');
  });
}
