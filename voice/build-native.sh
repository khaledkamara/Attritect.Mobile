#!/usr/bin/env bash
# Builds the native part of the Android plugin. Apps don't need this: the result is in android/src/main/jniLibs.
#   ANDROID_NDK=/path/to/android-ndk-r28c ./build-native.sh
set -euo pipefail
cd "$(dirname "$0")"
COMMIT=c331e9ca30b539cb5104150cabd654b6d6cd011c        # whisper.cpp 1.9.6
WHISPER=${WHISPER:-$PWD/.build/whisper.cpp}
if [ ! -d "$WHISPER" ]; then
  git init -q "$WHISPER" && git -C "$WHISPER" fetch -q --depth 1 https://github.com/ggml-org/whisper.cpp "$COMMIT" && git -C "$WHISPER" checkout -q FETCH_HEAD
fi
build() { # name, processor
  cmake -S native -B ".build/$1" -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK/build/cmake/android.toolchain.cmake" -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-26 \
    -DCMAKE_BUILD_TYPE=Release -DWHISPER="$WHISPER" -DVOICE_NAME="$1" -DCMAKE_C_FLAGS="-march=$2" -DCMAKE_CXX_FLAGS="-march=$2" > /dev/null
  cmake --build ".build/$1" --target "$1" -j "${JOBS:-2}" | tail -1
  mkdir -p android/src/main/jniLibs/arm64-v8a
  "$ANDROID_NDK"/toolchains/llvm/prebuilt/*/bin/llvm-strip --strip-unneeded -o "android/src/main/jniLibs/arm64-v8a/lib$1.so" ".build/$1/lib$1.so"
}
build voice armv8-a & build voicefast armv8.2-a+fp16+dotprod & wait
