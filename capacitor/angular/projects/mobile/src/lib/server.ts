import { HttpInterceptorFn, HttpResponse } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { SecureStorage } from '@aparajita/capacitor-secure-storage';
import { from, switchMap, tap } from 'rxjs';
import { MOBILE_OPTIONS } from './options';

/** Tells the server that an app is asking, so it answers with a session to keep and never reads or writes cookies. */
export const APP_HEADER = 'X-Attritect-App';
/** The session in a response: a new one, or empty when it ended. */
export const SESSION_HEADER = 'X-Attritect-Session';
const KEY = 'attritect.session';

/** Keeps the signed-in session in the phone's Keystore or Keychain, not in the web page's storage. */
@Injectable({ providedIn: 'root' })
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

/** Sends the API's requests to the server with the session. Put it last, so the others see the short addresses. */
export const mobileServer: HttpInterceptorFn = (request, next) => {
  const { server, apiPath = '/api/' } = inject(MOBILE_OPTIONS);
  if (!request.url.startsWith(apiPath)) return next(request);
  const session = inject(DeviceSession);
  return from(session.read()).pipe(
    switchMap((token) => {
      const headers = { [APP_HEADER]: '1', ...(token ? { Authorization: `Bearer ${token}` } : {}) };
      return next(request.clone({ url: server + request.url, setHeaders: headers }));
    }),
    tap({
      next: (e) => (e instanceof HttpResponse ? note(e.headers.get(SESSION_HEADER)) : undefined),
      error: (e) => note(e?.headers?.get(SESSION_HEADER) ?? null),
    }),
  );

  function note(changed: string | null) {
    if (changed !== null) void session.keep(changed);
  }
};
