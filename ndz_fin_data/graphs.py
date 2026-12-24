"""Два графика на каждый CSV узла.

python3 graphs.py node0.csv
python3 graphs.py node0.csv node1.csv node2.csv
python3 graphs.py node0.csv 200
Без аргументов обрабатываются node*.csv из текущей папки.
Порог можно задать последним числом или через --limit.
Входные CSV не изменяются.
"""
import argparse
from pathlib import Path
import math

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter
import numpy as np
import pandas as pd

GREEN = "#187c74"
DARK = "#173b35"
MUTED = "#455b60"
GRID = "#dfe5e3"
RED = "#bf5a49"
EDGES = np.array([0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100,
                  125, 150, 200, 500, 2000, np.inf])
LABELS = ["0–10", "10–20", "20–30", "30–40", "40–50",
          "50–60", "60–70", "70–80", "80–90", "90–100",
          "100–125", "125–150", "150–200", "200–500",
          "500–2000", "≥2000"]

plt.rcParams.update({
    "font.family": "DejaVu Sans", "font.size": 11,
    "figure.facecolor": "white", "axes.facecolor": "white",
    "savefig.facecolor": "white", "text.color": DARK,
    "axes.labelcolor": MUTED, "xtick.color": MUTED, "ytick.color": MUTED,
})


def integer(value, _=None):
    return f"{value:,.0f}".replace(",", " ")


def style(ax):
    ax.set_axisbelow(True)
    ax.grid(axis="y", color=GRID, linewidth=0.85)
    ax.tick_params(axis="both", length=0, pad=9)
    for spine in ax.spines.values():
        spine.set_visible(False)


def histogram(path, ex, limit, over):
    # Интервалы [a, b); последняя корзина включает все значения >= 2000.
    counts, _ = np.histogram(ex, bins=EDGES)
    assert counts.sum() == len(ex)
    fig, ax = plt.subplots(figsize=(13.2, 5.2))
    fig.subplots_adjust(left=.095, right=.985, bottom=.26, top=.76)
    fig.text(.095, .92, "Длительность цикла обмена", fontsize=23,
             fontweight="bold", color=DARK)
    fig.text(.095, .845, f"Число циклов · логарифмическая шкала · {path.stem}", fontsize=12, color=MUTED)
    x = np.arange(len(counts))
    ax.bar(x, counts, width=.94, color=GREEN, linewidth=0)
    ax.set_xticks(x, LABELS)
    ax.tick_params(axis="x", labelsize=10)
    ax.set_xlim(-.58, len(counts)-.42)
    # Логарифмическая шкала с линейным участком 0–1 позволяет показать и нули.
    ax.set_yscale("symlog", linthresh=1, linscale=.65, base=10)
    largest = int(counts.max())
    ax.set_ylim(0, max(2, largest * 3))
    ticks = [0] + [10**k for k in range(int(math.floor(math.log10(max(2, largest * 3)))) + 1)]
    ax.set_yticks(ticks)
    ax.minorticks_off()
    for i, count in enumerate(counts):
        if count:
            ax.annotate(integer(count), (i, int(count)), xytext=(0, 4),
                        textcoords="offset points", ha="center", va="bottom",
                        fontsize=9, color=DARK)
    ax.yaxis.set_major_formatter(FuncFormatter(integer))
    ax.set_xlabel("Время, мкс", labelpad=10)
    style(ax)
    fig.text(.095, .075, f"Успешных измерений: {integer(len(ex))}"
             f"     ·     От {limit:g} мкс: {integer(over)}"
             f" ({over / len(ex) * 100:.4f} %)", fontsize=12)
    out = path.with_name(path.stem + "_hist.png")
    fig.savefig(out, dpi=160)
    plt.close(fig)
    return out


def timeline(path, rounds, ex, limit):
    fig, ax = plt.subplots(figsize=(13.2, 6.1))
    fig.subplots_adjust(left=.115, right=.965, bottom=.18, top=.65)
    fig.text(.025, .90, "Время обмена по циклам", fontsize=25,
             fontweight="bold", color=DARK)
    fig.text(.025, .79,
             f"Выборка: {integer(len(ex))} · минимум {ex.min():.3f} · "
             f"среднее {ex.mean():.3f} · максимум {ex.max():.3f} мкс",
             fontsize=15, color=DARK)
    caption = f"{path.stem} · диапазоны по группам циклов" if len(ex) > 4000 else path.stem
    fig.text(.025, .737, caption, fontsize=11, color=MUTED)

    # Для миллионов измерений вертикальные отрезки показывают фактические
    # минимум и максимум каждой последовательной группы. Среднее соединено
    # линией. Никаких случайных чисел или искусственных выбросов.
    if len(ex) <= 4000:
        ax.plot(rounds, ex, color=GREEN, linewidth=.7, marker="o",
                markersize=2, markeredgewidth=0)
    else:
        step = math.ceil(len(ex) / 3200)
        starts = np.arange(0, len(ex), step)
        ends = np.minimum(starts + step, len(ex))
        centers = (rounds[starts].astype(np.float64) + rounds[ends-1]) / 2
        lows = np.minimum.reduceat(ex, starts)
        highs = np.maximum.reduceat(ex, starts)
        means = np.add.reduceat(ex, starts) / (ends - starts)
        ax.vlines(centers, lows, highs, color=GREEN, linewidth=.75, alpha=.9)
        ax.plot(centers, means, color=GREEN, linewidth=1.1)
        ax.scatter(centers, highs, s=3, color=GREEN, linewidths=0)

    ax.axhline(limit, color=RED, linestyle=(0, (5, 4)), linewidth=1.5)
    ymax = max(limit, float(ex.max())) * 1.12
    ax.set_ylim(0, ymax)
    ax.set_yticks(np.linspace(0, ymax, 5))
    ax.yaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{v:.2f}"))
    xmin, xmax = int(rounds.min()), int(rounds.max())
    if xmin == xmax:
        ax.set_xlim(xmin-.5, xmax+.5)
        ax.set_xticks([xmin])
    else:
        ax.set_xlim(xmin, xmax)
        ax.set_xticks(np.unique(np.rint(np.linspace(xmin, xmax, 5)).astype("int64")))
    ax.xaxis.set_major_formatter(FuncFormatter(integer))
    ax.annotate(f"{limit:g} мкс", xy=(.993, limit), xycoords=("axes fraction", "data"),
                xytext=(0, 5), textcoords="offset points", ha="right",
                color=RED, fontsize=11)
    ax.text(0, 1.025, "Время, мкс", transform=ax.transAxes,
            fontsize=12, color=MUTED)
    ax.set_xlabel("Номер цикла", labelpad=10)
    style(ax)
    out = path.with_name(path.stem + "_rounds.png")
    fig.savefig(out, dpi=160)
    plt.close(fig)
    return out


