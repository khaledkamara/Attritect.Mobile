interface FakePhone {
  calls: [string, unknown][];
  notices: { id: number; schedule: { at: Date } }[];
  permission: string;
  willAllow: boolean;
  canListen: boolean;
  hears: (now: number, from: number) => string;
  failures: Record<string, string>;
  called(name: string): Record<string, unknown>[];
  fire(plugin: string, event: string, data: unknown): void;
}

/** For the tests. The test setup puts it in place before the plugins load. */
export const phone = (globalThis as unknown as { fakePhone: FakePhone }).fakePhone;
