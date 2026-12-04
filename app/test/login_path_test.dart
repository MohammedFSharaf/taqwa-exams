// قرار الدخول: لا انتظار للسيرفر متى طابقت البيانات المحفوظة على الجوال
import 'package:flutter_test/flutter_test.dart';
import 'package:taqwa_exams/screens/gate.dart';
import 'package:taqwa_exams/clock.dart';

void main() {
  setUpAll(Clock.useDeviceTimeForTests);
  test('جهاز معتمد: فوري مع وبدون إنترنت', () {
    for (final on in [true, false]) {
      expect(loginPath(verifiedMatch: true, legacyMatch: false, online: on), LoginPath.instant);
      expect(loginPath(verifiedMatch: true, legacyMatch: true, online: on), LoginPath.instant);
    }
  });
  test('مطابق للمحفوظ على الجوال: فوري، والتسجيل بالخلفية عند الاتصال', () {
    expect(loginPath(verifiedMatch: false, legacyMatch: true, online: true), LoginPath.instantRegister);
    expect(loginPath(verifiedMatch: false, legacyMatch: true, online: false), LoginPath.instant);
  });
  test('أول دخول على جوال جديد: يحتاج السيرفر، وبدون إنترنت رسالة واضحة', () {
    expect(loginPath(verifiedMatch: false, legacyMatch: false, online: true), LoginPath.server);
    expect(loginPath(verifiedMatch: false, legacyMatch: false, online: false), LoginPath.offlineFirst);
  });
}
