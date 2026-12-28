/** Positions are counted in samples since the start, 16,000 a second. */
export interface Heard {
  /** What was said; null when there is too little sound yet to listen to. */
  text: string | null;
  /** Up to where the sound was listened to. */
  now: number;
  /** How long the phone took, in milliseconds. */
  took: number;
}

export interface VoicePlugin {
  /** Whether this phone can listen, and the app brought a model. */
  isAvailable(): Promise<{ value: boolean }>;
  /** Asks for the microphone, loads the model and starts listening. Rejects with the code DENIED, BUSY or FAILED. */
  start(): Promise<void>;
  /** The words between a position and now: at most the last 8 seconds. */
  hear(options: { from: number }): Promise<Heard>;
  /** Lets the microphone go. The sound is gone; the model stays for a minute, for the next time. */
  stop(): Promise<void>;
}

export declare const Voice: VoicePlugin;
