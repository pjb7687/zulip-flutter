# The app's notification sounds, synthesized (no samples); the user picks
# one in the notification settings (lib/config/notification_sound.dart).
#   cd <a scratch folder> && python3 <repo>/tool/sounds/make_sounds.py && <repo>/tool/sounds/install_sounds.sh
# install_sounds.sh puts each zulip-<name>.wav in the app: Android's
# res/raw/zulip_<name>.ogg (kept in res/raw/keep.xml), the Windows runner's
# resources (Runner.rc names them; Linux installs the same files) and
# assets/sounds (macOS).
import numpy as np, wave, sys
SR = 48000

def note(freq, dur, partials, decay, attack=0.004):
    t = np.arange(int(SR * dur)) / SR
    s = np.zeros_like(t)
    for ratio, amp, dk in partials:
        s += amp * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t / (decay * dk))
    env = np.minimum(1, t / attack)
    return s * env

def mix(events, total):
    out = np.zeros(int(SR * total))
    for start, sig, gain in events:
        i = int(SR * start)
        n = min(len(sig), len(out) - i)
        out[i:i + n] += gain * sig[:n]
    return out

def finish(x, name):
    x = x / np.max(np.abs(x)) * 10 ** (-3 / 20)          # peak -3 dBFS
    fade = int(SR * 0.03); x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(name, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())

# 1. Soft bell: A5 then E6, a rising fifth, with a little inharmonic shimmer.
bell = [(1, 1.0, 1.0), (2.0, 0.28, 0.55), (3.01, 0.10, 0.35), (4.2, 0.05, 0.25)]
finish(mix([(0.0, note(880.0, 0.9, bell, 0.32), 0.8),
            (0.12, note(1318.5, 0.9, bell, 0.38), 1.0)], 0.95), 'zulip-bell.wav')

# 2. Bright two-note: G6 then C7, short and crisp.
bright = [(1, 1.0, 1.0), (2.0, 0.35, 0.5), (3.0, 0.12, 0.3)]
finish(mix([(0.0, note(1568.0, 0.5, bright, 0.12, 0.002), 0.85),
            (0.09, note(2093.0, 0.6, bright, 0.16, 0.002), 1.0)], 0.6), 'zulip-bright.wav')

# 3. Marimba-like: C5, G5, C6, wooden (partials at 1, 4 and 10), quick.
marimba = [(1, 1.0, 1.0), (3.93, 0.32, 0.22), (9.2, 0.08, 0.08)]
finish(mix([(0.0, note(523.25, 0.5, marimba, 0.16, 0.002), 0.8),
            (0.085, note(783.99, 0.5, marimba, 0.16, 0.002), 0.85),
            (0.17, note(1046.5, 0.6, marimba, 0.20, 0.002), 1.0)], 0.75), 'zulip-marimba.wav')

# The sounds added later, most of them lower and softer than the three above.
# Each is brought to about the bell's loudness, so none stands out.
rng = np.random.default_rng(4)

def loudness(x):
    w = min(int(SR * 0.3), len(x))
    c = np.concatenate([[0], np.cumsum(x * x)])
    return np.sqrt(np.max(c[w:] - c[:-w]) / w)

def finish_like(x, name, ref):
    x = x / np.max(np.abs(x))
    x *= ref / loudness(x)
    peak = np.max(np.abs(x))
    if peak > 10 ** (-1 / 20):
        x *= 10 ** (-1 / 20) / peak
    fade = int(SR * 0.03); x[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(name, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype('<i2').tobytes())

def pluck(freq, dur, damping=0.996, bright=0.5):
    n = int(SR * dur); period = int(round(SR / freq))
    # A soft pick: the starting noise smoothed over a part of the period.
    k = max(2, int(period * (0.35 - 0.25 * bright)))
    buf = np.convolve(np.tile(rng.uniform(-1, 1, period), 3), np.hanning(k) / np.hanning(k).sum(), mode='same')[period:2 * period]
    buf -= buf.mean()
    out = np.zeros(n)
    for i in range(n):
        j = i % period
        out[i] = buf[j]
        buf[j] = damping * 0.5 * (buf[j] + buf[j - 1])
    # And the string's body: a gentle lowpass at about 2.5 kHz.
    a = np.exp(-2 * np.pi * 2500 / SR); y = np.zeros(n); prev = 0.0
    for i in range(n):
        prev = (1 - a) * out[i] + a * prev; y[i] = prev
    return y * np.minimum(1, np.arange(n) / (SR * 0.002))

def glide(f0, f1, dur, decay, attack=0.003):
    t = np.arange(int(SR * dur)) / SR
    f = f0 * (f1 / f0) ** np.minimum(1, t / (dur * 0.4))
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)
    return s * np.minimum(1, t / attack)

