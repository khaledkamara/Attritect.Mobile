// Taps in Android's file screens while files_test.dart runs: "Save" when saving, else the newest file named Products*.
import { execFileSync } from 'node:child_process';
import { setTimeout as sleep } from 'node:timers/promises';

const adb = (...args) => execFileSync('adb', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 20000 });
for (let i = 0; i < 200; i++) {
  await sleep(1500);
  let xml = '';
  try {
    adb('shell', 'uiautomator', 'dump', '/sdcard/ui.xml');
    xml = adb('exec-out', 'cat', '/sdcard/ui.xml');
  } catch { continue; }
  if (!xml.includes('documentsui')) continue;
  const nodes = [...xml.matchAll(/<node [^>]*>/g)].map(m => {
    const get = name => (m[0].match(new RegExp(` ${name}="([^"]*)"`)) ?? [])[1] ?? '';
    const [x1, y1, x2, y2] = get('bounds').match(/\d+/g).map(Number);
    return { text: get('text'), kind: get('class'), enabled: get('enabled') === 'true', x: (x1 + x2) >> 1, y: (y1 + y2) >> 1 };
  });
  const target = nodes.find(n => /^save$/i.test(n.text)) ?? nodes.find(n => /^Products.*\.csv$/.test(n.text) && !n.kind.endsWith('EditText'));
  console.log(target ? `tap ${target.text} ${target.x},${target.y} enabled=${target.enabled}` : `seen: ${nodes.map(n => n.text).filter(Boolean).join(' | ')}`);
  if (target) adb('shell', 'input', 'tap', `${target.x}`, `${target.y}`);
}
