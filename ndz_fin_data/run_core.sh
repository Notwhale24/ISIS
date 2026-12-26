#!/usr/bin/env bash
# Задание 3: намеренное падение, сохранение core и разбор в GDB.
set -euo pipefail
export LC_ALL=C
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
for cmd in g++ gdb timeout; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Не найдена команда $cmd. В Ubuntu/WSL: sudo apt install g++ gdb" >&2
        exit 1
    fi
done

# Отдельная папка: рабочий network.conf, обычный бинарник и CSV не изменяются.
mkdir -p "$ROOT/pz3"
OUT="$(mktemp -d "$ROOT/pz3/core_$(date +%Y%m%d_%H%M%S)_XXXXXX")"
chmod 700 "$OUT"
cd "$OUT"
cat > crash.conf <<'CONF'
node_count = 3
group = 239.10.0.1
port = 29531
duration_s = 5
loopback = 1
use_payload_file = 0
loss_timeout_ms = 10
silence_timeout_s = 5
crash_round = 10
CONF

printf 'Дата: %s\n' "$(date -Is)" | tee gdb.txt
g++ --version | head -n 1 | tee -a gdb.txt
gdb --version | head -n 1 | tee -a gdb.txt
g++ -std=c++17 -g -O0 -pthread "$ROOT/transfer.cpp" "$ROOT/metrics.cpp" \
    "$ROOT/settings.cpp" -o isis_debug 2>&1 | tee -a gdb.txt

# Разрешаем core в пределах текущего процесса. GDB сам сохраняет снимок
# остановленного процесса, поэтому менять глобальный kernel.core_pattern не нужно.
ulimit -c unlimited || echo "Не удалось изменить ulimit; используется generate-core-file." | tee -a gdb.txt
if ! timeout 45s gdb -nx -batch \
    -ex 'set pagination off' \
    -ex 'set confirm off' \
    -ex 'set disable-randomization off' \
    -ex 'handle SIGSEGV stop print nopass' \
    -ex run \
    -ex 'generate-core-file core' \
    --args ./isis_debug -c crash.conf server 127.0.0.1 crash.csv 2>&1 | tee capture.txt; then
    cat capture.txt >> gdb.txt
    echo "Не удалось получить core. Журнал: $OUT/gdb.txt" >&2
    exit 1
fi
cat capture.txt >> gdb.txt
if ! grep -q 'SIGSEGV' capture.txt || [[ ! -s core ]]; then
    echo "Проверка не завершена: отсутствует SIGSEGV или core." | tee -a gdb.txt >&2
    exit 1
fi

# Открываем именно сохранённый core, а не живой процесс.
if ! timeout 45s gdb -nx -batch \
    -ex 'set pagination off' \
    -ex 'bt' \
    -ex 'frame 0' \
    -ex 'info locals' \
    -ex 'list' \
    ./isis_debug core 2>&1 | tee analysis.txt; then
    cat analysis.txt >> gdb.txt
    echo "Ошибка анализа core: $OUT/gdb.txt" >&2
    exit 1
fi
cat analysis.txt >> gdb.txt
if ! grep -Eq '^#0.*crash_out_of_bounds' analysis.txt; then
    echo "Не удалось подтвердить причину падения. Проверьте журнал." | tee -a gdb.txt >&2
    exit 1
fi
printf '\nПодтверждён SIGSEGV в crash_out_of_bounds. Core и журнал сохранены: %s\n' "$OUT" | tee -a gdb.txt
