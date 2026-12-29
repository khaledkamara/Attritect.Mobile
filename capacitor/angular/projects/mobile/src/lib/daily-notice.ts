import { LocalNotifications } from '@capacitor/local-notifications';

export interface DailyNoticePlan {
  /** Minute of the day, in the phone's own time. */
  minute: number;
  /** What it is for is already done today. */
  skipToday: boolean;
  title: string;
  body: string;
}

/** After this many days without opening the app, it goes quiet. */
export const NOTICE_DAYS = 14;
const FIRST_ID = 71_000;
const ids = Array.from({ length: NOTICE_DAYS }, (_, i) => ({ id: FIRST_ID + i }));

/** One notice a day, made by the phone itself: no server and no push keys. Plan again whenever something changes. */
export const DailyNotice = {
  async allowed(): Promise<boolean> {
    return (await LocalNotifications.checkPermissions()).display === 'granted';
  },

  /** Asks the person, the first time. */
  async ask(): Promise<boolean> {
    return (await LocalNotifications.requestPermissions()).display === 'granted';
  },

  async plan(plan: DailyNoticePlan): Promise<void> {
    await DailyNotice.stop();
    const times = noticeTimes(plan.minute, plan.skipToday, new Date());
    await LocalNotifications.schedule({
      notifications: times.map((at, i) => ({
        id: FIRST_ID + i,
        title: plan.title,
        body: plan.body,
        schedule: { at, allowWhileIdle: true },
      })),
    });
  },

  async stop(): Promise<void> {
    await LocalNotifications.cancel({ notifications: ids });
  },
};

/** The next times, by the calendar: a change of the clocks doesn't move them. */
export function noticeTimes(minute: number, skipToday: boolean, now: Date): Date[] {
  const on = (day: number) =>
    new Date(now.getFullYear(), now.getMonth(), now.getDate() + day, Math.floor(minute / 60), minute % 60);
  const first = skipToday || on(0) <= now ? 1 : 0;
  return ids.map((_, i) => on(first + i));
}
