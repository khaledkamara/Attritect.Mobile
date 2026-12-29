package com.attritect.voice;

import java.nio.charset.StandardCharsets;

/** The model, loaded. One thread at a time. */
final class VoiceEngine {
    private long handle;

    private VoiceEngine(long handle) {
        this.handle = handle;
    }

    /** From a file. */
    static VoiceEngine open(String path) {
        return of(openFile(path));
    }

    /** From inside the installed app. The parameter is an AssetManager: naming its type here would tie this class to Android. */
    static VoiceEngine open(Object assets, String name) {
        return of(openAsset(assets, name));
    }

    /** What was said in 16 kHz mono sound; empty for silence. */
    synchronized String hear(short[] sound, String language, int threads) {
        if (handle == 0) return "";
        byte[] text = hear(handle, sound, language, threads);
        if (text == null) throw new IllegalStateException("The model could not listen.");
        return new String(text, StandardCharsets.UTF_8).trim();
    }

    synchronized void close() {
        if (handle != 0) close(handle);
        handle = 0;
    }

    private static VoiceEngine of(long handle) {
        if (handle == 0) throw new IllegalStateException("The model could not be opened.");
        return new VoiceEngine(handle);
    }

    private static native long openFile(String path);
    private static native long openAsset(Object assets, String name);
    private static native byte[] hear(long handle, short[] sound, String language, int threads);
    private static native void close(long handle);
}
