#include <jni.h>
#include <algorithm>
#include <cmath>
#include <string>
#include <vector>
#include "whisper.h"
#ifdef __ANDROID__
#include <android/asset_manager_jni.h>
#endif

static constexpr int kRate = 16000;

static whisper_context_params params() {
    auto p = whisper_context_default_params();
    p.use_gpu = false;
    return p;
}

/** True when the loudest second is still too quiet to be a voice: the model invents words for silence. */
static bool isSilence(const std::vector<float> &s) {
    double loudest = 0;
    for (size_t at = 0; at < s.size(); at += kRate) {
        const size_t end = std::min(s.size(), at + kRate);
        double sum = 0;
        for (size_t i = at; i < end; i++) sum += (double) s[i] * s[i];
        loudest = std::max(loudest, std::sqrt(sum / (end - at)));
    }
    return loudest < 0.004;
}

extern "C" {

JNIEXPORT jlong JNICALL Java_com_attritect_voice_VoiceEngine_openFile(JNIEnv *env, jclass, jstring path) {
    const char *file = env->GetStringUTFChars(path, nullptr);
    auto *context = whisper_init_from_file_with_params(file, params());
    env->ReleaseStringUTFChars(path, file);
    return reinterpret_cast<jlong>(context);
}

#ifdef __ANDROID__
/** Reads the model inside the installed app, so the phone doesn't hold a second copy of it. */
JNIEXPORT jlong JNICALL Java_com_attritect_voice_VoiceEngine_openAsset(JNIEnv *env, jclass, jobject manager, jstring name) {
    const char *file = env->GetStringUTFChars(name, nullptr);
    AAsset *asset = AAssetManager_open(AAssetManager_fromJava(env, manager), file, AASSET_MODE_STREAMING);
    env->ReleaseStringUTFChars(name, file);
    if (!asset) return 0;
    whisper_model_loader loader{};
    loader.context = asset;
    loader.read = [](void *a, void *out, size_t size) -> size_t {
        size_t done = 0;
        while (done < size) {
            const int n = AAsset_read(static_cast<AAsset *>(a), static_cast<char *>(out) + done, size - done);
            if (n <= 0) break;
            done += n;
        }
        return done;
    };
    loader.eof = [](void *a) { return AAsset_getRemainingLength64(static_cast<AAsset *>(a)) <= 0; };
    loader.close = [](void *) {};
    auto *context = whisper_init_with_params(&loader, params());
    AAsset_close(asset);
    return reinterpret_cast<jlong>(context);
}
#endif

/** The text as UTF-8 bytes: a cut-off letter must not reach Java's own decoder. Null when it failed. */
JNIEXPORT jbyteArray JNICALL Java_com_attritect_voice_VoiceEngine_hear(JNIEnv *env, jclass, jlong handle, jshortArray sound, jstring language, jint threads) {
    auto *context = reinterpret_cast<whisper_context *>(handle);
    const jsize n = env->GetArrayLength(sound);
    std::vector<int16_t> pcm(n);
    env->GetShortArrayRegion(sound, 0, n, pcm.data());
    std::vector<float> samples(n);
    for (jsize i = 0; i < n; i++) samples[i] = pcm[i] / 32768.f;

    std::string text;
    if (n > 0 && !isSilence(samples)) {
        const char *spoken = env->GetStringUTFChars(language, nullptr);
        auto p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        p.language = spoken;
        p.n_threads = threads;
        p.single_segment = p.no_context = p.no_timestamps = true;
        p.print_progress = p.print_realtime = p.print_timestamps = p.print_special = false;
        // Only the sound there is, not a full 30 seconds: 50 steps a second, and a little room.
        p.audio_ctx = std::min(1500, n * 50 / kRate + 64);
        // No second tries: a late answer is worse than none, and the next one follows at once.
        p.temperature_inc = 0;
        p.max_tokens = 64;
        const int failed = whisper_full(context, p, samples.data(), n);
        env->ReleaseStringUTFChars(language, spoken);
        if (failed) return nullptr;
        for (int i = 0; i < whisper_full_n_segments(context); i++) text += whisper_full_get_segment_text(context, i);
    }
    jbyteArray bytes = env->NewByteArray((jsize) text.size());
    if (bytes) env->SetByteArrayRegion(bytes, 0, (jsize) text.size(), reinterpret_cast<const jbyte *>(text.data()));
    return bytes;
}

JNIEXPORT void JNICALL Java_com_attritect_voice_VoiceEngine_close(JNIEnv *, jclass, jlong handle) {
    whisper_free(reinterpret_cast<whisper_context *>(handle));
}
}
