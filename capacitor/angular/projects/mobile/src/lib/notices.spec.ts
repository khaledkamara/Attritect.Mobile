import { phone } from './fake-phone';
import { MOST_NOTICES, Notices } from './notices';

describe('Notices', () => {
  const soon = (minutes: number) => new Date(Date.now() + minutes * 60_000);
  const notice = (minutes: number, link?: string) => ({ at: soon(minutes), title: `${minutes}`, body: 'b', ...(link ? { link } : {}) });
  const shown = () => phone.notices as unknown as { id: number; title: string; actionTypeId?: string; isExactNotification: boolean; extra: { link: string | null } }[];

  it('keeps the nearest that are still ahead, in order', async () => {
    await Notices.plan({ name: 'n', notices: [notice(90), notice(-5), notice(30, '/a')] });
    expect(shown().map((n) => n.title)).toEqual(['30', '90']);
    expect(shown().map((n) => n.extra.link)).toEqual(['/a', null]);
    expect(shown().every((n) => n.isExactNotification)).toBe(true);
    await Notices.plan({ name: 'n', notices: Array.from({ length: 200 }, (_, i) => notice(i + 1)) });
    expect(shown()).toHaveLength(MOST_NOTICES);
  });

  it('replaces what it planned, and an empty plan leaves none', async () => {
    await Notices.plan({ name: 'n', notices: [notice(10)] });
    await Notices.plan({ name: 'n', notices: [{ ...notice(20), hasAction: true }, notice(30)], action: { id: 'skip', title: 'Not today' } });
    expect(shown().map((n) => [n.title, n.actionTypeId])).toEqual([['20', 'timed'], ['30', undefined]]);
    await Notices.plan({ name: 'n', notices: [] });
    expect(phone.notices).toHaveLength(0);
  });

  it('says which notice was pressed, and leaves the others alone', async () => {
    const seen: unknown[] = [];
    await Notices.onOpen((link, action) => seen.push([link, action]));
    const press = (id: number, actionId: string, link: string) => phone.fire('LocalNotifications', 'localNotificationActionPerformed', { actionId, notification: { id, extra: { link } } });
    press(72_003, 'tap', '/a');
    press(72_004, 'skip', '/b');
    press(71_001, 'tap', '/daily');
    expect(seen).toEqual([['/a', null], ['/b', 'skip']]);
  });

  it('knows whether the phone allows the exact minute', async () => {
    expect(await Notices.exact()).toBe(false);
    expect(await Notices.askExact()).toBe(true);
    expect(await Notices.exact()).toBe(true);
  });
});
