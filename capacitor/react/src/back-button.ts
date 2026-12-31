import { App } from '@capacitor/app';

export interface BackButtonDeps {
  /** Pages where the back button leaves the app. */
  homes: string[];
  /** The path the app is on now, such as `/shop?x=1`. */
  path: () => string;
  /** Whether there is a page to go back to. */
  canGoBack: () => boolean;
  goBack: () => void;
  navigate: (to: string, options: { replace: boolean }) => void;
  minimize?: () => Promise<void> | void;
}

/**
 * What the back button does, in order: closes an open dialog, leaves the app from a home page, goes back, and
 * otherwise goes to the first home page. A form with something typed in it may refuse to close, as Escape does.
 */
export function pressBack(deps: BackButtonDeps): void {
  const open = [...document.querySelectorAll<HTMLDialogElement>('dialog[open]')].at(-1);
  if (open) {
    if (open.dispatchEvent(new Event('cancel', { cancelable: true }))) {
      // Older WebViews have no dialog.close(): taking the attribute away closes it too.
      if (typeof open.close === 'function') open.close();
      else open.removeAttribute('open');
    }
    return;
  }
  if (deps.homes.includes(deps.path().split(/[?#]/)[0])) {
    void (deps.minimize ?? App.minimizeApp)();
    return;
  }
  if (deps.canGoBack()) {
    deps.goBack();
    return;
  }
  deps.navigate(deps.homes[0], { replace: true });
}

/** Listens to Android's back button. Returns a function that stops listening. */
export async function startBackButton(deps: BackButtonDeps): Promise<() => void> {
  const handle = await App.addListener('backButton', () => pressBack(deps));
  return () => void handle.remove();
}
