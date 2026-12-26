#!/usr/bin/env bash
# Задание 3: фаззинг разборщика конфигурации с libFuzzer, ASan и UBSan.
set -euo pipefail
export LC_ALL=C
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SECONDS_LIMIT="${1:-300}"
if [[ ! "$SECONDS_LIMIT" =~ ^[1-9][0-9]{0,3}$ ]] || (( SECONDS_LIMIT > 3600 )); then
    echo "Укажите время проверки в секундах от 1 до 3600." >&2
    exit 1
fi
if ! command -v clang++ >/dev/null 2>&1; then
    echo "Не найден clang++. В Ubuntu/WSL: sudo apt install clang libclang-rt-dev" >&2
    exit 1
fi
mkdir -p "$ROOT/pz3"
OUT="$(mktemp -d "$ROOT/pz3/fuzz_$(date +%Y%m%d_%H%M%S)_XXXXXX")"
cd "$OUT"
mkdir -p corpus artifacts
cp "$ROOT/fuzz/seeds/"* corpus/
printf 'Дата: %s\nМетод: libFuzzer + AddressSanitizer + UndefinedBehaviorSanitizer\nВремя: %s с\n' \
    "$(date -Is)" "$SECONDS_LIMIT" | tee fuzzing.txt
clang++ --version | tee -a fuzzing.txt
if ! clang++ -std=c++17 -g -O1 -fsanitize=fuzzer,address,undefined \
    -fno-sanitize-recover=undefined "$ROOT/fuzz/fuzz_config.cpp" \
    "$ROOT/settings.cpp" -o fuzz_config 2>&1 | tee -a fuzzing.txt; then
    echo "Ошибка сборки. Проверьте наличие Clang и libclang-rt-dev." | tee -a fuzzing.txt >&2
    exit 1
fi
# При обнаружении ошибки libFuzzer завершится ненулевым кодом и сохранит входные данные.
set +e
./fuzz_config "-max_total_time=$SECONDS_LIMIT" -max_len=4096 \
    "-dict=$ROOT/fuzz/config.dict" -print_final_stats=1 \
    -artifact_prefix=artifacts/ corpus 2>&1 | tee -a fuzzing.txt
codes=("${PIPESTATUS[@]}")
set -e
if (( codes[0] != 0 || codes[1] != 0 )); then
    printf '\nПроверка не завершена успешно (libFuzzer: %s, журнал: %s).\n' "${codes[0]}" "${codes[1]}" | tee -a fuzzing.txt >&2
    echo "Журнал и входные данные: $OUT" >&2
    exit 1
fi
printf '\nПрогон завершён: ошибок в проверенных входах не обнаружено. Журнал: %s/fuzzing.txt\n' "$OUT" | tee -a fuzzing.txt
