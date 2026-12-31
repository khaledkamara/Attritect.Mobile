import { SecureStorage } from '@aparajita/capacitor-secure-storage';
import { mobileOptions } from './options';

/** Tells the server that an app is asking, so it answers with a session to keep and never reads or writes cookies. */
export const APP_HEADER = 'X-Attritect-App';
/** The session in a response: a new one, or empty when it ended. */
export const SESSION_HEADER = 'X-Attritect-Session';
const KEY = 'attritect.session';

/** Keeps the signed-in session in the phone's Keystore or Keychain, not in the web page's storage. */
export class DeviceSession {
  private known: Promise<string | null> | null = null;

  /** Null when nobody is signed in, or when the phone can't open what it kept: the person signs in again. */
  read(): Promise<string | null> {
    return (this.known ??= SecureStorage.getItem(KEY).catch(() => null));
  }

  async keep(session: string): Promise<void> {
    this.known = Promise.resolve(session || null);
    try {
      await (session ? SecureStorage.setItem(KEY, session) : SecureStorage.removeItem(KEY));
    } catch {
      /* It works until the app closes. */
    }
  }
}

export const deviceSession = new DeviceSession();

/**
 * A `fetch` that sends the API's requests to the server with the session. Use it in place of `fetch` for API calls
 * in the phone build only. Other addresses go straight through.
 */
export function mobileFetch(input: string | URL, init: RequestInit = {}): Promise<Response> {
  const { server, apiPath = '/api/' } = mobileOptions();
  const url = typeof input === 'string' ? input : input.toString();
  if (!url.startsWith(apiPath)) return fetch(input, init);

  return deviceSession.read().then(async (token) => {
    const headers = new Headers(init.headers);
    headers.set(APP_HEADER, '1');
    if (token) headers.set('Authorization', `Bearer ${token}`);

    const response = await fetch(server + url, { ...init, headers });
    const changed = response.headers.get(SESSION_HEADER);
    if (changed !== null) void deviceSession.keep(changed);
    return response;
  });
}
