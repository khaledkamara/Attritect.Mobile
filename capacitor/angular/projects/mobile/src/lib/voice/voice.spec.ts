import { canListen, phoneVoice } from '../phone-voice';
import { phone } from '../fake-phone';
import { beginsLike, follow, mayBeUnfinished, plain, withoutOpening } from './follow';
import { LiveReading } from './live-reading';

const text = 'قل هو الله احد الله الصمد لم يلد ولم يولد'.split(' ');
const split = (s: string) => s.split(' ').filter(Boolean);
const opening = 'أعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم';

// The same cases as the server had, in the search project.
it.each([
  [0, 'قل هو', 2, ''],
  [0, 'هو الله', 0, 'هو الله'], // the first word was passed over
  [2, 'قل هو الله احد', 4, ''], // the sound still holds words from before
  [3, 'قل هو الله الصمد', 3, 'الله الصمد'], // a word was passed over
  [3, 'هو الله واحد احد', 4, ''], // wrong, then right
  [4, 'الله احد', 4, ''], // the word before is not the next one
  [4, 'الله احد الله', 5, ''],
  [6, 'الصمد لم يكن', 7, 'يكن'],
  [4, 'الله احد لم يلد ولم يولد', 4, 'لم يلد ولم يولد'], // a line was passed over
  [4, 'الله احد لم يلد ولم يولد الله الصمد', 6, ''], // then said
  [4, 'كلوا باحد', 4, ''], // a cut-off piece, then the word before
  [3, 'هو الله احد الله احد', 4, ''], // said or heard twice
  [5, '', 5, ''],
])('from word %i, hearing "%s" reaches word %i', (next, heard, reached, instead) => {
  expect(follow(text, next, split(heard))).toEqual({ next: reached, instead: split(instead) });
});

it.each([
  ['بسم الله الرحمن الرحيم قل هو', 'قل هو'],
  ['اعوذ بالله من الشيطان الرجيم بسم الله', ''],
  ['الرحمن الرحيم قل', 'قل'],
  ['الرحمن علم القران', 'الرحمن علم القران'],
  ['الله لا اله الا هو', 'الله لا اله الا هو'],
])('leaves out what is said before starting: %s', (heard, left) => expect(withoutOpening(split(heard), split(plain(opening)))).toEqual(split(left)));

it.each([[5, 'الصبر', true], [4, 'احمد', true], [4, 'لم', false], [5, 'العليم لم', false], [5, '', false]])(
  'after word %i, "%s" may be unfinished: %s', (next, instead, is) => expect(mayBeUnfinished(text, next, split(instead))).toBe(is));

it.each([[5, 'الصمر', true], [5, 'الصم', true], [5, 'الصمر لم', false], [5, 'العليم', false], [6, 'لن', false], [6, 'لم', true]])(
  'after word %i, "%s" begins like the next: %s', (next, instead, is) => expect(beginsLike(text, next, split(instead))).toBe(is));

it('takes marks and hamzas away', () => expect(plain('إِلَهِ ٱلنَّاسِ ۝ رَحْمَةً')).toBe('اله الناس رحمه'));

describe('LiveReading', () => {
  afterEach(() => { phone.willAllow = true; phone.hears = () => ''; });
  /** Hears each text from a moment on, in seconds. */
  const say = (...parts: [number, string][]) => (phone.hears = now => parts.filter(p => p[0] * 16000 <= now).at(-1)?.[1] ?? '');
  const until = async (is: () => boolean) => { for (let i = 0; i < 400 && !is(); i++) await new Promise(ok => setTimeout(ok, 10)); expect(is()).toBe(true); };
  const reading = () => Object.assign(new LiveReading(phoneVoice), { every: 20 });

  it('writes what is heard, flashes at a wrong word, and finishes', async () => {
    say([0, 'بسم الله قل هو'], [0.8, 'قل هو الله كبير جدا'], [1.6, 'الله احد']);
    const r = reading();
    void r.start(['قل', 'هو', 'الله', '', 'أحد'], opening);
    await until(() => r.written() === 2);
    await until(() => r.wrong());
    expect(r.written()).toBe(4);
    await until(() => r.state() === 'finished');
    expect([...r.missed()]).toEqual([[4, { heard: 'كبير' }]]);
    expect([r.written(), r.wrong(), phone.called('Voice.stop').length > 0]).toEqual([5, false, true]);
  });

  it('writes a word that stands for two only when both were said, and helps', async () => {
    say([0, 'يا']);
    const r = reading();
    void r.start(['يا أيها', 'الناس']);
    await until(() => r.took() > 0);
    expect(r.written()).toBe(0);
    r.help();
    expect([r.written(), [...r.missed()]]).toEqual([1, [[0, { heard: null }]]]);
    r.help();
    expect(r.state()).toBe('finished');
  });

  it.each([['الرحمن الرحيم', 'الرحمن الرحيم'], ['الرحمن', 'الرحمن'], ['بسم الله الرحمن الرحيم', 'اعوذ بالله من الشيطان الرجيم بسم الله الرحمن الرحيم']])('can start with words of the opening: %s', async (words, heard) => {
    say([0, heard]);
    const r = reading();
    void r.start(split(words), opening);
    await until(() => r.state() === 'finished');
    expect(r.missed().size).toBe(0);
  });

  it('says why it cannot listen, and stops with the app', async () => {
    phone.willAllow = false;
    const r = reading();
    await r.start(['قل']);
    expect([r.state(), r.trouble()]).toEqual(['idle', 'denied']);
    phone.willAllow = true;
    const run = r.start(['قل']);
    await until(() => r.state() === 'on');
    await phoneVoice.stop(); // as the phone does when the app goes to the back
    await run;
    expect([r.state(), r.trouble()]).toEqual(['idle', 'stopped']);
  });

  it('is there only with a model', async () => {
    expect(await canListen()).toBe(false);
    phone.canListen = true;
    expect(await canListen()).toBe(true);
    phone.canListen = false;
  });
});
