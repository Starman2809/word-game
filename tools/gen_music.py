"""Генератор фоновой музыки для «Собери слова».

Создаёт бесшовный 32-секундный эмбиент-луп: пэды Am–F–C–G, бас,
колокольчики и реверберация. Запускать: python tools/gen_music.py
Файл пишется в assets/music.wav (16 бит, 44.1 кГц, стерео).
"""

from __future__ import annotations

import math
import wave

import numpy as np

SR = 44100
DURATION = 32.0
N = int(SR * DURATION)
OUT = "assets/music.wav"

# Ноты: имя -> MIDI-номер.
NOTES = {
    "C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5,
    "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11,
}


def note_freq(name: str) -> float:
    """'A3' -> 220.0 Гц."""
    pitch = name[:-1]
    octave = int(name[-1])
    midi = 12 * (octave + 1) + NOTES[pitch]
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


def add_wrapped(buffer: np.ndarray, start: int, signal: np.ndarray) -> None:
    """Добавляет сигнал с заворотом через край — луп остаётся бесшовным."""
    n = buffer.shape[0]
    end = start + signal.shape[0]
    if end <= n:
        buffer[start:end] += signal
        return
    first = n - start
    buffer[start:] += signal[:first]
    buffer[: end - n] += signal[first:]


def envelope(length: int, attack: float, release: float) -> np.ndarray:
    env = np.ones(length)
    a = int(attack * SR)
    r = int(release * SR)
    if a > 0:
        env[:a] = np.sin(np.linspace(0.0, math.pi / 2.0, a)) ** 2
    if r > 0:
        env[-r:] = np.cos(np.linspace(0.0, math.pi / 2.0, r)) ** 2
    return env


def pad_voice(freq: float, length: int, detune: float) -> np.ndarray:
    t = np.arange(length) / SR
    vib = 1.0 + 0.0015 * np.sin(2.0 * math.pi * 0.18 * t)
    f = freq * detune * vib
    tone = (
        np.sin(2.0 * math.pi * f * t)
        + 0.22 * np.sin(2.0 * math.pi * 2.0 * f * t + 0.7)
        + 0.07 * np.sin(2.0 * math.pi * 3.0 * f * t + 1.9)
    )
    return tone * envelope(length, 1.3, 1.7)


def bell(freq: float, length: int) -> np.ndarray:
    t = np.arange(length) / SR
    decay = np.exp(-t / 0.85)
    attack = np.minimum(t / 0.006, 1.0)
    tone = (
        np.sin(2.0 * math.pi * freq * t)
        + 0.35 * np.sin(2.0 * math.pi * 2.0 * freq * t)
        + 0.12 * np.sin(2.0 * math.pi * 3.01 * freq * t)
    )
    return tone * decay * attack


def circular_reverb(signal: np.ndarray, seconds: float = 2.2, decay: float = 0.5) -> np.ndarray:
    """Круговая свёртка: хвост реверба заворачивается в начало лупа."""
    size = signal.shape[0]
    ir_len = int(seconds * SR)
    rng = np.random.default_rng(7)
    ir = rng.standard_normal(ir_len) * np.exp(-np.arange(ir_len) / (decay * SR))
    ir[: int(0.02 * SR)] *= np.linspace(0.0, 1.0, int(0.02 * SR))
    ir /= np.sqrt(np.sum(ir ** 2))

    spectrum = np.fft.rfft(signal)
    ir_spec = np.fft.rfft(ir, n=size)
    return np.fft.irfft(spectrum * ir_spec, n=size)


CHORDS = [
    ("A2", ["A3", "C4", "E4"]),
    ("F2", ["F3", "A3", "C4"]),
    ("C3", ["C4", "E4", "G4"]),
    ("G2", ["G3", "B3", "D4"]),
]


def main() -> None:
    left = np.zeros(N)
    right = np.zeros(N)
    pad_bus = np.zeros((2, N))
    bell_bus = np.zeros((2, N))

    bar = DURATION / 8.0  # 4 с на аккорд, 8 аккордов = 32 с.
    bar_samples = int(bar * SR)
    rng = np.random.default_rng(3)

    for chord_index, (bass_name, chord) in enumerate(CHORDS * 2):
        start = chord_index * bar_samples
        bass_freq = note_freq(bass_name)

        for note in chord:
            freq = note_freq(note)
            for ch, detune in ((0, 1.003), (1, 0.997)):
                signal = pad_voice(freq, bar_samples, detune) * 0.11
                add_wrapped(pad_bus[ch], start, signal)

        # Бас: мягкая синусоида с обертоном.
        t = np.arange(bar_samples) / SR
        bass = (
            np.sin(2.0 * math.pi * bass_freq * t)
            + 0.18 * np.sin(2.0 * math.pi * 2.0 * bass_freq * t)
        ) * envelope(bar_samples, 0.6, 1.2) * 0.15
        add_wrapped(left, start, bass)
        add_wrapped(right, start, bass)

        # Колокольчики: арпеджио по нотам аккорда, шаг 0.5 с.
        pattern = [0, 1, 2, 1, 0, 2, 1, 2]
        steps = int(bar / 0.5)
        for step in range(steps):
            freq = note_freq(chord[pattern[step % len(pattern)]]) * 2.0
            if step % 4 == 3 and rng.random() < 0.45:
                continue
            length = int(2.0 * SR)
            tone = bell(freq, length) * (0.075 if step % 2 else 0.095)
            offset = start + int((step * 0.5 + 0.04 * rng.random()) * SR)
            pan = 0.38 if step % 2 else 0.62
            add_wrapped(bell_bus[0], offset, tone * (1.0 - pan))
            add_wrapped(bell_bus[1], offset, tone * pan)

    # Реверберация отдельно для пэдов и колокольчиков.
    pad_wet = np.stack([circular_reverb(pad_bus[ch], 2.6, 0.7) for ch in range(2)])
    bell_wet = np.stack([circular_reverb(bell_bus[ch], 2.0, 0.45) for ch in range(2)])

    left += pad_bus[0] * 0.8 + pad_wet[0] * 0.55 + bell_bus[0] + bell_wet[0] * 0.8
    right += pad_bus[1] * 0.8 + pad_wet[1] * 0.55 + bell_bus[1] + bell_wet[1] * 0.8

    mix = np.stack([left, right])

    # Мягкий срез верха, чтобы не было цифровой резкости.
    freqs = np.fft.rfftfreq(N, 1.0 / SR)
    shelf = 1.0 / np.sqrt(1.0 + (freqs / 9000.0) ** 4)
    mix = np.stack([np.fft.irfft(np.fft.rfft(mix[ch]) * shelf, n=N) for ch in range(2)])

    # Нормализация под -1.5 дБ и лёгкая сатурация.
    mix = np.tanh(mix / np.max(np.abs(mix)) * 1.2)
    peak = np.max(np.abs(mix))
    mix = mix / peak * 0.84

    pcm = (mix.T * 32767.0).astype("<i2")
    with wave.open(OUT, "wb") as wav:
        wav.setnchannels(2)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(pcm.tobytes())

    rms = float(np.sqrt(np.mean(mix ** 2)))
    print(f"OK {OUT}: {DURATION:.0f} c, {SR} Hz, стерео, RMS {20 * math.log10(rms):.1f} dBFS")


if __name__ == "__main__":
    main()
