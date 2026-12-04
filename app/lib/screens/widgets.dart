import 'package:flutter/material.dart';

import '../logic.dart';
import '../env.dart';
import '../slogan.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dedication.dart';
import 'ui.dart';

// ألوان «سماء الشعار»
const Color brandGreen = Color(0xFF0A6FA6); // اللون الأساسي (أزرق الشعار) — الاسم قديم
const Color brandBlue = Color(0xFF0A86C4);
const Color brandNavy = Color(0xFF0B3F63);
const Color brandGold = Color(0xFFC99A10);
const Color goldButton = Color(0xFFE3B21B);
const Color okGreen = Color(0xFF1E8A4C);
const Color skyLight = Color(0xFFE6F2FA);
const Color pageBg = Color(0xFFF6FAFD);
// ألوان الحالات (موحّدة في كل الشاشات)
const Color badRed = Color(0xFFC0392B); // غائب / لم يجتز
const Color warnAmber = Color(0xFFC88A12); // بعذر / تنبيه
const Color softRed = Color(0xFFE57373); // حضر ولم يسمّع
const Color mutedGrey = Color(0xFF9AAAB6); // لم يُسجَّل
const Color goldInk = Color(0xFF3B2C00); // النص على الأزرار الذهبية
const LinearGradient goldGradient = LinearGradient(colors: [Color(0xFFF2C94C), Color(0xFFDDA915)]);
/// ظل شريط الأزرار السفلي
const List<BoxShadow> barShadow = [BoxShadow(color: Color(0x14000000), blurRadius: 10, offset: Offset(0, -2))];

/// لون حالة الحضور في السجل اليومي
Color statusColor(String? st) => switch (st) {
      'recited' => okGreen,
      'absent' => badRed,
      'excused' => warnAmber,
      'norecite' => softRed,
      _ => mutedGrey,
    };

/// الواجهة العلوية: شعار المركز واسمه وشعار «نحو مدرسة قرآنية»
class AppHeader extends StatelessWidget {
  const AppHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 8),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: context.dark
              ? const [Color(0xFF123047), Color(0xFF0F2131), Color(0x000D161E)]
              : const [Color(0xFFCFEAFB), Color(0xFFEAF6FD), Color(0x00F6FAFD)],
          stops: [0, 0.55, 1],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Column(
        children: [
          GestureDetector(
            onLongPress: () => showAboutApp(context),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: brandBlue.withOpacity(0.25), blurRadius: 22, offset: const Offset(0, 8)),
                  BoxShadow(color: Colors.white.withOpacity(0.7), spreadRadius: 6),
                ],
              ),
              child: ClipOval(
                child: Image.asset('assets/logo.png', width: 100, height: 100, fit: BoxFit.contain),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            centerName,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.ink, fontSize: 20, fontWeight: FontWeight.w800, height: 1.5),
          ),
          const SizedBox(height: 8),
          Image.memory(context.dark ? sloganPng : sloganDarkPng, height: 40, fit: BoxFit.contain, gaplessPlayback: true),
          if (kBeta)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(color: goldButton, borderRadius: BorderRadius.circular(8)),
              child: const Text('نسخة تجريبية', style: TextStyle(color: brandNavy, fontWeight: FontWeight.bold)),
            ),
          const SizedBox(height: 10),
          const SizedBox(height: 92, width: 240, child: CustomPaint(painter: MosquePainter())),
        ],
      ),
    );
  }
}

