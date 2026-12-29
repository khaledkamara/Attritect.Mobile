import {
  EnvironmentProviders,
  InjectionToken,
  inject,
  makeEnvironmentProviders,
  provideAppInitializer,
} from '@angular/core';
import { BackButton } from './back-button';

export interface MobileOptions {
  /** The address of the server, without a slash at the end: `https://app.example.com`. */
  server: string;
  /** The API's path. Only requests to it go to the server, with the session. Default `/api/`. */
  apiPath?: string;
  /** Pages where the back button leaves the app. The first one is where it goes when there is nothing to go back to. */
  homes: string[];
}

export const MOBILE_OPTIONS = new InjectionToken<MobileOptions>('MOBILE_OPTIONS');

/** Call it once in an app that runs in Capacitor, and add {@link mobileServer} as the last HTTP interceptor. */
export function provideMobile(options: MobileOptions): EnvironmentProviders {
  return makeEnvironmentProviders([
    { provide: MOBILE_OPTIONS, useValue: options },
    provideAppInitializer(() => void inject(BackButton).start()),
  ]);
}
