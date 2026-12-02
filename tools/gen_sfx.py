"""Генератор звуковых эффектов для «Собери слова».

Пишет короткие моно-WAV в assets/sfx/. Запускать: python tools/gen_sfx.py
"""

from __future__ import annotations

import math
import os
import wave

import numpy as np

SR = 44100
OUT_DIR = "assets/sfx"


def tone(
    freq: float,
    dur: float,
    amp: float,
    decay: float,
    harmonics: tuple[float, ...] = (1.0,),
) -> np.ndarray:
    t = np.arange(int(dur * SR)) / SR
    signal = np.zeros_like(t)
    for index, weight in enumerate(harmonics, start=1):
        signal += weight * np.sin(2.0 * math.pi * freq * index * t)
    attack = int(0.004 * SR)
    signal[:attack] *= np.linspace(0.0, 1.0, attack)
    return signal * np.exp(-t / decay) * amp


def mix_at(buffer: np.ndarray, start: float, signal: np.ndarray) -> None:
    offset = int(start * SR)
    end = min(offset + signal.shape[0], buffer.shape[0])
    buffer[offset:end] += signal[: end - offset]


def normalize(buffer: np.ndarray, peak: float = 0.85) -> np.ndarray:
    top = float(np.max(np.abs(buffer)))
    if top < 1e-9:
        return buffer
    return buffer / top * peak


def build(name: str, length: float, render) -> None:
    buffer = np.zeros(int(length * SR))
    render(buffer)
    buffer = normalize(buffer)
    pcm = (np.clip(buffer, -1.0, 1.0) * 32767.0).astype("<i2")
    path = os.path.join(OUT_DIR, name + ".wav")
    with wave.open(path, "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(pcm.tobytes())
    print("OK", path)


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)

    # Начало протяжки: мягкий щелчок.
    build("pick", 0.12, lambda b: mix_at(b, 0.0, tone(880.0, 0.10, 0.5, 0.018, (1.0, 0.25))))

    # Буква добавлена в слово: короткий блип.
    build("letter", 0.10, lambda b: mix_at(b, 0.0, tone(1245.0, 0.08, 0.4, 0.014, (1.0, 0.3))))

    # Слово собрано: восходящее трезвучие.
    def word(b: np.ndarray) -> None:
        for i, freq in enumerate((523.25, 659.25, 783.99, 1046.5)):
            mix_at(b, i * 0.055, tone(freq, 0.45, 0.32, 0.13, (1.0, 0.25, 0.08)))

    build("word", 0.9, word)

    # Ошибка: низкий глухой тон.
    def error(b: np.ndarray) -> None:
        mix_at(b, 0.0, tone(150.0, 0.22, 0.45, 0.09, (1.0, 0.5, 0.3, 0.15)))

    build("error", 0.35, error)

    # Бонусная монета: звонкий «динь».
    def coin(b: np.ndarray) -> None:
        mix_at(b, 0.0, tone(1568.0, 0.35, 0.32, 0.10, (1.0, 0.2)))
        mix_at(b, 0.045, tone(2093.0, 0.40, 0.30, 0.12, (1.0, 0.2)))

    build("coin", 0.6, coin)

    # Подсказка: искрящееся арпеджио.
    def hint(b: np.ndarray) -> None:
        for i, freq in enumerate((880.0, 1108.7, 1318.5, 1760.0)):
            mix_at(b, i * 0.035, tone(freq, 0.25, 0.22, 0.07, (1.0, 0.2)))

    build("hint", 0.5, hint)

    # Уровень пройден: короткая фанфара.
    def win(b: np.ndarray) -> None:
        for i, freq in enumerate((523.25, 659.25, 783.99, 1046.5)):
            mix_at(b, i * 0.09, tone(freq, 0.5, 0.28, 0.16, (1.0, 0.2)))
        for freq in (523.25, 659.25, 783.99, 1046.5):
            mix_at(b, 0.36, tone(freq, 0.8, 0.14, 0.3, (1.0, 0.15)))

    build("win", 1.3, win)


if __name__ == "__main__":
    main()
