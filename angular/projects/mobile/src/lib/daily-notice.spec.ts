import { phone } from './fake-phone';
import { DailyNotice, NOTICE_DAYS, noticeTimes } from './daily-notice';

describe('DailyNotice', () => {
  const now = new Date(2026, 9, 28, 18, 0);
  const text = (d: Date) => `${d.getMonth() + 1}/${d.getDate()} ${d.getHours()}:${d.getMinutes()}`;

  it('starts today when the time is still ahead', () => {
    const times = noticeTimes(19 * 60 + 30, false, now);
    expect(times).toHaveLength(NOTICE_DAYS);
    expect(times.slice(0, 4).map(text)).toEqual(['10/28 19:30', '10/29 19:30', '10/30 19:30', '10/31 19:30']);
    expect(text(times[4])).toBe('11/1 19:30');
  });

  it('starts tomorrow when the time passed or the work is done', () => {
    expect(text(noticeTimes(17 * 60, false, now)[0])).toBe('10/29 17:0');
    expect(text(noticeTimes(19 * 60, true, now)[0])).toBe('10/29 19:0');
  });

  it('replaces the notices it planned before', async () => {
    const plan = { minute: 600, skipToday: false, title: 't', body: 'b' };
    await DailyNotice.plan(plan);
    await DailyNotice.plan({ ...plan, minute: 660 });
    expect(phone.notices).toHaveLength(NOTICE_DAYS);
    expect(phone.notices.every((n) => n.schedule.at.getHours() === 11)).toBe(true);
    await DailyNotice.stop();
    expect(phone.notices).toHaveLength(0);
  });

  it('knows whether the person allowed it', async () => {
    expect(await DailyNotice.allowed()).toBe(false);
    expect(await DailyNotice.ask()).toBe(true);
    expect(await DailyNotice.allowed()).toBe(true);
  });
});
