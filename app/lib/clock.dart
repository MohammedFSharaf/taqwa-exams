import 'dart:io';

import 'package:http/http.dart' as http;

/// الوقت بتوقيت غزة (مثل لوحة الإدارة)، مصحّحًا بفرق ساعة الجوال عن وقت السيرفر.
/// كل ما يحدد «اليوم» (تاريخ التسجيل، يوم الأسبوع، المهل) يمر من هنا،
/// حتى لا يُسجَّل تسميع على يوم خطأ إذا كانت ساعة الجوال أو منطقته الزمنية غير مضبوطة.
class Clock {
  Clock._();

  /// وقت السيرفر ناقص وقت الجوال
  static Duration skew = Duration.zero;
  static Future<void> Function(int ms)? _save;
  static bool _device = false;

  /// للفحوصات: وقت الجهاز كما هو (بيئة الفحص بتوقيت UTC)
  static void useDeviceTimeForTests() => _device = true;
  static DateTime? _synced;

  /// [saved]: آخر فرق محفوظ على الجهاز، [save]: لحفظ الفرق الجديد (بدون اعتماد على Flutter هنا)
  static void init(int? saved, Future<void> Function(int ms) save) {
    _save = save;
    skew = Duration(milliseconds: saved ?? 0);
  }

  /// اللحظة الحالية الصحيحة (UTC)
  static DateTime nowUtc() => DateTime.now().toUtc().add(skew);
  static int ms() => nowUtc().millisecondsSinceEpoch;

  /// الآن بتوقيت غزة (الحقول = الساعة في غزة)
  static DateTime now() => gz(nowUtc());

  /// أي لحظة ← الساعة في غزة
  static DateTime gz(DateTime t) {
    if (_device) return t.toLocal();
    final u = t.toUtc();
    final w = u.add(gazaOffset(u));
    return DateTime(w.year, w.month, w.day, w.hour, w.minute, w.second, w.millisecond);
  }

  /// ساعة الجوال تختلف عن الحقيقة بأكثر من 10 دقائق
  static bool get skewed => skew.inMinutes.abs() >= 10;

  /// المنطقة الزمنية للجوال ليست +2/+3 (توقيت فلسطين)
  static bool get tzWrong {
    if (_device) return false;
    final o = DateTime.now().timeZoneOffset;
    return o != const Duration(hours: 2) && o != const Duration(hours: 3);
  }

  /// فرق توقيت غزة عن UTC في لحظة معيّنة:
  /// إن كانت منطقة الجوال +2/+3 نعتمدها (تعرف التوقيت الصيفي بدقة)، وإلا تقريب التوقيت الصيفي
  static Duration gazaOffset(DateTime utc) {
    if (!tzWrong) return utc.toLocal().timeZoneOffset;
    return approxOffset(utc);
  }

  /// تقريب: التوقيت الصيفي من آخر سبت في مارس إلى آخر سبت في أكتوبر
  static Duration approxOffset(DateTime utc) {
    DateTime lastSat(int y, int m) {
      var d = DateTime.utc(y, m + 1, 0);
      while (d.weekday != DateTime.saturday) {
        d = d.subtract(const Duration(days: 1));
      }
      return d;
    }

    final y = utc.year;
    final s = lastSat(y, 3), e = lastSat(y, 10);
    return !utc.isBefore(s) && utc.isBefore(e) ? const Duration(hours: 3) : const Duration(hours: 2);
  }

  /// يقيس فرق ساعة الجوال عن وقت السيرفر (من ترويسة Date) — مرة كل ساعة على الأكثر
  static Future<void> sync() async {
    final last = _synced;
    if (last != null && DateTime.now().difference(last).inMinutes.abs() < 60) return;
    try {
      final t0 = DateTime.now();
      final r = await http.head(Uri.parse('https://firestore.googleapis.com/')).timeout(const Duration(seconds: 8));
      final t1 = DateTime.now();
      final h = r.headers['date'];
      if (h == null || t1.difference(t0).inSeconds > 5) return;
      final server = HttpDate.parse(h);
      final mid = t0.add(Duration(milliseconds: t1.difference(t0).inMilliseconds ~/ 2));
      var d = server.difference(mid.toUtc());
      // دقة الترويسة ثانية واحدة: فرق صغير = لا فرق
      if (d.inSeconds.abs() < 5) d = Duration.zero;
      skew = d;
      _synced = DateTime.now();
      await _save?.call(d.inMilliseconds);
    } catch (_) {}
  }
}
