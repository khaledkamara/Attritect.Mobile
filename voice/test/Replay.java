package com.attritect.voice;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.io.PrintStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

/**
 * The plugin's own engine on a computer, for replaying recordings: <code>Replay model sound.pcm [threads]</code>, with 16 kHz 16-bit mono sound.
 * Each line of input is the two positions to listen between; each line of output what was heard.
 */
public final class Replay {
    public static void main(String[] args) throws Exception {
        System.loadLibrary("voice");
        VoiceEngine engine = VoiceEngine.open(args[0]);
        ByteBuffer bytes = ByteBuffer.wrap(Files.readAllBytes(Path.of(args[1]))).order(ByteOrder.LITTLE_ENDIAN);
        short[] sound = new short[bytes.remaining() / 2];
        bytes.asShortBuffer().get(sound);
        SoundTail tail = new SoundTail(12);
        PrintStream out = new PrintStream(System.out, true, StandardCharsets.UTF_8);
        BufferedReader in = new BufferedReader(new InputStreamReader(System.in));
        for (String line; (line = in.readLine()) != null; ) {
            String[] ends = line.split(" ");
            long to = Long.parseLong(ends[1]);
            for (int at = (int) tail.now(); at < to; at = (int) tail.now()) {
                short[] part = new short[(int) Math.min(800, to - at)];
                System.arraycopy(sound, at, part, 0, part.length);
                tail.add(part, part.length);
            }
            out.println(engine.hear(tail.between(Long.parseLong(ends[0]), to), "ar", args.length > 2 ? Integer.parseInt(args[2]) : 4));
        }
        engine.close();
    }
}
