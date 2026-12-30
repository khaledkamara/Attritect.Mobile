import { LocalNotifications } from '@capacitor/local-notifications';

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
const FIRST_ID = 72_000;
const CHANNEL = 'timed';
const ACTIONS = 'timed';
const ids = Array.from({ length: MOST_NOTICES }, (_, i) => ({ id: FIRST_ID + i }));

/** Notices at chosen times, made by the phone itself: no server and no push keys. Planning again replaces all of them. */
export const Notices = {
  async plan(plan: NoticePlan): Promise<void> {
    const now = Date.now();
    const next = plan.notices
      .filter((n) => n.at.getTime() > now)
      .sort((a, b) => a.at.getTime() - b.at.getTime())
      .slice(0, MOST_NOTICES);
    await Notices.stop();
    if (!next.length) return;
    // Shown over what the person is doing: these are about something that starts soon.
    await LocalNotifications.createChannel({ id: CHANNEL, name: plan.name, importance: 4 });
    if (plan.action) await LocalNotifications.registerActionTypes({ types: [{ id: ACTIONS, actions: [plan.action] }] });
    await LocalNotifications.schedule({
      notifications: next.map((n, i) => ({
        id: FIRST_ID + i,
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
    await LocalNotifications.cancel({ notifications: ids });
  },

  /** Runs when the person presses a notice, or its button: then `action` is its id. */
  async onOpen(run: (link: string | null, action: string | null) => void): Promise<void> {
    await LocalNotifications.addListener('localNotificationActionPerformed', ({ actionId, notification }) => {
      const { id, extra } = notification;
      if (id >= FIRST_ID && id < FIRST_ID + MOST_NOTICES) run(extra?.link ?? null, actionId === 'tap' ? null : actionId);
    });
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
