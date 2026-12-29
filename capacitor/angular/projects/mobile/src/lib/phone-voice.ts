import { Capacitor, registerPlugin } from '@capacitor/core';
import type { VoiceListener } from './voice';

const Voice = registerPlugin<VoiceListener & { isAvailable(): Promise<{ value: boolean }> }>('Voice');

/** Speech to words on the phone itself, by the plugin <code>@attritect/pro-mobile-voice</code>. The sound never leaves the phone. */
export const phoneVoice: VoiceListener = { start: () => Voice.start(), hear: o => Voice.hear(o), stop: () => Voice.stop() };

/** False without the plugin or its model, and on a phone whose processor it doesn't support. */
export async function canListen(): Promise<boolean> {
  try { return Capacitor.isPluginAvailable('Voice') && (await Voice.isAvailable()).value; } catch { return false; }
}
