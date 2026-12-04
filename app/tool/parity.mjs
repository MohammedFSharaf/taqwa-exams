// يقارن محرك السجل اليومي في لوحة الإدارة (JS) مع محرك التطبيق (Dart) على نفس الحالات
// الاستخدام: node tool/parity.mjs ../docs/index.html cases.json
import fs from 'fs';
const [, , htmlPath, casesPath] = process.argv;
const html = fs.readFileSync(htmlPath, 'utf8');
const a = html.indexOf('// ===== ثوابت الاختبار =====');
const b = html.indexOf('// ===== Firebase =====');
if (a < 0 || b < 0) { console.error('engine markers not found'); process.exit(2); }
// دوال يحتاجها المحرك ومعرّفة خارج قسمه
const fn = (name) => {
  const i = html.indexOf(`function ${name}(`);
  if (i < 0) throw new Error('missing ' + name);
  let d = 0, j = html.indexOf('{', i);
  for (; j < html.length; j++) { if (html[j] === '{') d++; else if (html[j] === '}' && --d === 0) break; }
  return html.slice(i, j + 1);
};
const eng = new Function(html.slice(a, b) + '\n' + fn('reviewsCover') + '\nreturn { dailyStatus };')();
const cases = JSON.parse(fs.readFileSync(casesPath, 'utf8'));
const pick = (r) => ({
  mode: r.mode,
  step: r.step ? `${r.step.type}|${r.step.start}` : null,
  juz: r.juz ?? 0, juzFrom: r.juzFrom ?? 0, juzTo: r.juzTo ?? 0,
  fromG: r.fromG ?? null, suggestToG: r.suggestToG ?? null, segFrom: r.segFrom ?? null, segTo: r.segTo ?? null,
});
let bad = 0;
const byField = {};
for (const c of cases) {
  const js = pick(eng.dailyStatus(c.dir, c.start, new Set(c.passed), c.logs, c.progress, c.minNew, c.fromKey || undefined));
  const want = c.dart;
  // في مرحلة المراجعة للاختبار رقم الجزء الحالي غير مستخدم (التطبيق يحفظه، اللوحة لا)
  const diff = Object.keys(js).filter(k => !(k === 'juz' && js.mode === 'review_exam') && JSON.stringify(js[k]) !== JSON.stringify(want[k]));
  for (const k of diff) byField[k] = (byField[k] || 0) + 1;
  if (diff.length) {
    bad++;
    if (bad <= 8) console.log('MISMATCH', c.id, diff.map(k => `${k}: js=${JSON.stringify(js[k])} dart=${JSON.stringify(want[k])}`).join(' | '));
  }
}
console.log(`parity: ${cases.length - bad}/${cases.length} identical`, bad ? JSON.stringify(byField) : '');
process.exit(bad ? 1 : 0);
