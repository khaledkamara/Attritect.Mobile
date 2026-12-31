export interface MobileOptions {
  /** The address of the server, without a slash at the end: `https://app.example.com`. */
  server: string;
  /** The API's path. Only requests to it go to the server, with the session. Default `/api/`. */
  apiPath?: string;
  /** Pages where the back button leaves the app. The first one is where it goes when there is nothing to go back to. */
  homes: string[];
}

let current: MobileOptions | null = null;

/** Call it once in an app that runs in Capacitor, before anything else from this package. */
export function configureMobile(options: MobileOptions): void {
  current = { apiPath: '/api/', ...options };
}

/** The options given to {@link configureMobile}. Throws when it was never called. */
export function mobileOptions(): MobileOptions {
  if (!current) throw new Error('configureMobile() must be called before using the mobile kit.');
  return current;
}