def noise(dur, decay, smooth=8):
    n = int(SR * dur)
    x = np.convolve(rng.uniform(-1, 1, n), np.ones(smooth) / smooth, mode='same')
    return x * np.exp(-np.arange(n) / SR / decay)

_b = bell_signal = mix([(0.0, note(880.0, 0.9, bell, 0.32), 0.8), (0.12, note(1318.5, 0.9, bell, 0.38), 1.0)], 0.95)
REF = loudness(_b / np.max(np.abs(_b)) * 10 ** (-3 / 20)) * 0.85

soft = [(1, 1.0, 1.0), (2.0, 0.18, 0.5), (3.0, 0.05, 0.3)]
sounds = {}
# Soft bell: the bell an octave lower, warmer.
sounds['soft_bell'] = mix([(0.0, note(440.0, 1.1, soft, 0.42, 0.006), 0.8), (0.13, note(659.25, 1.1, soft, 0.48, 0.006), 1.0)], 1.25)
# Low bell: D4 then A4, its overtones strong enough for a phone's small speaker.
low = [(1, 1.0, 1.0), (2.0, 0.7, 0.6), (3.0, 0.3, 0.4), (4.2, 0.1, 0.25)]
sounds['low_bell'] = mix([(0.0, note(293.66, 1.3, low, 0.5, 0.006), 0.8), (0.14, note(440.0, 1.3, low, 0.55, 0.006), 1.0)], 1.45)
# Chime: a slow ding-dong, E5 then C5.
chime = [(1, 1.0, 1.0), (2.0, 0.2, 0.5), (2.76, 0.08, 0.3)]
sounds['chime'] = mix([(0.0, note(659.25, 1.2, chime, 0.5), 1.0), (0.32, note(523.25, 1.4, chime, 0.6), 0.95)], 1.7)
# Piano-like: C5 then G4, a little detuned pair per note.
piano = [(1, 1.0, 1.0), (1.003, 0.5, 1.0), (2.0, 0.35, 0.45), (3.0, 0.15, 0.3), (4.0, 0.06, 0.2)]
sounds['piano'] = mix([(0.0, note(523.25, 1.0, piano, 0.35, 0.003), 1.0), (0.16, note(392.0, 1.2, piano, 0.42, 0.003), 0.9)], 1.35)
# Kalimba: C5 and E5, a quiet high overtone.
kalimba = [(1, 1.0, 1.0), (5.6, 0.12, 0.12)]
sounds['kalimba'] = mix([(0.0, note(523.25, 0.8, kalimba, 0.28, 0.002), 1.0), (0.12, note(659.25, 0.9, kalimba, 0.3, 0.002), 0.9)], 1.05)
# Vibraphone: F4, A4, C5 with a slow tremolo.
vib = [(1, 1.0, 1.0), (4.0, 0.08, 0.2)]
v = mix([(0.0, note(349.23, 1.3, vib, 0.6), 0.8), (0.1, note(440.0, 1.3, vib, 0.6), 0.85), (0.2, note(523.25, 1.4, vib, 0.65), 1.0)], 1.6)
sounds['vibraphone'] = v * (1 - 0.25 * (1 - np.cos(2 * np.pi * 5.5 * np.arange(len(v)) / SR)) / 2)
# Harp: a plucked arpeggio, C4 E4 G4 C5.
sounds['harp'] = mix([(0.0, pluck(261.63, 1.2, 0.997), 0.8), (0.08, pluck(329.63, 1.2, 0.997), 0.8),
                      (0.16, pluck(392.0, 1.2, 0.997), 0.85), (0.24, pluck(523.25, 1.2, 0.996), 0.9)], 1.45)
