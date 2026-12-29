# @attritect/pro-mobile-voice

A Capacitor plugin that turns speech into words on the phone itself, with [whisper.cpp](https://github.com/ggml-org/whisper.cpp) and a
model that the app brings. No server, no connection, and the sound never leaves the native code.

Android only for now, on 64-bit ARM phones. Elsewhere `canListen()` says no, and the app keeps its other way.

## Use it

1. Add the package beside `@attritect/pro-mobile-angular`, and run `cap sync`.
2. Put a model at `android/app/src/main/assets/voice/model.bin` (any whisper.cpp model). For the Quran: `model/get-quran-model.sh`.
   Add `androidResources { noCompress += "bin" }` to the app's `build.gradle`.
3. In `capacitor.config.json`, `plugins.Voice` may set `model` (a path in the assets) and `language` (`ar` when not said).

```ts
import { canListen, phoneVoice } from '@attritect/pro-mobile-angular';
import { LiveReading } from '@attritect/pro-mobile-angular/voice';

const reading = new LiveReading(phoneVoice);
await reading.start(words, opening);     // signals: state, written, wrong, missed, trouble
```

`LiveReading` follows someone who says a known text: it writes a word only when it was heard in its place, and marks the ones said wrong.

## The Quran model

Made from [tarteel-ai/whisper-base-ar-quran](https://huggingface.co/tarteel-ai/whisper-base-ar-quran), Apache 2.0, so an app that ships it
must keep that licence's notice. Its page says that it is old and archived, and advises against building on it. It is the one that the search
project used. Any other whisper.cpp model can take its place without a change in the code.

It compares words. It can't judge tajweed, and it may hear wrongly: let the reader take a mark away.

## Work on it

- `ANDROID_NDK=… ./build-native.sh` rebuilds `android/src/main/jniLibs`. There are two builds: one for processors with the newer
  instructions (`voicefast`), and one for all others. The plugin chooses.
- `test/Replay.java` runs the plugin's own engine on a computer, over a recording.
