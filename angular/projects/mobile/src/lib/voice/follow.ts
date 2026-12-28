/** Without marks and hamzas, in one spelling for each letter, with one space between words. The same rules as Attritect.IslamicSearch. */
export const plain = (text: string): string =>
  text.normalize('NFC').replace(/[\p{M}\u0640\u06d6-\u06ed]/gu, '').replace(/[أإآٱ]/g, 'ا').replace(/[ىی]/g, 'ي').replace(/ک/g, 'ك').replace(/ة/g, 'ه')
    .replace(/ؤ/g, 'و').replace(/ئ/g, 'ي').replace(/[^\p{L}\p{N}]+/gu, ' ').trim().toLowerCase();

export const wordsOf = (text: string): string[] => plain(text).split(' ').filter(Boolean);

/** Long vowels are written differently in the mushaf and in ordinary spelling, so they alone are not a mistake. */
function same(a: string, b: string): boolean {
  if (a === b) return true;
  const bare = a.replaceAll('ا', '');
  return bare.length > 1 && bare === b.replaceAll('ا', '');
}

/**
 * Follows someone who says a known text, word by word. <code>next</code> is the first word not yet said; it moves on only over words that
 * were heard, one after the other. <code>instead</code> holds what was heard in place of the next word.
 */
export function follow(expected: readonly string[], next: number, said: readonly string[]): { next: number; instead: string[] } {
  if (!said.length || next >= expected.length) return { next, instead: [] };
  // The sound may still hold a few words from before, and cannot hold many new ones.
  const first = Math.max(0, next - 12), last = Math.min(expected.length, next + 12), n = last - first, m = said.length;
  const score = Array.from({ length: n + 1 }, () => new Float64Array(m + 1));
  // Words from before may be missing from the sound; a new word may not be passed over cheaply.
  const skip = (i: number) => (first + i - 1 < next ? 0.05 : 0.6);
  for (let j = 1; j <= m; j++) score[0][j] = -0.2 * j;
  for (let i = 1; i <= n; i++)
    for (let j = 1; j <= m; j++)
      score[i][j] = Math.max(score[i - 1][j - 1] + (same(expected[first + i - 1], said[j - 1]) ? 1 : -1), score[i - 1][j] - skip(i), score[i][j - 1] - 0.2);
  let end = 0;
  for (let i = 1; i <= n; i++) if (score[i][m] > score[end][m]) end = i;
  const match = new Array<number>(n).fill(-1);
  const near = (a: number, b: number) => Math.abs(a - b) < 1e-6;
  for (let i = end, j = m; i > 0 && j > 0; ) {
    if (same(expected[first + i - 1], said[j - 1]) && near(score[i][j], score[i - 1][j - 1] + 1)) match[--i] = --j;
    else if (near(score[i][j], score[i][j - 1] - 0.2)) j--;
    else if (near(score[i][j], score[i - 1][j] - skip(i))) i--;
    else { i--; j--; }
  }
  const start = next;
  while (next < last && match[next - first] >= 0) next++;
  let after = Math.max(-1, ...match.slice(0, next - first)) + 1;
  // After a mistake, the right word may come later in the same sound.
  for (let i = after; i < m && next < expected.length; i++)
    if (same(expected[next], said[i])) {
      while (i < m && next < expected.length && same(expected[next], said[i])) { next++; i++; }
      after = i;
      break;
    }
  // "a b a b" is the same words said or heard twice, not the start of "a c".
  if (next > start && after < m)
    for (let k = first + 1; k < next; k++)
      if (same(expected[k - 1], expected[next - 1]) && same(expected[k], said[after])) { next--; after--; break; }
  // When the last thing heard is still the word before, with a badly heard piece in front of it, nothing new was said.
  if (next > 0 && expected[next - 1].length > 2 && said[m - 1].endsWith(expected[next - 1])) return { next, instead: [] };
  return { next, instead: said.slice(after) };
}

/**
 * True when what was heard may only be a badly heard piece of the word being said, or of the one just said, which many people stretch.
 * It should be heard for longer before it counts as a mistake.
 */
export const mayBeUnfinished = (expected: readonly string[], next: number, instead: readonly string[]): boolean =>
  instead.length === 1 && (expected[next]?.[0] === instead[0][0] || expected[next - 1]?.[0] === instead[0][0]);

/** True when the last thing heard begins like the next word: its end is often stretched, and heard wrongly until it is over. */
export function beginsLike(expected: readonly string[], next: number, instead: readonly string[]): boolean {
  const word = expected[next] ?? '', heard = instead.length === 1 ? instead[0] : '';
  let n = 0;
  while (n < heard.length && heard[n] === word[n]) n++;
  return n >= 2 && n * 2 >= word.length;
}

/** Leaves out the words people say before they start. The sound may begin in the middle of them. One word alone may be the text's own first word. */
export function withoutOpening(said: readonly string[], opening: readonly string[], first = ''): readonly string[] {
  let most = 0;
  for (let o = 0; o < opening.length; o++) {
    let n = 0;
    while (n < said.length && o + n < opening.length && said[n] === opening[o + n]) n++;
    if (n > most) most = n;
  }
  return said.slice(most >= 2 || (said.length === 1 && most === 1 && said[0] !== first) ? most : 0);
}
