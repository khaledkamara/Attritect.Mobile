import { describe, expect, it, vi } from 'vitest';

vi.mock('@capacitor/local-notifications', () => ({ LocalNotifications: {} }));

import { MOST_NOTICES, nearestNotices, noticeTimes, type TimedNotice } from './notices';

describe('noticeTimes', () => {
  it('starts today when the time is still to come', () => {
    const now = new Date(2026, 0, 10, 8, 0);
    const times = noticeTimes(9 * 60, false, now);
    expect(times[0]).toEqual(new Date(2026, 0, 10, 9, 0));
    expect(times[1]).toEqual(new Date(2026, 0, 11, 9, 0));
  });

  it('starts tomorrow when today has passed', () => {
    const now = new Date(2026, 0, 10, 10, 0);
    expect(noticeTimes(9 * 60, false, now)[0]).toEqual(new Date(2026, 0, 11, 9, 0));
  });

  it('skips today when asked', () => {
    const now = new Date(2026, 0, 10, 8, 0);
    expect(noticeTimes(9 * 60, true, now)[0]).toEqual(new Date(2026, 0, 11, 9, 0));
  });
});

describe('nearestNotices', () => {
  const at = (hour: number, title: string): TimedNotice => ({ at: new Date(2026, 0, 10, hour), title, body: '' });

  it('drops notices already in the past and sorts the rest', () => {
    const now = new Date(2026, 0, 10, 12).getTime();
    const kept = nearestNotices([at(15, 'later'), at(9, 'past'), at(13, 'soon')], now);
    expect(kept.map((n) => n.title)).toEqual(['soon', 'later']);
  });

  it('keeps no more than the phone allows', () => {
    const now = new Date(2026, 0, 1).getTime();
    const many = Array.from({ length: MOST_NOTICES + 10 }, (_, i) => ({ at: new Date(2026, 0, 2, 0, i), title: `n${i}`, body: '' }));
    expect(nearestNotices(many, now)).toHaveLength(MOST_NOTICES);
  });
});