/// سطر الآية الكريمة بأسفل الشاشة
class AyahLine extends StatelessWidget {
  const AyahLine({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Text(
        '﴿ $ayahText ﴾',
        textAlign: TextAlign.center,
        style: TextStyle(color: Color(0xFFA2852A), fontSize: 15, height: 1.6, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// زر اختيار بقسمين (بدون أيقونات)
class TwoWaySwitch extends StatelessWidget {
  final String first, second;
  final bool firstSelected;
  final ValueChanged<bool> onChanged;
  const TwoWaySwitch(
      {super.key, required this.first, required this.second, required this.firstSelected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget part(String t, bool on, bool isFirst) => Expanded(
          child: InkWell(
            onTap: () {
              haptic();
              onChanged(isFirst);
            },
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: on ? brandBlue : Colors.transparent,
                boxShadow: on ? const [BoxShadow(color: Color(0x330A86C4), blurRadius: 10, offset: Offset(0, 3))] : null,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(t,
                  style: TextStyle(
                      color: on ? Colors.white : context.sub, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: context.dark ? const Color(0xFF1A2733) : const Color(0xFFE8F1F6), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [part(first, firstSelected, true), part(second, !firstSelected, false)]),
    );
  }
}

/// زر كبير للشاشة الرئيسية
class BigButton extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onPressed;
  final bool filled;
  final bool gold; // زر ذهبي للأفعال المهمة
  const BigButton(
      {super.key, required this.icon, required this.text, required this.onPressed, this.filled = true, this.gold = false});

  @override
  Widget build(BuildContext context) {
    if (gold && filled) return GoldButton(icon: icon, text: text, onPressed: onPressed, height: 60);
    final style = ButtonStyle(
      minimumSize: WidgetStateProperty.all(const Size.fromHeight(60)),
      textStyle: WidgetStateProperty.all(const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      backgroundColor: gold ? WidgetStateProperty.all(goldButton) : null,
      foregroundColor: gold ? WidgetStateProperty.all(const Color(0xFF3B2C00)) : null,
    );
    return filled
        ? FilledButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(text), style: style)
        : OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(text), style: style);
  }
}

/// عنوان الشريط العلوي مع شعار المركز الصغير
class BrandTitle extends StatelessWidget {
  final String title;
  const BrandTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
          child: ClipOval(child: Image.asset('assets/logo.png', width: 28, height: 28, fit: BoxFit.contain)),
        ),
        const SizedBox(width: 8),
        Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// صف اختيارات متساوية (بدون أيقونات)
class SegmentedRow extends StatelessWidget {
  final List<String> items;
  final int selected;
  final ValueChanged<int> onChanged;
  const SegmentedRow({super.key, required this.items, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) => PillChoice(items: items, selected: selected, onChanged: onChanged);
}

/// اسم المطوّر
const devCredit = 'Eng. Mohammed F Sharaf';

Future<String> appVersionText() async {
  try {
    final info = await PackageInfo.fromPlatform();
    final v = info.version.endsWith('.0') ? info.version.substring(0, info.version.length - 2) : info.version;
    final first = info.version == '1.0.0' ? 'الإصدار الأول ' : 'الإصدار ';
    return '$first$v${kBeta ? ' — تجريبي' : ''}';
  } catch (_) {
    return '';
  }
}

/// «حول التطبيق»: رقم الإصدار واسم المطوّر (بشكل خفيف)
class DevCredit extends StatelessWidget {
  const DevCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final st = TextStyle(color: context.sub, fontSize: 11.5, height: 1.7);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FutureBuilder<String>(
        future: appVersionText(),
        builder: (context, snap) => Column(
          children: [
            const Divider(),
            Text('حول التطبيق', style: TextStyle(color: context.sub, fontSize: 12, fontWeight: FontWeight.bold)),
            if ((snap.data ?? '').isNotEmpty)
              Text.rich(
                TextSpan(children: [
                  const TextSpan(text: ''),
                  TextSpan(text: snap.data!, style: const TextStyle(fontWeight: FontWeight.bold)),
                ]),
                textAlign: TextAlign.center,
                style: st,
              ),
            Text.rich(
              const TextSpan(children: [
                TextSpan(text: 'تصميم وتطوير: '),
                TextSpan(text: devCredit, style: TextStyle(fontWeight: FontWeight.bold)),
              ]),
              textAlign: TextAlign.center,
              style: st,
            ),
          ],
        ),
      ),
    );
  }
}

/// نافذة «حول التطبيق» (تفتح بضغطة طويلة على الشعار)
void showAboutApp(BuildContext context) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      content: const SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [DedicationLine(), SizedBox(height: 6), DevCredit()])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ),
  );
}

// ===================== صدقة جارية =====================
const dedicationShort = 'صدقة جارية عن أرواح مؤسسي مركز التقوى — رحمهم الله';
const dedicationIntro =
    'أُنجز هذا العمل صدقةً جاريةً عن أرواح من وضعوا اللبنات الأولى لمركز التقوى لتعليم وتحفيظ القرآن الكريم، '
    'ليبقى أجره موصولًا لهم ما دام في المركز حافظٌ يحفظ، ومُسمِّعٌ يُسمِّع، ومختبِرٌ يختبر:';
const dedicationNames = [
  'الشيخ ياسر العفيفي (أبو حمزة)',
  'الشيخ محمد صيام (أبو أنس)',
  'الشيخ أمجد هتهت (أبو الأدهم)',
  'الشيخ مصطفى المدهون (أبو جعفر)',
  'الشيخ وسام أبو كويك (أبو حازم)',
  'الشيخ عبد الرحمن العفيفي (أبو صلاح)',
  'الشيخ يوسف العفيفي (أبو الحسن)',
  'الشيخ عبد الرحيم شرف (أبو خالد)',
];
const dedicationOutro =
    'رحمهم الله رحمةً واسعة، وأسكنهم الفردوس الأعلى، ونسأل الله أن يتقبّل هذا العمل ويجعله في ميزان حسناتهم.';

void showDedication(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DedicationScreen()));
}

/// سطر قصير قابل للضغط يفتح النص الكامل
class DedicationLine extends StatelessWidget {
  const DedicationLine({super.key});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showDedication(context),
      borderRadius: BorderRadius.circular(8),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: Text(dedicationShort,
            textAlign: TextAlign.center,
            style: TextStyle(color: brandGold, fontSize: 12.5, fontWeight: FontWeight.bold, height: 1.6)),
      ),
    );
  }
}

/// ألوان مربعات الأيقونات (كل نوع بلونه)
enum Tone { blue, green, gold, red, purple, navy, grey }

/// أيقونة ممتلئة بيضاء داخل مربع مدوّر بتدرّج لوني وظل خفيف
class IconTile extends StatelessWidget {
  final IconData icon;
  final Tone tone;
  final double size;
  const IconTile(this.icon, {super.key, this.tone = Tone.blue, this.size = 44});

  static (Color, Color) colors(Tone t) => switch (t) {
        Tone.blue => (const Color(0xFF1C9FDF), const Color(0xFF0A6FA6)),
        Tone.green => (const Color(0xFF2FAE66), const Color(0xFF17733F)),
        Tone.gold => (const Color(0xFFF0C243), const Color(0xFFC98E0B)),
        Tone.red => (const Color(0xFFE25544), const Color(0xFFA8281B)),
        Tone.purple => (const Color(0xFF8170F0), const Color(0xFF4F3FC4)),
        Tone.navy => (const Color(0xFF2B6A99), const Color(0xFF0B3F63)),
        Tone.grey => (const Color(0xFF94A4B0), const Color(0xFF5E6F7B)),
      };

  @override
  Widget build(BuildContext context) {
    final (a, b) = colors(tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [a, b]),
        borderRadius: BorderRadius.circular(size * .32),
        boxShadow: [BoxShadow(color: a.withOpacity(.32), blurRadius: size * .28, offset: Offset(0, size * .1))],
      ),
      child: Icon(icon, color: Colors.white, size: size * .56, fill: 1),
    );
  }
}
