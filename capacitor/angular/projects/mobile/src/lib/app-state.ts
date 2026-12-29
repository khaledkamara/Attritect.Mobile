import { App } from '@capacitor/app';

/** Runs when the person leaves the app and when they come back to it. */
export async function onAppSwitch(run: (isActive: boolean) => void): Promise<void> {
  await App.addListener('appStateChange', ({ isActive }) => run(isActive));
}
