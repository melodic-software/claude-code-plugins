# Parameter names follow sfxr, no code copied; jsfxr is Unlicense: https://github.com/chr15m/jsfxr


def _chip(bass_wave):
    return {
        "channels": 4,
        "noise_channels": 1,
        "bass_wave": bass_wave,
        "duties": (0.125, 0.25, 0.5, 0.75),
    }


CHIPS = {
    "gameboy": _chip("wave"),
    "nes": _chip("triangle"),
    "pico-8": _chip("triangle"),
}

SFX_PRESETS = {
    "coin": {
        "wave": "square",
        "freq": 740,
        "duty": 0.5,
        "sustain": 0.06,
        "decay": 0.06,
        "arp_time": 0.07,
        "arp_ratio": 2,
        "volume": 0.45,
    },
    "jump": {
        "wave": "square",
        "freq": 320,
        "freq_slide": 1600,
        "freq_limit": 980,
        "duty": 0.25,
        "sustain": 0.04,
        "decay": 0.12,
        "volume": 0.4,
    },
    "laser": {
        "wave": "square",
        "freq": 1400,
        "freq_slide": -2400,
        "freq_limit": 180,
        "duty": 0.5,
        "sustain": 0.02,
        "decay": 0.16,
        "volume": 0.35,
    },
    "explosion": {
        "wave": "noise",
        "freq": 220,
        "freq_slide": -180,
        "freq_limit": 40,
        "sustain": 0.08,
        "decay": 0.4,
        "lpf": 1400,
        "volume": 0.55,
    },
}
