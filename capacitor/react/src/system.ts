import { App } from '@capacitor/app';
import { SystemBars, SystemBarsStyle } from '@capacitor/core';

/** The clock and the icons at the edges of the screen: light ones over a dark page, dark ones over a light page. */
export const overDarkPage = async (isDark: boolean): Promise<void> => {
  await SystemBars.setStyle({ style: isDark ? SystemBarsStyle.Dark : SystemBarsStyle.Light });
};

/** Runs when the person leaves the app and when they come back to it. Returns a function that stops it. */
export async function onAppSwitch(run: (isActive: boolean) => void): Promise<() => void> {
  const handle = await App.addListener('appStateChange', ({ isActive }) => run(isActive));
  return () => void handle.remove();
}
