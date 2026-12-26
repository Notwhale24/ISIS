#!/usr/bin/env bash
# Дополнительная проверка: 100000 мутаций, не libFuzzer.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
mkdir -p pz3
OUT="$(mktemp -d "$ROOT/pz3/fuzz_gcc_$(date +%Y%m%d_%H%M%S)_XXXXXX")"
printf 'Дата: %s\nМетод: самостоятельный генератор мутаций, GCC + ASan/UBSan; не libFuzzer.\n' "$(date -Is)" | tee "$OUT/fuzzing_gcc.txt"
g++ --version | head -n 1 | tee -a "$OUT/fuzzing_gcc.txt"
g++ -std=c++17 -O1 -g -fsanitize=address,undefined -fno-sanitize-recover=undefined \
    fuzz/check_fuzz_driver.cpp fuzz/fuzz_config.cpp settings.cpp -o "$OUT/fuzz_config_gcc" 2>&1 | tee -a "$OUT/fuzzing_gcc.txt"
# LeakSanitizer отключён: в некоторых ограниченных средах не работает.
# Проверки доступа к памяти ASan и неопределённого поведения UBSan остаются активны.
echo 'LeakSanitizer disabled (ASan memory access and UBSan enabled).' | tee -a "$OUT/fuzzing_gcc.txt"
ASAN_OPTIONS=detect_leaks=0 "$OUT/fuzz_config_gcc" 2>&1 | tee -a "$OUT/fuzzing_gcc.txt"
echo "Журнал: $OUT/fuzzing_gcc.txt"
