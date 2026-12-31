import { LocalNotifications } from '@capacitor/local-notifications';

/* ---------- One notice a day ---------- */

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
const DAILY_FIRST_ID = 71_000;
const dailyIds = Array.from({ length: NOTICE_DAYS }, (_, i) => ({ id: DAILY_FIRST_ID + i }));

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
        id: DAILY_FIRST_ID + i,
        title: plan.title,
        body: plan.body,
        schedule: { at, allowWhileIdle: true },
      })),
    });
  },

  async stop(): Promise<void> {
    await LocalNotifications.cancel({ notifications: dailyIds });
  },
};

/** The next times, by the calendar: a change of the clocks doesn't move them. */
export function noticeTimes(minute: number, skipToday: boolean, now: Date): Date[] {
  const on = (day: number) =>
    new Date(now.getFullYear(), now.getMonth(), now.getDate() + day, Math.floor(minute / 60), minute % 60);
  const first = skipToday || on(0) <= now ? 1 : 0;
  return dailyIds.map((_, i) => on(first + i));
}

/* ---------- Notices at chosen times ---------- */

export interface TimedNotice {
  at: Date;
  title: string;
  body: string;
  /** Given back when the person presses it: a page of the app, or anything the app knows. */
  link?: string;
  /** The plan's button stands on this one. */
  hasAction?: boolean;
}

export interface NoticePlan {
  /** The nearest are kept, up to `MOST_NOTICES`. Those whose time has passed are left out. */
  notices: TimedNotice[];
  /** What the phone's settings call them, in the reader's language. */
  name: string;
  /** A button beside pressing it, on the notices that ask for it. */
  action?: { id: string; title: string };
}

/** A phone refuses an app that keeps hundreds. The rest are planned the next time the app opens. */
export const MOST_NOTICES = 60;
const TIMED_FIRST_ID = 72_000;
const CHANNEL = 'timed';
const ACTIONS = 'timed';
const timedIds = Array.from({ length: MOST_NOTICES }, (_, i) => ({ id: TIMED_FIRST_ID + i }));

/** Pick the nearest notices that are still to come, in time order. Pure, so it can be tested. */
export function nearestNotices(notices: TimedNotice[], now: number): TimedNotice[] {
  return notices
    .filter((n) => n.at.getTime() > now)
    .sort((a, b) => a.at.getTime() - b.at.getTime())
    .slice(0, MOST_NOTICES);
}

/** Notices at chosen times, made by the phone itself: no server and no push keys. Planning again replaces all of them. */
export const Notices = {
  async plan(plan: NoticePlan): Promise<void> {
    const next = nearestNotices(plan.notices, Date.now());
    await Notices.stop();
    if (!next.length) return;
    // Shown over what the person is doing: these are about something that starts soon.
    await LocalNotifications.createChannel({ id: CHANNEL, name: plan.name, importance: 4 });
    if (plan.action) await LocalNotifications.registerActionTypes({ types: [{ id: ACTIONS, actions: [plan.action] }] });
    await LocalNotifications.schedule({
      notifications: next.map((n, i) => ({
        id: TIMED_FIRST_ID + i,
        title: n.title,
        body: n.body,
        channelId: CHANNEL,
        ...(plan.action && n.hasAction ? { actionTypeId: ACTIONS } : {}),
        extra: { link: n.link ?? null },
        isExactNotification: true,
        schedule: { at: n.at, allowWhileIdle: true },
      })),
    });
  },

  async stop(): Promise<void> {
    await LocalNotifications.cancel({ notifications: timedIds });
  },

  /** Runs when the person presses a notice, or its button: then `action` is its id. Returns a function that stops it. */
  async onOpen(run: (link: string | null, action: string | null) => void): Promise<() => void> {
    const handle = await LocalNotifications.addListener('localNotificationActionPerformed', ({ actionId, notification }) => {
      const { id, extra } = notification;
      if (id >= TIMED_FIRST_ID && id < TIMED_FIRST_ID + MOST_NOTICES) {
        run(extra?.link ?? null, actionId === 'tap' ? null : actionId);
      }
    });
    return () => void handle.remove();
  },

  /** Whether they come at the minute. Without it Android may hold one for some minutes to save the battery. */
  async exact(): Promise<boolean> {
    return (await LocalNotifications.checkExactNotificationSetting()).exact_alarm === 'granted';
  },

  /** Opens the phone's own page for it, and answers when the person is back. */
  async askExact(): Promise<boolean> {
    return (await LocalNotifications.changeExactNotificationSetting()).exact_alarm === 'granted';
  },
};
