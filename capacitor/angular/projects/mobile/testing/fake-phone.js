// Stands in for the native side of Capacitor, so an app's phone build can be tested in an ordinary browser or in jsdom.
// Load it before the app: page.addInitScript({ path: '…/testing/fake-phone.js' }).
(() => {
  const plugins = {
    App: ['minimizeApp', 'exitApp'],
    Clipboard: ['write'],
    Filesystem: ['writeFile'],
    LocalNotifications: ['checkPermissions', 'requestPermissions', 'schedule', 'cancel', 'createChannel', 'registerActionTypes', 'checkExactNotificationSetting', 'changeExactNotificationSetting'],
    SecureStorage: ['internalGetItem', 'internalSetItem', 'internalRemoveItem'],
    Share: ['share'],
    SystemBars: ['setStyle'],
    Voice: ['isAvailable', 'start', 'hear', 'stop'],
  };
  const listeners = {};
  const kept = (key) => 'fake-phone.' + key;
  const answers = {
    'Filesystem.writeFile': (o) => ({ uri: 'file:///cache/' + o.path }),
    'LocalNotifications.checkPermissions': () => ({ display: phone.permission }),
    'LocalNotifications.requestPermissions': () => ({ display: (phone.permission = phone.willAllow ? 'granted' : 'denied') }),
    'LocalNotifications.schedule': (o) => (phone.notices.push(...o.notifications), { notifications: [] }),
    'LocalNotifications.cancel': (o) => { const gone = new Set(o.notifications.map((n) => n.id)); phone.notices = phone.notices.filter((n) => !gone.has(n.id)); },
    'LocalNotifications.checkExactNotificationSetting': () => ({ exact_alarm: phone.exact }),
    'LocalNotifications.changeExactNotificationSetting': () => ({ exact_alarm: (phone.exact = phone.willAllow ? 'granted' : 'denied') }),
    'SecureStorage.internalGetItem': (o) => ({ data: localStorage.getItem(kept(o.prefixedKey)) }),
    'SecureStorage.internalSetItem': (o) => localStorage.setItem(kept(o.prefixedKey), o.data),
    'SecureStorage.internalRemoveItem': (o) => (localStorage.removeItem(kept(o.prefixedKey)), { success: true }),
  };
  const rejected = (code) => { throw Object.assign(new Error(code), { code }); };
  Object.assign(answers, {
    'Voice.isAvailable': () => ({ value: phone.canListen }),
    'Voice.start': () => { if (!phone.willAllow) rejected('DENIED'); phone.listeningSince = performance.now(); },
    'Voice.hear': (o) => {
      if (phone.listeningSince === null) rejected('STOPPED');
      const now = Math.round((performance.now() - phone.listeningSince) * 16);
      return { text: now - o.from < 9600 ? null : phone.hears(now, o.from), now, took: 1 };
    },
    'Voice.stop': () => { phone.listeningSince = null; },
  });
  const phone = {
    /** Whether the app brought a voice model, and what it hears: a function of now and from, in samples. */
    canListen: false,
    hears: () => '',
    listeningSince: null,
    /** Every call that reached the phone, as [Plugin.method, options]. */
    calls: [],
    notices: [],
    permission: 'prompt',
    /** Whether notices may come at the exact minute. */
    exact: 'denied',
    willAllow: true,
    /** Makes a method fail: phone.failures['Share.share'] = 'Share canceled'. */
    failures: {},
    called: (name) => phone.calls.filter((c) => c[0] === name).map((c) => c[1]),
    fire: (plugin, event, data) => (listeners[`${plugin}.${event}`] ?? []).forEach((run) => run(data)),
  };
  globalThis.fakePhone = phone;
  globalThis.androidBridge = {};
  globalThis.Capacitor = {
    PluginHeaders: Object.entries(plugins).map(([name, methods]) => ({
      name,
      methods: [...methods.map((m) => ({ name: m, rtype: 'promise' })), { name: 'addListener', rtype: 'callback' }, { name: 'removeListener', rtype: 'promise' }],
    })),
    nativePromise: async (plugin, method, options) => {
      const name = `${plugin}.${method}`;
      phone.calls.push([name, options]);
      if (phone.failures[name]) throw new Error(phone.failures[name]);
      return answers[name]?.(options) ?? {};
    },
    nativeCallback: async (plugin, method, options, run) => {
      (listeners[`${plugin}.${options.eventName}`] ??= []).push(run);
      return '1';
    },
  };
})();
