package com.attritect.voice;

/** The last seconds of the sound. Nothing is kept beyond that, and nothing is written anywhere. */
final class SoundTail {
    static final int RATE = 16000;
    private final short[] ring;
    private long now;

    SoundTail(int seconds) {
        ring = new short[seconds * RATE];
    }

    synchronized void add(short[] sound, int count) {
        for (int i = 0; i < count; i++) ring[(int) ((now + i) % ring.length)] = sound[i];
        now += count;
    }

    /** How many samples have come in since the start. */
    synchronized long now() {
        return now;
    }

    /** The sound between two positions, or as much of it as is still here. */
    synchronized short[] between(long from, long to) {
        to = Math.min(to, now);
        from = Math.max(from, Math.max(0, now - ring.length));
        short[] sound = new short[(int) Math.max(0, to - from)];
        for (int i = 0; i < sound.length; i++) sound[i] = ring[(int) ((from + i) % ring.length)];
        return sound;
    }
}
