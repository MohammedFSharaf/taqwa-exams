// لقطات حقيقية لشاشة الشيخ بالتصميم الجديد (للمعاينة فقط)
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/daily.dart';
import 'package:taqwa_exams/repo.dart';
import 'package:taqwa_exams/screens/sheikh.dart';
import 'package:taqwa_exams/screens/widgets.dart';
import 'package:taqwa_exams/clock.dart';

Future<void> fonts() async {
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

Future<void> snap(WidgetTester t, GlobalKey k, String n) async {
  await t.runAsync(() async {
    final b = k.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    // ignore: avoid_print
    print('SHOT[$n]${base64Encode(bytes)}');
  });
}

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  final today = dayKey(DateTime.now());
  final y = dayKey(DateTime.now().subtract(const Duration(days: 1)));
  final names = ['يوسف أحمد', 'عبد الله محمود', 'أنس خالد', 'عمر سامي', 'بلال يوسف', 'زيد حسن', 'معاذ علي', 'حمزة إبراهيم'];
  final st = [for (var i = 0; i < names.length; i++) Student('s$i', names[i], 'h1', false, pathDir: 'asc', pathStart: 1)];
  Map<String, dynamic> lg(String sid, String date, String status, [int a = 8, int b = 40]) => {
        'id': '${sid}_$date', 'studentId': sid, 'halaqaId': 'h1', 'date': date, 'status': status,
        if (status == 'recited') 'newMem': {'fromG': a, 'toG': b, 'pages': 4.0, 'label': 'البقرة ${a - 7}–${b - 7}'},
        'reviews': [], 'newPages': status == 'recited' ? 4.0 : 0, 'reviewPages': 0};
  final logs = [
    for (var i = 0; i < 8; i++) lg('s$i', y, 'recited', 8, 30 + i * 4),
    lg('s0', today, 'recited', 31, 45), lg('s1', today, 'absent'), lg('s5', today, 'recited', 51, 60),
  ];
  final exams = [{'studentId': 's4', 'halaqaId': 'h1', 'type': 1, 'startJuz': 1, 'endJuz': 1, 'pathDir': 'asc', 'passed': true, 'total': 96, 'createdAt': Timestamp.now()}];

  Future<GlobalKey> open(WidgetTester t, {List<int> days = const [0, 1, 2, 3, 4, 5, 6], List<Map<String, dynamic>> hol = const []}) async {
    await fonts();
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Cairo', useMaterial3: true, colorSchemeSeed: brandBlue, scaffoldBackgroundColor: pageBg),
      home: Directionality(textDirection: TextDirection.rtl, child: SheikhHomeScreen(
        sheikh: const {'id': 'k1', 'name': 'محمد جودة', 'halaqaId': 'h1'},
        testData: SheikhTestData(students: st, settings: {'sessionDays': days}, logs: logs, exams: exams, holidays: hol))))));
    await t.pumpAndSettle();
    return key;
  }

  testWidgets('remaining+done+menu', (t) async {
    final k = await open(t);
    await snap(t, k, 'h1_rest');
    await t.tap(find.textContaining('تم ').first);
    await t.pumpAndSettle();
    await snap(t, k, 'h2_done');
    await t.tap(find.byKey(const Key('homeMenu')));
    await t.pumpAndSettle();
    await snap(t, k, 'h3_menu');
  });
  testWidgets('holiday', (t) async {
    final k = await open(t, hol: [{'id': 'h1_$today', 'halaqaId': 'h1', 'date': today}]);
    await snap(t, k, 'h4_holiday');
  });
  testWidgets('locked', (t) async {
    final k = await open(t, days: [0, 1, 2, 3, 4, 5, 6].where((d) => d != jsDay(DateTime.now())).toList());
    await snap(t, k, 'h5_locked');
  });
}
