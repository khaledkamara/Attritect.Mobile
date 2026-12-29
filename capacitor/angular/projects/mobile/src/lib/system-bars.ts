import { SystemBars, SystemBarsStyle } from '@capacitor/core';

/** The clock and the icons at the edges of the screen: light ones over a dark page, dark ones over a light page. */
export const overDarkPage = async (isDark: boolean): Promise<void> => {
  await SystemBars.setStyle({ style: isDark ? SystemBarsStyle.Dark : SystemBarsStyle.Light });
};
