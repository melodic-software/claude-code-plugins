import math


def oscillate(wave, phase, duty):
    if wave in ("square", "pulse"):
        return 1.0 if phase < duty else -1.0
    if wave == "saw":
        return phase * 2 - 1
    if wave == "sine":
        return math.sin(2 * math.pi * phase)
    if wave in ("triangle", "wave"):
        step = int(phase * 32) / 32
        return 4 * abs(step - 0.5) - 1
    raise ValueError(f"unknown wave {wave!r}")


def envelope(time, attack, sustain, decay):
    if time < attack:
        return 0.0 if attack <= 0 else time / attack
    if time < attack + sustain:
        return 1.0
    release = time - attack - sustain
    if decay <= 0 or release >= decay:
        return 0.0
    return 1 - release / decay


class Noise:
    def __init__(self, seed=1):
        self.state = seed or 1

    def sample(self):
        self.state = (0x19660D * self.state + 0x3C6EF35F) & 0xFFFFFFFF
        return self.state / 0xFFFFFFFF * 2 - 1


def one_pole(previous, sample, cutoff, rate):
    if cutoff <= 0:
        return sample, sample
    alpha = min(1.0, (cutoff / rate) * 2)
    low = previous + alpha * (sample - previous)
    return low, low
