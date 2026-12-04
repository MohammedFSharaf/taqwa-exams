import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'logic.dart';
import 'clock.dart';

class Halaqa {
  final String id, name;
  Halaqa(this.id, this.name);
}

class Student {
  final String id, name, halaqaId;
  final bool pending;
  final bool inactive; // منقطع: لا يظهر في القوائم
  final String pathDir; // desc = من الناس، asc = من البقرة
  final int pathStart;
  final String? pathFrom; // مرحلة البداية (اختيارية)
  Student(this.id, this.name, this.halaqaId, this.pending, {this.pathDir = 'desc', int? pathStart, this.inactive = false, this.pathFrom})
      : pathStart = pathStart ?? (pathDir == 'asc' ? 1 : 30);

  static Student fromDoc(String id, Map<String, dynamic> d) {
    final dir = d['pathDir'] == 'asc' ? 'asc' : 'desc';
    final st = d['pathStart'];
    final start = (st is num && st >= 1 && st <= 30) ? st.toInt() : null;
    return Student(id, (d['name'] ?? '').toString(), (d['halaqaId'] ?? '').toString(), d['status'] == 'pending',
        pathDir: dir,
        pathStart: start,
        inactive: d['status'] == 'inactive',
        pathFrom: d['pathFrom'] is String && (d['pathFrom'] as String).isNotEmpty ? d['pathFrom'] as String : null);
  }
}

/// كل التعامل مع Firebase والتخزين المحلي
class Repo {
  Repo._();
  static final Repo I = Repo._();

