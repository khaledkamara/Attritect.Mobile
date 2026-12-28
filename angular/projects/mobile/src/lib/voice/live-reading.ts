import { computed, signal } from '@angular/core';
import { beginsLike, follow, mayBeUnfinished, withoutOpening, wordsOf } from './follow';

/** What turns speech into words. In a phone app it is <code>phoneVoice</code>; positions are samples, 16,000 a second. */
export interface VoiceListener {
  start(): Promise<void>;
  hear(options: { from: number }): Promise<{ text: string | null; now: number; took: number }>;
  stop(): Promise<void>;
}

/** denied: the microphone wasn't allowed. busy: another app has it. stopped: the app went to the back. */
export type VoiceTrouble = 'denied' | 'busy' | 'stopped' | 'failed';

const RATE = 16000;

/**
 * Someone says a known text from memory, and each word is written when it is heard, and only then. A word said wrong makes
 * <code>wrong</code> true for a moment, and has to be said again, or asked for with <code>help</code>.
 */
export class LiveReading {
  /** Milliseconds from one listening to the next. When the answer takes longer, the next one starts as soon as it is here. */
  every = 250;
  private readonly words = signal<{ plain: string[]; ends: number[] }>({ plain: [], ends: [] });
  private readonly next = signal(0);
  readonly state = signal<'idle' | 'starting' | 'on' | 'finished'>('idle');
  readonly trouble = signal<VoiceTrouble | null>(null);
  /** How many of the given words are written; also the number of the word to say now. */
  readonly written = computed(() => {
    const { ends } = this.words(), at = ends.findIndex(end => end > this.next());
    return at < 0 ? ends.length : at;
  });
  readonly wrong = signal(false);
  /** The words that were said wrong at first, with what was heard, and those that were written by help. */
  readonly missed = signal<ReadonlyMap<number, { heard: string | null }>>(new Map());
  /** How long the phone took for the last answer, in milliseconds. */
  readonly took = signal(0);

  /** Changes with every start and stop, so a late answer never touches a new reading. */
  private round = 0;
  /** Where in the sound to listen from, and where the last word was accepted. */
  private hearFrom = 0;
  private accepted = 0;
  /** The end of the last sound that was listened to, and when that was. */
  private now = 0;
  private nowAt = 0;
  private before = '';
  private wrongFrom = 0;
  private flashed = '';
  private flash?: ReturnType<typeof setTimeout>;

  constructor(private readonly voice: VoiceListener) {}

  /**
   * @param words Each written word as it is said, in ordinary spelling: it may stand for two said words, or for none ('').
   * @param opening Words that people may say before they start.
   */
  async start(words: readonly string[], opening = ''): Promise<void> {
    const round = ++this.round, plain: string[] = [], ends: number[] = [];
    for (const word of words) { plain.push(...wordsOf(word)); ends.push(plain.length); }
    this.words.set({ plain, ends });
    this.next.set(0);
    this.missed.set(new Map());
    this.wrong.set(false);
    this.trouble.set(null);
    [this.hearFrom, this.accepted, this.now, this.before, this.flashed] = [0, 0, 0, '', ''];
    this.state.set('starting');
    try {
      await this.voice.start();
      if (round !== this.round) { if (this.state() === 'idle') await this.voice.stop(); return; }
      this.state.set('on');
      await this.listen(round, wordsOf(opening));
    } catch (e) {
      if (round !== this.round) return;
      this.stop();
      const code = String((e as { code?: string })?.code ?? '').toLowerCase();
      this.trouble.set(code === 'denied' || code === 'busy' || code === 'stopped' ? code : 'failed');
    }
  }

  private async listen(round: number, opening: string[]): Promise<void> {
    const { plain } = this.words();
    // When the text itself starts with words of the opening, only what comes before them is left out.
    const own = opening.findIndex((w, i) => w === plain[0] && opening[i + 1] === plain[1]);
    if (own >= 0) opening = opening.slice(0, own);
    let last = performance.now();
    while (round === this.round) {
      await new Promise(ok => setTimeout(ok, Math.max(10, this.every - (performance.now() - last))));
      last = performance.now();
      if (round !== this.round) return;
      const next = this.next();
      const asked = performance.now();
      const heard = await this.voice.hear({ from: this.hearFrom });
      if (round !== this.round) return;
      [this.now, this.nowAt] = [heard.now, asked];
      // Help may have written the word while the answer was on its way.
      if (heard.text === null || next !== this.next()) continue;
      this.took.set(heard.took);
      const said = wordsOf(heard.text);
      const r = follow(plain, next, next === 0 ? withoutOpening(said, opening, plain[0]) : said);
      if (r.next > next) { this.accept(r.next, heard.now); continue; }
      const instead = r.instead[0] ?? '';
      if (instead !== this.before) [this.before, this.wrongFrom] = [instead, heard.now];
      // At first it may be a word still being said. A piece that looks like the right word gets longer.
      // So does a second flash for the same word: the wrong words are still in the sound, and may be heard a little differently.
      const patience = beginsLike(plain, next, r.instead) ? 3 : this.flashed || mayBeUnfinished(plain, next, r.instead) ? 1.5 : 0.5;
      if (instead && instead !== this.flashed && heard.now - this.wrongFrom >= RATE * patience) this.warn(instead);
    }
  }

  private accept(next: number, now: number): void {
    // A second and a half from before the last accepted word stays, so a cut-off word is not taken for a mistake. After a mistake, the wrong words are left behind.
    this.hearFrom = Math.max(0, (this.flashed ? now : this.accepted) - 1.5 * RATE);
    this.accepted = now;
    this.before = this.flashed = '';
    this.wrong.set(false);
    this.next.set(next);
    this.finishAtTheEnd();
  }

  private warn(instead: string): void {
    this.flashed = instead;
    const at = this.written();
    if (!this.missed().has(at)) this.missed.update(all => new Map(all).set(at, { heard: instead }));
    this.wrong.set(true);
    clearTimeout(this.flash);
    this.flash = setTimeout(() => this.wrong.set(false), 700);
  }

  /** Writes the next word. */
  help(): void {
    const at = this.written(), end = this.words().ends[at];
    if (this.state() !== 'on' || end === undefined) return;
    this.missed.update(all => new Map(all).set(at, { heard: null }));
    this.before = this.flashed = '';
    // What was said before the help no longer counts.
    this.accepted = this.hearFrom = this.now ? Math.round(this.now + ((performance.now() - this.nowAt) / 1000) * RATE) : 0;
    this.wrong.set(false);
    this.next.set(end);
    this.finishAtTheEnd();
  }

  private finishAtTheEnd(): void {
    if (this.next() < this.words().plain.length) return;
    this.stop();
    this.state.set('finished');
  }

  stop(): void {
    const wasOn = this.state() === 'on';
    this.round++;
    clearTimeout(this.flash);
    this.wrong.set(false);
    this.state.set('idle');
    if (wasOn) void this.voice.stop().catch(() => {});
  }
}
