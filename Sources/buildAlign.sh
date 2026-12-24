#!/bin/bash
set -eu
cd "$(dirname "$0")"
d=../.build/v72
w=$d/whisper.cpp-1.7.6
b=$d/build
mkdir -p "$d"
if [ ! -d "$w" ]; then
  curl -fLsS https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v1.7.6 -o "$d/whisper.tar.gz"
  echo "166140e9a6d8a36f787a2bd77f8f44dd64874f12dd8359ff7c1f4f9acb86202e  $d/whisper.tar.gz" | shasum -a 256 -c -
  tar xzf "$d/whisper.tar.gz" -C "$d"
fi
if [ ! -e "$d/base.bin" ]; then
  curl -fLsS https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base-q5_1.bin -o "$d/base.bin"
fi
echo "422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898  $d/base.bin" | shasum -a 256 -c -
map="-ffile-prefix-map=$(cd "$w" && pwd -P)=whisper.cpp"
cmake -S "$w" -B "$b" "-DCMAKE_C_FLAGS=$map" "-DCMAKE_CXX_FLAGS=$map" -DGGML_NATIVE=OFF -DBUILD_SHARED_LIBS=OFF -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_EXAMPLES=OFF -DGGML_METAL=OFF -DGGML_BLAS=ON -DCMAKE_BUILD_TYPE=Release
cmake --build "$b" -j4
clang++ -std=c++17 -O2 -I"$w/include" -I"$w/ggml/include" MayAlign.cpp "$b/src/libwhisper.a" "$b/ggml/src/"*.a "$b/ggml/src/ggml-blas/libggml-blas.a" -framework Accelerate -o "$d/MayAlign"