  final FirebaseFirestore db = FirebaseFirestore.instance;
  final FirebaseAuth auth = FirebaseAuth.instance;
  late SharedPreferences prefs;
  final List<StreamSubscription> _subs = [];

  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    Clock.init(prefs.getInt('clockSkewMs'), (v) => prefs.setInt('clockSkewMs', v));
  }

  String? get uid => auth.currentUser?.uid;

  /// أول تشغيل فقط يحتاج إنترنت، بعدها الدخول محفوظ على الجهاز
  Future<bool> ensureSignedIn() async {
    if (auth.currentUser != null) return true;
    try {
      await auth.signInAnonymously().timeout(const Duration(seconds: 25));
      return auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  /// يبقي القوائم محدّثة في ذاكرة الجهاز كلما توفر الإنترنت
  void startSync() {
    if (_subs.isNotEmpty) return;
    for (final c in ['halaqat', 'students', 'examiners', 'exams', 'permits', 'sheikhs', 'holidays']) {
      _subs.add(db.collection(c).snapshots().listen((_) {}, onError: (_) {}));
    }
    _subs.add(db.collection('settings').doc('app').snapshots().listen((d) {
      final data = d.data();
      final p = data?['password'];
      // كلمة السر القديمة (قبل تفعيل الحماية) — تُحذف من الجهاز إذا حُذفت من السيرفر
      if (p is String && p.isNotEmpty) {
        prefs.setString('appPassword', p);
      } else if (d.exists) {
        prefs.remove('appPassword');
      }
      if (data?['securityReady'] == true) prefs.setBool('secReady', true);
    }, onError: (_) {}));
  }

  /// بعد اعتماد الجهاز: إعادة فتح القوائم (كانت مرفوضة قبل الاعتماد)
  void restartSync() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    startSync();
  }

  // ===================== اعتماد الجهاز =====================
  // السيرفر يتحقق من كلمة سر التطبيق أو رمز الشيخ عند تسجيل الجهاز (لا يراها التطبيق)
  bool get deviceOk => uid != null && prefs.getString('deviceUid') == uid;
  String? get verifiedPass => prefs.getString('verifiedPass');
  String? get verifiedSheikh => prefs.getString('verifiedSheikh');
  String? get verifiedPin => prefs.getString('verifiedPin');
  /// الإدارة جهّزت الحماية: كلمة سر مرفوضة من السيرفر = خطأ (لا نرجع للتحقق القديم)
  bool get secReady => prefs.getBool('secReady') ?? false;

  /// رقم قصير يميّز الجهاز (يظهر في الإعدادات وفي قائمة الأجهزة بلوحة الإدارة)
  String? get deviceCode => uid == null ? null : deviceCodeOf(uid!);

  /// آخر استخدام للجهاز (لقائمة الأجهزة بلوحة الإدارة)
  void touchDevice() {
    if (!deviceOk) return;
    _fire(db.collection('devices').doc(uid).set({'lastMs': Clock.ms()}, SetOptions(merge: true)));
  }

  /// النتيجة: 'ok' أو 'denied' (كلمة سر/رمز خطأ) أو 'offline'
  /// [background]: لا مهلة — ينتظر حتى يُرفع الطلب متى توفر الاتصال (لا يؤخّر الدخول)
  Future<String> registerDevice({String? pass, String? sheikhId, String? pin, String? name, bool background = false}) async {
    final u = uid;
    if (u == null) return 'offline';
    try {
      final w = db.collection('devices').doc(u).set({
        'role': sheikhId != null ? 'sheikh' : 'examiner',
        if (pass != null) 'pass': pass,
        if (sheikhId != null) 'sheikhId': sheikhId,
        if (pin != null) 'pin': pin,
        if (name != null && name.isNotEmpty) 'name': name,
        'at': FieldValue.serverTimestamp(),
        'atMs': Clock.ms(),
        'lastMs': Clock.ms(),
        'code': deviceCodeOf(u),
      }, SetOptions(merge: true));
      await (background ? w : w.timeout(const Duration(seconds: 6)));
      await prefs.setString('deviceUid', u);
      if (pass != null) await prefs.setString('verifiedPass', pass);
      if (sheikhId != null && pin != null) {
        await prefs.setString('verifiedSheikh', sheikhId);
        await prefs.setString('verifiedPin', pin);
      }
      restartSync();
      return 'ok';
    } on FirebaseException catch (e) {
      return e.code == 'permission-denied' ? 'denied' : 'offline';
    } catch (_) {
      return 'offline';
    }
  }

  /// جهاز ألغت الإدارة اعتماده ← يحتاج دخولًا جديدًا
  Future<void> verifyDevice() async {
    if (!deviceOk) return;
    try {
      final d = await db
          .collection('devices')
          .doc(uid)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      if (!d.exists) {
        // ألغت الإدارة اعتماد الجهاز ← يُمسح ما حُفظ عليه من بيانات عند الفتح القادم
        await prefs.remove('deviceUid');
        // المسح فقط بعد رفع (أو رفض) كل التسجيلات المعلّقة، وإلا نحاول في الفتح القادم
        try {
          await db.waitForPendingWrites().timeout(const Duration(seconds: 20));
          await prefs.setBool('wipeCache', true);
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> fetchPasswordOnce() async {
    try {
      final d = await db.collection('settings').doc('app').get().timeout(const Duration(seconds: 15));
      final p = d.data()?['password'];
      if (p is String && p.isNotEmpty) await prefs.setString('appPassword', p);
    } catch (_) {}
  }

  String? get appPassword => prefs.getString('appPassword');

  String get deviceId {
    var id = prefs.getString('deviceId');
    if (id == null) {
      id = const Uuid().v4();
      prefs.setString('deviceId', id);
    }
    return id;
  }

  String? get examinerName => prefs.getString('examinerName');
  Future<void> setExaminerName(String n) async {
    await prefs.setString('examinerName', n);
    // اسم الجهاز في قائمة الأجهزة المعتمدة بلوحة الإدارة
    if (deviceOk) {
      _fire(db.collection('devices').doc(uid).set({'name': n}, SetOptions(merge: true)));
    }
  }

  Stream<List<Halaqa>> halaqat() => db.collection('halaqat').snapshots().map((s) {
        final l = s.docs.map((d) => Halaqa(d.id, (d.data()['name'] ?? '').toString())).toList();
        l.sort((a, b) => a.name.compareTo(b.name));
        return l;
      });

  Stream<List<Student>> students(String halaqaId) => db
          .collection('students')
          .where('halaqaId', isEqualTo: halaqaId)
          .snapshots()
          .map((s) {
        final l = s.docs
            .map((d) => Student.fromDoc(d.id, d.data()))
            .where((x) => !x.inactive)
            .toList();
        l.sort((a, b) => a.name.compareTo(b.name));
        return l;
      });

  /// كل الطلاب من كل الحلقات (للبحث السريع)
  Stream<List<Student>> allStudents() => db.collection('students').snapshots().map((s) {
        final l = s.docs
            .map((d) => Student.fromDoc(d.id, d.data()))
            .where((x) => !x.inactive)
            .toList();
        l.sort((a, b) => a.name.compareTo(b.name));
        return l;
      });

  /// كل اختبارات المركز
  Stream<QuerySnapshot<Map<String, dynamic>>> allExams() =>
      db.collection('exams').snapshots(includeMetadataChanges: true);

  Stream<List<String>> examiners() => db.collection('examiners').snapshots().map((s) {
        final l = s.docs.map((d) => (d.data()['name'] ?? '').toString()).where((n) => n.isNotEmpty).toList();
        l.sort();
        return l;
      });

  /// طالب جديد يضيفه المختبر — يُحفظ فورًا على الجهاز ويُرفع عند توفر الإنترنت
  Student addPendingStudent(String name, String halaqaId, String pathDir, int pathStart) {
    final ref = db.collection('students').doc();
    ref.set({
      'name': name,
      'halaqaId': halaqaId,
      'status': 'pending',
      'pathDir': pathDir,
      'pathStart': pathStart,
      'createdBy': examinerName ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    }).then((_) {}, onError: (Object e) => _report(e));
    return Student(ref.id, name, halaqaId, true, pathDir: pathDir, pathStart: pathStart);
  }

  /// حفظ الاختبار — لا ننتظر السيرفر، Firestore يرفعه تلقائيًا عند الاتصال
  void saveExam(String id, Map<String, dynamic> data) {
    db.collection('exams').doc(id).set(data).then((_) {}, onError: (Object e) => _report(e));
  }

  /// اختبارات طالب معيّن من كل الأجهزة (لمعرفة الإعادة)
  Stream<List<Map<String, dynamic>>> studentExams(String studentId) => db
      .collection('exams')
      .where('studentId', isEqualTo: studentId)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()).toList());

  /// أذونات الإدارة لإعادة اختبار ناجح لطالب معيّن
  Stream<List<Map<String, dynamic>>> permitsFor(String studentId) => db
      .collection('permits')
      .where('studentId', isEqualTo: studentId)
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()).toList());

  // ===== السجل اليومي =====
  List<Map<String, dynamic>> _docs(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map((d) => <String, dynamic>{'id': d.id, ...d.data()}).toList();

  Stream<List<Map<String, dynamic>>> sheikhs() => db.collection('sheikhs').snapshots().map(_docs);
  Stream<Map<String, dynamic>> settings() =>
      db.collection('settings').doc('app').snapshots().map((d) => d.data() ?? <String, dynamic>{});
  Stream<List<Map<String, dynamic>>> holidays() => db.collection('holidays').snapshots().map(_docs);
  Stream<List<Map<String, dynamic>>> halaqaLogs(String halaqaId) => db
      .collection('logs')
      .where('halaqaId', isEqualTo: halaqaId)
      .snapshots(includeMetadataChanges: true)
      .map((s) => s.docs
          .map((d) => <String, dynamic>{'id': d.id, '_pending': d.metadata.hasPendingWrites, ...d.data()})
          .toList());
  Stream<List<Map<String, dynamic>>> halaqaProgress(String halaqaId) =>
      db.collection('progress').where('halaqaId', isEqualTo: halaqaId).snapshots().map(_docs);
  Stream<List<Map<String, dynamic>>> halaqaExams(String halaqaId) =>
      db.collection('exams').where('halaqaId', isEqualTo: halaqaId).snapshots().map(_docs);
  /// كل سجل طالب مرة واحدة (لمن بدأ جزءه قبل نافذة السجل الحديث)
  Future<List<Map<String, dynamic>>> studentLogsOnce(String studentId) async {
    final q = await db.collection('logs').where('studentId', isEqualTo: studentId).get();
    return q.docs.map((d) => {...d.data(), 'id': d.id}).toList();
  }

  Stream<List<Map<String, dynamic>>> studentLogs(String studentId) =>
      db.collection('logs').where('studentId', isEqualTo: studentId).snapshots().map(_docs);
  /// سجل آخر [days] يومًا لكل المركز (لقائمة الجاهزين للاختبار)
  Stream<List<Map<String, dynamic>>> recentLogs(int days) {
    final n = Clock.now();
    final d = DateTime(n.year, n.month, n.day - days);
    String two(int n) => n.toString().padLeft(2, '0');
    final from = '${d.year}-${two(d.month)}-${two(d.day)}';
    return db.collection('logs').where('date', isGreaterThanOrEqualTo: from).snapshots().map(_docs);
  }

  Stream<List<Map<String, dynamic>>> allProgress() => db.collection('progress').snapshots().map(_docs);
  Stream<List<Map<String, dynamic>>> allPermits() => db.collection('permits').snapshots().map(_docs);

  Stream<Map<String, dynamic>?> studentProgress(String studentId) =>
      db.collection('progress').doc(studentId).snapshots().map((d) => d.data());

  /// يُستدعى إذا رفض السيرفر حفظًا (تضبطه الواجهة لإظهار رسالة) — بدل ابتلاع الخطأ بصمت
  static void Function(String message)? onWriteError;

  static void _report(Object e) {
    if (e is FirebaseException && e.code == 'permission-denied') {
      onWriteError?.call('رفض السيرفر حفظ آخر تسجيل: هذا الجهاز غير معتمد. اخرج وادخل من جديد مع الإنترنت.');
    } else if (e is FirebaseException && e.code != 'unavailable') {
      onWriteError?.call('تعذّر حفظ آخر تسجيل على السيرفر (${e.code}). تأكد من الإنترنت وأعد المحاولة.');
    }
  }

  void _fire(Future<void> f) => f.then((_) {}, onError: (Object e) => _report(e));

  /// سجل الطالب لليوم: مستند واحد لكل طالب في كل يوم
  void saveLog(String studentId, String date, Map<String, dynamic> data, {Map<String, dynamic>? prev}) {
    _fire(db.collection('logs').doc('${studentId}_$date').set({
      ...data,
      'studentId': studentId,
      'date': date,
      'updatedAt': FieldValue.serverTimestamp(),
      'clientAt': Clock.ms(),
    }));
    // تسجيل يوم فائت من الشيخ ← سجل التعديلات
    if (prev == null && data['editedBy'] != null) {
      _fire(db.collection('audit').add({
        'atMs': Clock.ms(),
        'at': FieldValue.serverTimestamp(),
        'by': data['editedBy'].toString(),
        'source': 'app',
        'action': 'تسجيل يوم فائت',
        'target': (data['studentName'] ?? '').toString(),
        'studentId': studentId,
        'details': date,
        'before': '—',
        'after': logBrief(data),
      }));
    }
    // تعديل تسميع سبق تسجيله ← سجل التعديلات
    if (prev != null && prev['status'] != null) {
      final before = logBrief(prev), after = logBrief(data);
      if (before != after) {
        _fire(db.collection('audit').add({
          'atMs': Clock.ms(),
          'at': FieldValue.serverTimestamp(),
          'by': (data['editedBy'] ?? data['sheikhName'] ?? '').toString(),
          'source': 'app',
          'action': 'تعديل تسميع',
          'target': (data['studentName'] ?? '').toString(),
          'studentId': studentId,
          'details': date,
          'before': before,
          'after': after,
        }));
      }
    }
  }

  static String logBrief(Map<String, dynamic> l) {
    String f(dynamic n) => (n is num ? n.toDouble() : 0.0).toStringAsFixed(1);
    final st = switch (l['status']) {
      'recited' => 'سمّع',
      'norecite' => 'لم يسمّع',
      'absent' => 'غائب',
      'excused' => 'غائب بعذر',
      _ => (l['status'] ?? '').toString(),
    };
    final parts = <String>[st];
    final nm = l['newMem'];
    if (nm is Map) parts.add('حفظ: ${nm['label'] ?? ''} (${f(l['newPages'])} ص)');
    final rv = l['reviews'];
    if (rv is List && rv.isNotEmpty) parts.add('مراجعة: ${f(l['reviewPages'])} ص');
    return parts.join(' · ');
  }

  /// نقطة البداية / آخر آية محفوظة
  void setProgress(String studentId, String halaqaId, int? lastG, String by) {
    _fire(db.collection('progress').doc(studentId).set({
      'halaqaId': halaqaId,
      'lastG': lastG,
      'fresh': lastG == null,
      'setBy': by,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)));
  }

  /// سورة البداية في جزء ('first' أول سورة بترتيب المصحف، 'last' آخر سورة)
  void setJuzStart(String studentId, String halaqaId, int juz, String start, String by) {
    _fire(db.collection('progress').doc(studentId).set({
      'halaqaId': halaqaId,
      'juzOrder': {'$juz': start},
      'juzOrderBy': by,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)));
  }

  void setHalaqaHoliday(String halaqaId, String date, bool on, String by) {
    final ref = db.collection('holidays').doc('${halaqaId}_$date');
    if (on) {
      _fire(ref.set({'halaqaId': halaqaId, 'date': date, 'reason': 'إجازة الحلقة', 'by': by}));
    } else {
      _fire(ref.delete());
    }
  }

  /// جلسة تحفيظ إضافية للحلقة كاملة (في يوم ليس يوم تحفيظ) — يُحسب فيها الغياب
  void setHalaqaExtra(String halaqaId, String date, bool on, String by) {
    final ref = db.collection('holidays').doc('x_${halaqaId}_$date');
    if (on) {
      _fire(ref.set({'halaqaId': halaqaId, 'date': date, 'kind': 'extra', 'reason': 'جلسة تحفيظ إضافية', 'by': by}));
    } else {
      _fire(ref.delete());
    }
  }

  String? get sheikhId => prefs.getString('sheikhId');
  Future<void> setSheikhId(String? id) =>
      id == null ? prefs.remove('sheikhId') : prefs.setString('sheikhId', id);
  String? get lastRole => prefs.getString('lastRole');
  Future<void> setLastRole(String r) => prefs.setString('lastRole', r);

  Stream<QuerySnapshot<Map<String, dynamic>>> myExams() => db
      .collection('exams')
      .where('authorUid', isEqualTo: uid)
      .snapshots(includeMetadataChanges: true);
}
