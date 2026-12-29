package com.attritect.voice;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.Build;
import android.view.WindowManager;
import com.getcapacitor.JSObject;
import com.getcapacitor.PermissionState;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;
import java.io.BufferedReader;
import java.io.FileReader;
import java.io.IOException;
import java.util.Arrays;
import java.util.List;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

/** Listens on the phone itself. The sound never leaves this class: only words do. */
@CapacitorPlugin(name = "Voice", permissions = @Permission(alias = "microphone", strings = Manifest.permission.RECORD_AUDIO))
public class VoicePlugin extends Plugin {
    private static final int LEAST = SoundTail.RATE * 6 / 10, MOST = SoundTail.RATE * 8;
    private static final int THREADS = Math.max(1, Math.min(4, Runtime.getRuntime().availableProcessors() / 2));
    private static Boolean loaded;

    /** All work with the model, one after the other. */
    private final ScheduledExecutorService worker = Executors.newSingleThreadScheduledExecutor();
    private ScheduledFuture<?> forget;
    private VoiceEngine engine;
    private volatile Ears ears;

    @PluginMethod
    public void isAvailable(PluginCall call) {
        call.resolve(new JSObject().put("value", hasModel() && loadLibrary()));
    }

    @PluginMethod
    public void start(PluginCall call) {
        if (getPermissionState("microphone") == PermissionState.GRANTED) open(call);
        else requestPermissionForAlias("microphone", call, "allowed");
    }

    @PermissionCallback
    private void allowed(PluginCall call) {
        if (getPermissionState("microphone") == PermissionState.GRANTED) open(call);
        else call.reject("The microphone was not allowed.", "DENIED");
    }

    private void open(PluginCall call) {
        worker.execute(() -> {
            try {
                if (!loadLibrary()) throw new IllegalStateException("This phone's processor is not supported.");
                if (forget != null) forget.cancel(false);
                if (engine == null) engine = VoiceEngine.open(getContext().getAssets(), model());
                closeEars();
                Ears next = new Ears();
                if (!next.begin()) {
                    call.reject("Another app is using the microphone.", "BUSY");
                    return;
                }
                ears = next;
                keepAwake(true);
                call.resolve();
            } catch (RuntimeException e) {
                call.reject(e.getMessage(), "FAILED", e);
            }
        });
    }

    @PluginMethod
    public void hear(PluginCall call) {
        long from = call.getData().optLong("from", 0);
        worker.execute(() -> {
            Ears open = ears;
            if (open == null || engine == null) {
                call.reject("Not listening.", "STOPPED");
                return;
            }
            try {
                long began = System.nanoTime(), now = open.tail.now();
                short[] sound = open.tail.between(Math.max(from, now - MOST), now);
                JSObject heard = new JSObject().put("now", now);
                if (sound.length < LEAST) heard.put("text", JSObject.NULL);
                else heard.put("text", engine.hear(sound, getConfig().getString("language", "ar"), THREADS));
                call.resolve(heard.put("took", (System.nanoTime() - began) / 1_000_000));
            } catch (RuntimeException e) {
                call.reject(e.getMessage(), "FAILED", e);
            }
        });
    }

    @PluginMethod
    public void stop(PluginCall call) {
        closeEars();
        letGoSoon();
        call.resolve();
    }

    /** The microphone is never on behind another app. */
    @Override
    protected void handleOnPause() {
        closeEars();
        letGoSoon();
    }

    @Override
    protected void handleOnDestroy() {
        closeEars();
        worker.execute(this::letGo);
        worker.shutdown();
    }

    private void letGoSoon() {
        if (worker.isShutdown()) return;
        worker.execute(() -> {
            if (forget != null) forget.cancel(false);
            forget = worker.schedule(() -> { if (ears == null) letGo(); }, 60, TimeUnit.SECONDS);
        });
    }

    private void letGo() {
        if (engine != null) engine.close();
        engine = null;
    }

    private void closeEars() {
        Ears open = ears;
        ears = null;
        if (open == null) return;
        open.end();
        keepAwake(false);
    }

    /** Nobody touches the screen while reciting, and a sleeping phone would stop listening. */
    private void keepAwake(boolean on) {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            if (on) activity.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            else activity.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        });
    }

    private String model() {
        return getConfig().getString("model", "voice/model.bin");
    }

    private boolean hasModel() {
        String path = model();
        int cut = path.lastIndexOf('/');
        try {
            String[] files = getContext().getAssets().list(cut < 0 ? "" : path.substring(0, cut));
            return files != null && Arrays.asList(files).contains(path.substring(cut + 1));
        } catch (IOException e) {
            return false;
        }
    }

    /** Newer processors have instructions that make the model several times faster; older ones would crash on them. */
    private static synchronized boolean loadLibrary() {
        if (loaded != null) return loaded;
        if (!Arrays.asList(Build.SUPPORTED_64_BIT_ABIS).contains("arm64-v8a")) return loaded = false;
        try {
            System.loadLibrary(isFast() ? "voicefast" : "voice");
            return loaded = true;
        } catch (UnsatisfiedLinkError e) {
            return loaded = false;
        }
    }

    private static boolean isFast() {
        try (BufferedReader lines = new BufferedReader(new FileReader("/proc/cpuinfo"))) {
            boolean any = false;
            for (String line; (line = lines.readLine()) != null; ) {
                if (!line.startsWith("Features")) continue;
                List<String> has = Arrays.asList(line.substring(line.indexOf(':') + 1).trim().split("\\s+"));
                if (!has.contains("asimddp") || !has.contains("asimdhp") || !has.contains("fphp")) return false; // every core must have them
                any = true;
            }
            return any;
        } catch (IOException e) {
            return false;
        }
    }

    /** The microphone, open. */
    private static final class Ears implements Runnable {
        final SoundTail tail = new SoundTail(12);
        private AudioRecord record;
        private volatile boolean on;

        @SuppressLint("MissingPermission") // asked for in start()
        boolean begin() {
            int least = AudioRecord.getMinBufferSize(SoundTail.RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
            record = new AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, SoundTail.RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, Math.max(least, SoundTail.RATE * 2));
            if (record.getState() == AudioRecord.STATE_INITIALIZED) record.startRecording();
            if (record.getState() != AudioRecord.STATE_INITIALIZED || record.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) {
                record.release();
                return false;
            }
            on = true;
            new Thread(this, "voice-ears").start();
            return true;
        }

        @Override
        public void run() {
            short[] part = new short[SoundTail.RATE / 20];
            while (on) {
                int count = record.read(part, 0, part.length);
                if (count < 0) break;
                tail.add(part, count);
            }
            record.release();
        }

        void end() {
            on = false;
        }
    }
}
