"""Generates the game's sound effects as small WAV files in assets/sounds/.

The sounds are synthesised so the repository carries no third-party audio.
Run from the app directory:  python3 tool/make_sounds.py
"""
import math
import os
import random
import struct
import wave

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')
random.seed(7)


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def tone(freq, seconds, decay, gain=1.0, harmonics=((1, 1.0),), freq_end=None):
    """A decaying note. `harmonics` is (multiple, level) pairs."""
    n = int(RATE * seconds)
    out = []
    phase = [0.0] * len(harmonics)
    for i in range(n):
        t = i / RATE
        f = freq if freq_end is None else freq + (freq_end - freq) * (i / n)
        env = math.exp(-t * decay) * min(1.0, i / (RATE * 0.004))
        s = 0.0
        for k, (mult, level) in enumerate(harmonics):
            phase[k] += 2 * math.pi * f * mult / RATE
            s += level * math.sin(phase[k])
        out.append(gain * env * s)
    return out


def click(seconds, decay, gain=1.0, lowpass=0.35):
    """A short burst of smoothed noise: a shell or a piece knocking on wood."""
    n = int(RATE * seconds)
    out, prev = [], 0.0
    for i in range(n):
        prev += lowpass * (random.uniform(-1, 1) - prev)
        out.append(gain * prev * math.exp(-(i / RATE) * decay))
    return out


def mix(*layers):
    """Each layer is (start_seconds, samples)."""
    length = max(int(start * RATE) + len(s) for start, s in layers)
    out = [0.0] * length
    for start, samples in layers:
        o = int(start * RATE)
        for i, v in enumerate(samples):
            out[o + i] += v
    return out


def save(name, samples, peak=0.85):
    top = max(1e-9, max(abs(v) for v in samples))
    scale = peak / top
    fade = int(RATE * 0.01)
    data = bytearray()
    for i, v in enumerate(samples):
        tail = min(1.0, (len(samples) - i) / fade)
        data += struct.pack('<h', int(max(-1, min(1, v * scale * tail)) * 32767))
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(data))


BELL = ((1, 1.0), (2, 0.45), (3, 0.2), (4.2, 0.1))

# Six shells rattling in the hands, then landing.
rattle = [(random.uniform(0, 0.34), click(0.035, 90, random.uniform(0.3, 0.6), 0.6)) for _ in range(16)]
landing = [(0.42 + i * random.uniform(0.02, 0.05), click(0.06, 55, random.uniform(0.6, 1.0), 0.45)) for i in range(6)]
save('throw', mix(*rattle, *landing))

# A piece set down on a wooden board.
save('move', mix((0, click(0.05, 70, 0.9, 0.3)), (0, tone(520, 0.12, 38, 0.8, freq_end=330))))

# A capture: a firm knock and a falling note.
save('capture', mix(
    (0, click(0.08, 45, 1.0, 0.22)),
    (0, tone(180, 0.25, 16, 0.9, freq_end=95)),
    (0.09, tone(660, 0.35, 9, 0.5, BELL, freq_end=392)),
))

# A piece reaches the centre: two rising bell notes.
save('home', mix((0, tone(659.25, 0.5, 6, 0.8, BELL)), (0.14, tone(987.77, 0.7, 5, 0.8, BELL))))

# The game is won: a rising arpeggio.
notes = [523.25, 659.25, 783.99, 1046.5]
win = [(i * 0.16, tone(f, 0.9, 3.5, 0.7, BELL)) for i, f in enumerate(notes)]
win.append((0.64, tone(1318.5, 1.3, 2.6, 0.6, BELL)))
save('win', mix(*win))

# It is your turn: one soft bell.
save('turn', tone(783.99, 0.6, 6, 0.8, BELL), peak=0.6)

# A light tick when something is selected.
save('tap', mix((0, click(0.02, 160, 0.8, 0.7)), (0, tone(1200, 0.04, 90, 0.4))), peak=0.5)

# Someone joined the room or the voice chat.
save('join', mix((0, tone(587.33, 0.3, 9, 0.7, BELL)), (0.1, tone(880, 0.45, 7, 0.7, BELL))), peak=0.6)