# Guitar: D4 and A4, plucked.
sounds['guitar'] = mix([(0.0, pluck(293.66, 1.2, 0.996, 0.9), 0.9), (0.11, pluck(440.0, 1.2, 0.996, 0.9), 1.0)], 1.3)
# Flute: a breathy G4 then C5.
def flute(freq, dur):
    t = np.arange(int(SR * dur)) / SR
    env = np.minimum(1, t / 0.05) * np.exp(-np.maximum(0, t - 0.15) / 0.25)
    tone = np.sin(2 * np.pi * freq * t) + 0.12 * np.sin(2 * np.pi * 2 * freq * t) + 0.04 * np.sin(2 * np.pi * 3 * freq * t)
    return (tone + 0.04 * noise(dur, 10, 30)) * env
sounds['flute'] = mix([(0.0, flute(392.0, 0.6), 0.9), (0.2, flute(523.25, 0.9), 1.0)], 1.15)
# Chord: a soft C major chord (E4 G4 C5) that swells and fades.
chord = [(1, 1.0, 1.0), (2.0, 0.5, 0.5), (3.0, 0.15, 0.3)]
sounds['chord'] = mix([(0.0, note(329.63, 1.4, chord, 0.6, 0.06), 0.8), (0.0, note(392.0, 1.4, chord, 0.6, 0.06), 0.7),
                       (0.0, note(523.25, 1.4, chord, 0.6, 0.06), 0.7)], 1.45)
# Singing bowl: A3, inharmonic and long, with a slow beat.
bowl = [(1, 1.0, 1.0), (1.004, 0.6, 1.0), (2.71, 0.9, 0.6), (2.716, 0.5, 0.6), (5.13, 0.25, 0.3)]
sounds['bowl'] = mix([(0.0, note(220.0, 2.2, bowl, 0.9, 0.01), 1.0)], 2.2)
# Steel drum: G4 then C5.
steel = [(1, 1.0, 1.0), (2.0, 0.5, 0.6), (3.0, 0.15, 0.35), (4.02, 0.1, 0.25)]
sounds['steel_drum'] = mix([(0.0, note(392.0, 0.7, steel, 0.22, 0.003), 0.9), (0.13, note(523.25, 0.8, steel, 0.25, 0.003), 1.0)], 1.0)
# Wood block: two dry knocks.
wood = [(1, 1.0, 1.0), (2.47, 0.3, 0.5)]
sounds['woodblock'] = mix([(0.0, note(620.0, 0.25, wood, 0.035, 0.001), 1.0), (0.14, note(520.0, 0.25, wood, 0.035, 0.001), 0.9)], 0.45)
# Knock: two low knocks on a door.
def knock():
    # The thump, and the door's wood ringing above it.
    return (note(170.0, 0.3, [(1, 1.0, 1.0), (2.3, 0.5, 0.5)], 0.05, 0.001)
            + 0.8 * note(610.0, 0.3, [(1, 1.0, 1.0), (1.7, 0.4, 0.6)], 0.025, 0.001) + 0.15 * noise(0.3, 0.012, 12))
sounds['knock'] = mix([(0.0, knock(), 1.0), (0.17, knock(), 0.9)], 0.55)
# Water drop: a quick rising bloop.
sounds['drop'] = mix([(0.0, glide(380.0, 900.0, 0.35, 0.08), 1.0), (0.16, glide(300.0, 700.0, 0.3, 0.06), 0.5)], 0.55)
# Pop: a short, low falling pop.
sounds['pop'] = mix([(0.0, glide(760.0, 260.0, 0.25, 0.05, 0.001), 1.0)], 0.3)
# Tap: one soft, short note.
sounds['tap'] = mix([(0.0, note(587.33, 0.4, [(1, 1.0, 1.0), (2.0, 0.2, 0.4)], 0.09, 0.002), 1.0)], 0.4)

for name, x in sounds.items():
    finish_like(x, f'zulip-{name}.wav', REF)
