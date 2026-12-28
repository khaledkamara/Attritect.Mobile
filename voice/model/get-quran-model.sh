#!/usr/bin/env bash
# Makes the recitation model (57 MB) from Tarteel's whisper-base-ar-quran (Apache 2.0), and checks that it is the one that was tested.
#   WHISPER=/path/to/whisper.cpp ./get-quran-model.sh /path/to/app/src/main/assets/voice/model.bin      needs cmake, python3 and numpy
set -euo pipefail
OUT=$(realpath -m "$1"); HERE=$(cd "$(dirname "$0")" && pwd); WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
FROM=https://huggingface.co/tarteel-ai/whisper-base-ar-quran/resolve/fa07a8388b0a3969473357a48146320dd8cfbd36
for f in pytorch_model.bin vocab.json config.json preprocessor_config.json; do curl -fsSL -o "$WORK/$f" "$FROM/$f"; done
cmake -S "$WHISPER" -B "$WORK/build" -DCMAKE_BUILD_TYPE=Release -DWHISPER_BUILD_TESTS=OFF > /dev/null
cmake --build "$WORK/build" --target whisper-quantize -j 4 > /dev/null
python3 -I "$HERE/convert.py" "$WORK" "$WORK/f16.bin"
"$WORK/build/bin/whisper-quantize" "$WORK/f16.bin" "$WORK/model.bin" q5_1 > /dev/null 2>&1
echo "1de4498dc16fdee2045e67a97d73cda4624017640dbe5ddf809f3130da7c234a  $WORK/model.bin" | sha256sum -c --quiet
mkdir -p "$(dirname "$OUT")" && cp "$WORK/model.bin" "$OUT" && echo "$OUT"
