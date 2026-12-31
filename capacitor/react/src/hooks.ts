import { useEffect } from 'react';
import { useLocation, useNavigate, useNavigationType } from 'react-router';
import { App } from '@capacitor/app';
import { mobileOptions } from './options';
import { startBackButton } from './back-button';

/**
 * Turns on the back button for the React Router app. Call it once, near the top of the app, in the phone build only.
 * The homes come from {@link configureMobile}.
 */
export function useMobileBackButton(): void {
  const navigate = useNavigate();
  const location = useLocation();
  const navigationType = useNavigationType();
  const { homes } = mobileOptions();

  useEffect(() => {
    let stop: (() => void) | undefined;
    void startBackButton({
      homes,
      path: () => window.location.pathname + window.location.search + window.location.hash,
      // A pop means a page was left in this session, so going back is possible.
      canGoBack: () => navigationType === 'POP' || window.history.state?.idx > 0,
      goBack: () => window.history.back(),
      navigate: (to, options) => void navigate(to, options),
      minimize: () => App.minimizeApp(),
    }).then((remove) => (stop = remove));
    return () => stop?.();
    // The listener reads the current location through window.location, so it needs no dependency on it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [location.key]);
}

/** Runs `run` when the person leaves the app and when they come back to it. Returns a function that stops it. */
export function useAppSwitch(run: (isActive: boolean) => void): void {
  useEffect(() => {
    let remove: (() => void) | undefined;
    void App.addListener('appStateChange', ({ isActive }) => run(isActive)).then((handle) => (remove = () => void handle.remove()));
    return () => remove?.();
    // `run` is read when the app changes state, so the listener stays the same.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
}