def analyze(path, limit, peers):
    df = pd.read_csv(path, sep=";")
    required = {"round", "lost", "exchange_ns"}
    if not required.issubset(df.columns):
        raise ValueError(f"{path.name}: отсутствуют столбцы {required - set(df.columns)}")
    lost = df["lost"].to_numpy()
    valid = lost == 0
    rounds = df["round"].to_numpy()[valid]
    ex = df["exchange_ns"].to_numpy(dtype=np.float64)[valid] / 1000
    if not len(ex):
        raise ValueError(f"{path.name}: нет успешных измерений.")
    if not np.all(np.isfinite(ex)) or np.any(ex < 0):
        raise ValueError(f"{path.name}: некорректные значения exchange_ns.")
    if not np.all(np.isfinite(rounds)):
        raise ValueError(f"{path.name}: некорректные номера циклов.")
    if np.any(rounds[1:] < rounds[:-1]):
        order = np.argsort(rounds, kind="stable")
        rounds, ex = rounds[order], ex[order]
    over = int(np.count_nonzero(ex >= limit))
    ok = len(ex) - over
    print(f"\nФайл: {path.name}")
    print(f"Количество циклов: {len(df)}")
    print(f"Успешные измерения: {len(ex)}")
    print(f"Минимальное время: {ex.min():.2f} мкс")
    print(f"Среднее время: {ex.mean():.2f} мкс")
    print(f"Максимальное время: {ex.max():.2f} мкс")
    print(f"От {limit:g} мкс: {over} ({over / len(ex) * 100:.4f}%)")
    print(f"Потерянные пакеты: {int(lost.sum())}")
    print(f"Уложились в {limit:g} мкс: {ok} ({ok / len(ex) * 100:.4f}%)")
    print(f"Суммарное время обмена: {ex.sum()/1e6:.1f} с; СКО: {ex.std():.2f} мкс")
    q = np.percentile(ex, [50, 90, 99, 99.9, 99.99])
    print("Перцентили (50/90/99/99.9/99.99%), мкс: " + " / ".join(f"{v:.2f}" for v in q))
    for bound in (300, 500, 1000, 5000):
        print(f"  Дольше {bound} мкс: {int((ex > bound).sum())}")
    nodes = [c for c in df.columns if c.startswith("node")]
    for col in nodes:
        v = df[col].to_numpy(dtype=np.float64)[valid] / 1000
        print(f"  {col}: min {v.min():.1f}, avg {v.mean():.1f}, "
              f"median {np.median(v):.1f}, max {v.max():.1f} мкс")
    for a, b in zip(nodes, nodes[1:]):
        d = (df[b].to_numpy()[valid] - df[a].to_numpy()[valid]) / 1000
        print(f"  {a} -> {b}: медиана {np.median(d):.1f} / 99% {np.percentile(d, 99):.1f} мкс")
    if "stall_ns" in df and over:
        slow = df.loc[valid & (df["exchange_ns"] >= limit * 1000), ["round", "stall_ns"]]
        print("Паузы программы >50 мкс в медленных циклах:")
        print(f"  {path.name}: {int((slow['stall_ns'] > 50000).sum())}")
        for peer in peers:
            try:
                pauses = pd.read_csv(peer, sep=";", usecols=["round", "stall_ns"])
                count = (pauses["round"].isin(slow["round"]) & (pauses["stall_ns"] > 50000)).sum()
                print(f"  {peer.name}: {int(count)}")
            except (OSError, ValueError) as err:
                print(f"  {peer.name}: {err}")
    del df
    print(f"Гистограмма: {histogram(path, ex, limit, over)}")
    print(f"График по циклам: {timeline(path, rounds, ex, limit)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("files", nargs="*", help="CSV-файлы; можно передать сразу все три")
    parser.add_argument("--limit", default=200.0, type=float, help="Порог в мкс")
    args = parser.parse_args()
    if args.files and not args.files[-1].lower().endswith(".csv"):
        try:
            args.limit = float(args.files[-1])
            args.files.pop()
        except ValueError:
            pass
    if not math.isfinite(args.limit) or args.limit <= 0:
        parser.error("Порог должен быть положительным числом.")
    files = [Path(p) for p in args.files] or sorted(Path.cwd().glob("node*.csv"))
    if not files:
        parser.error("Не найдены CSV-файлы. Укажите путь к node0.csv.")
    failed = False
    for path in files:
        try:
            analyze(path, args.limit, [p for p in files if p != path])
        except (OSError, ValueError) as err:
            print(f"Ошибка: {err}")
            failed = True
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
