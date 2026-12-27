"""효과음·환경음을 만든다: 코드로 합성한 소리 + Kenney CC0 소리를 다듬은 것.

ElevenLabs 크레딧이 다시 채워지기 전(2026-12-15)에 소리 자리를 채우는 첫 판이다. 나중에 더 나은 소리로
바꿀 때는 같은 id 의 파일만 덮어쓰면 된다(data/audio_manifest.csv).
모든 소리는 이 프로젝트가 만든 것(합성)이거나 Kenney 의 CC0 소리라 출처 표시 없이 쓸 수 있다.

  python3 tools/audio/make_sfx.py [--kenney /home/claude/ext] [--only id,id] [--preview /tmp/sfx]
Kenney 소리는 KenneyNL/Starter-Kit-3D-Platformer, -City-Builder, -FPS 저장소의 sounds/ (README: CC0).
"""
import argparse
import csv
import os
import subprocess
import sys

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio")
RNG = np.random.default_rng(7)


# ---------------------------------------------------------------- 기본 도구

def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(dur):
    return RNG.standard_normal(int(dur * SR))


def pink(dur):
    n = int(dur * SR)
    w = np.fft.rfft(RNG.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = f[1]
    return np.fft.irfft(w / np.sqrt(f), n)


def brown(dur):
    x = np.cumsum(RNG.standard_normal(int(dur * SR)))
    return signal.sosfilt(signal.butter(1, 20, "hp", fs=SR, output="sos"), x)


def lp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, min(f, SR / 2 - 100), "lp", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, "hp", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, min(hi, SR / 2 - 100)], "bp", fs=SR, output="sos"), x)


def env_exp(dur, decay, attack=0.002):
    t = t_axis(dur)
    e = np.exp(-t / decay)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return e * a


def place(dst, src, at):
    i = int(at * SR)
    if i >= len(dst):
        return dst
    n = min(len(src), len(dst) - i)
    dst[i:i + n] += src[:n]
    return dst


def mix(*xs):
    """길이가 다른 소리를 앞에 맞춰 더한다"""
    n = max(len(x) for x in xs)
    out = np.zeros(n)
    for x in xs:
        out[: len(x)] += x
    return out


def silence(dur):
    return np.zeros(int(dur * SR))


def modes(dur, freqs, decays, amps, attack=0.0008, jitter=0.0):
    """감쇠하는 사인 여러 개(나무·쇠·돌의 울림)"""
    t = t_axis(dur)
    out = np.zeros_like(t)
    for f, d, a in zip(freqs, decays, amps):
        f2 = f * (1 + RNG.uniform(-jitter, jitter))
        out += a * np.sin(2 * np.pi * f2 * t + RNG.uniform(0, 6.28)) * np.exp(-t / d)
    return out * np.clip(t / attack, 0, 1)


def click(dur=0.004, lo=1500, hi=9000):
    return bp(noise(dur), lo, hi) * env_exp(dur, dur / 3)


def grains(dur, count, lo, hi, gdur=(0.004, 0.015), density_decay=None, amp=(0.3, 1.0)):
    """잘게 부서지는 소리(흙 부스러기, 잎 바스락)"""
    out = silence(dur)
    for _ in range(count):
        if density_decay:
            at = min(RNG.exponential(density_decay), dur - 0.02)
        else:
            at = RNG.uniform(0, dur - 0.02)
        g = RNG.uniform(*gdur)
        f0 = RNG.uniform(lo, hi)
        s = bp(noise(g), f0 * 0.7, f0 * 1.4) * env_exp(g, g / 3, 0.0005) * RNG.uniform(*amp)
        place(out, s, at)
    return out


def bubble(f0, dur=0.03, rise=1.8, amp=1.0):
    """물방울: 올라가는 짧은 사인"""
    t = t_axis(dur)
    f = f0 * (1 + rise * t / dur)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return amp * np.sin(ph) * np.exp(-t / (dur / 3)) * np.clip(t / 0.001, 0, 1)


def sweep_noise(dur, centers, width_oct=1.0, shape=None):
    """시간에 따라 가운데 주파수가 바뀌는 잡음(바람 가르는 소리)"""
    n = int(dur * SR)
    x = RNG.standard_normal(n)
    f, tt, z = signal.stft(x, SR, nperseg=1024)
    tc = np.interp(tt, np.linspace(0, dur, len(centers)), centers)
    lf = np.log2(np.maximum(f, 1))[:, None]
    g = np.exp(-0.5 * ((lf - np.log2(tc)[None, :]) / (width_oct / 2)) ** 2)
    _, y = signal.istft(z * g, SR, nperseg=1024)
    y = y[:n]
    if shape is not None:
        y *= np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(shape)), shape)
    return y


def room(x, size=0.18, wet=0.12, damp=4000):
    """아주 작은 방 울림(마른 합성 소리를 조금 부드럽게)"""
    ir = noise(size) * env_exp(size, size / 5)
    ir = lp(ir, damp)
    ir /= np.max(np.abs(ir)) + 1e-9
    y = signal.fftconvolve(x, ir)[: len(x) + int(size * SR)]
    y = y / (np.max(np.abs(y)) + 1e-9) * np.max(np.abs(x))
    out = np.zeros(len(y))
    out[: len(x)] += x * (1 - wet)
    out += y * wet
    return out


def fade(x, fin=0.002, fout=0.02):
    n = len(x)
    a, b = min(int(fin * SR), n // 2), min(int(fout * SR), n // 2)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def trim(x, thresh_db=-60):
    """끝의 거의 들리지 않는 꼬리를 잘라 파일을 줄인다"""
    th = np.max(np.abs(x)) * 10 ** (thresh_db / 20)
    idx = np.where(np.abs(x) > th)[0]
    if len(idx) == 0:
        return x
    return fade(x[: idx[-1] + int(0.01 * SR)].copy(), 0.0, 0.01)


def norm(x, peak_db=-3.0):
    return x / (np.max(np.abs(x)) + 1e-9) * 10 ** (peak_db / 20)


# ---------------------------------------------------------------- Kenney CC0

def load_ext(path, sr=SR):
    """ffmpeg 로 모노 44.1kHz float 로 읽는다"""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def slice_steps(x, min_gap=0.12):
    """걷는 소리 묶음에서 발소리 하나씩 잘라낸다(에너지가 올라가는 곳)"""
    e = np.convolve(np.abs(x), np.ones(256) / 256, "same")
    th = np.max(e) * 0.18
    on = np.where((e[1:] > th) & (e[:-1] <= th))[0]
    starts = []
    last = -1e9
    for i in on:
        if i - last >= min_gap * SR:
            starts.append(i)
            last = i
    steps = []
    for k, i in enumerate(starts):
        # 다음 발소리가 시작되기 전에서 끊는다(안 그러면 끝에 다음 발소리 머리가 붙는다)
        end = i + int(0.22 * SR)
        if k + 1 < len(starts):
            end = min(end, starts[k + 1] - int(0.01 * SR))
        s = x[max(0, i - int(0.005 * SR)): end].copy()
        if len(s) < int(0.12 * SR):
            continue
        steps.append(trim(fade(s, 0.002, 0.04)))
    return steps


# ---------------------------------------------------------------- 소리 만들기(합성)

def sfx_tool_swing():
    d = 0.3
    w = sweep_noise(d, [500, 1400, 1800, 900], 1.2, [0, 0.4, 1.0, 0.6, 0.1, 0])
    return norm(fade(w, 0.01, 0.05), -10)


def soil_thump(d=0.14, f0=95):
    t = t_axis(d)
    f = f0 * (1 - 0.35 * t / d)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_exp(d, 0.035)
    thud = lp(noise(d), 700) * env_exp(d, 0.03)
    return body * 0.8 + thud * 0.6


def sfx_hoe_till():
    d = 0.45
    x = silence(d)
    place(x, click(0.003, 800, 4000) * 0.5, 0)
    place(x, soil_thump(), 0)
    place(x, grains(0.38, 26, 900, 3800, (0.004, 0.014), density_decay=0.09, amp=(0.08, 0.35)), 0.02)
    return norm(trim(room(x, 0.12, 0.1)), -2)


def sfx_hoe_till_rock():
    d = 0.45
    x = silence(d)
    place(x, soil_thump() * 0.7, 0)
    place(x, modes(0.3, [2150, 3420, 5230], [0.06, 0.04, 0.025], [0.5, 0.35, 0.2], jitter=0.03), 0.004)
    place(x, grains(0.3, 12, 1500, 5000, density_decay=0.06, amp=(0.05, 0.25)), 0.01)
    return norm(trim(room(x, 0.12, 0.12)), -2)


def sfx_water_pour():
    d = 1.15
    x = silence(d)
    hiss = bp(noise(d), 2200, 9000) * np.interp(t_axis(d), [0, 0.12, 0.85, 1.15], [0, 0.18, 0.15, 0])
    x += hiss
    for _ in range(95):
        at = RNG.uniform(0.04, 0.95)
        place(x, bubble(RNG.uniform(900, 3200), RNG.uniform(0.012, 0.03), RNG.uniform(0.8, 2.5), RNG.uniform(0.08, 0.35)), at)
    x += lp(noise(d), 500) * 0.05 * np.interp(t_axis(d), [0, 0.2, 0.9, 1.15], [0, 1, 1, 0])
    return norm(fade(room(x, 0.15, 0.15)), -10)


def sfx_water_refill():
    d = 0.9
    x = silence(d)
    gurgle = lp(noise(d), 1400) * (0.5 + 0.5 * np.sin(2 * np.pi * 7 * t_axis(d))) * np.interp(t_axis(d), [0, 0.1, 0.7, 0.9], [0, 0.35, 0.3, 0])
    x += gurgle
    for k in range(40):
        at = RNG.uniform(0.02, 0.75)
        base = 350 + 700 * at / 0.75
        place(x, bubble(RNG.uniform(base * 0.8, base * 1.3), RNG.uniform(0.02, 0.05), RNG.uniform(1.0, 2.2), RNG.uniform(0.15, 0.5)), at)
    return norm(fade(room(x, 0.2, 0.2)), -4)


def tin_hit(a=1.0):
    return modes(0.25, [1230, 2870, 4710, 6620], [0.05, 0.035, 0.025, 0.015], [0.5, 0.4, 0.25, 0.12], jitter=0.04) * a


def sfx_water_empty():
    d = 0.6
    x = silence(d)
    for at, a in [(0.0, 1.0), (0.09, 0.7), (0.17, 0.5)]:
        place(x, tin_hit(a), at)
    place(x, bubble(1500, 0.03, 1.2, 0.3), 0.36)
    place(x, bubble(1800, 0.025, 1.0, 0.2), 0.5)
    return norm(trim(room(x, 0.15, 0.15)), -6)


def wood_knock(f0=210, a=1.0, d=0.3, ring=1.0):
    dec = [0.09 * ring, 0.05 * ring, 0.03 * ring, 0.015 * ring]
    return modes(d, [f0, f0 * 1.93, f0 * 3.4, f0 * 5.5], dec, [1.0, 0.55, 0.3, 0.15], jitter=0.02) * a


def sfx_axe_chop():
    d = 0.4
    x = silence(d)
    place(x, click(0.004, 1500, 8000), 0)
    place(x, wood_knock(230), 0.001)
    place(x, lp(noise(0.08), 2500) * env_exp(0.08, 0.015) * 0.5, 0)
    place(x, grains(0.2, 8, 1800, 5000, density_decay=0.04, amp=(0.05, 0.2)), 0.01)
    return norm(trim(room(x, 0.15, 0.12)), -2)


def creak(d=0.7, f0=95):
    """마찰 삐걱: 불규칙한 펄스를 나무 울림에 통과"""
    x = silence(d)
    t = 0.0
    while t < d - 0.02:
        period = 1.0 / (f0 * (1 + 0.25 * np.sin(2 * np.pi * 1.3 * t)) * RNG.uniform(0.9, 1.1))
        place(x, np.array([1.0, -0.6, 0.2]), t)
        t += period
    y = signal.lfilter([1], [1, -0.97], x)
    y = bp(y, 300, 3000)
    out = np.zeros_like(y)
    for f in (420, 760, 1300):
        b, a = signal.iirpeak(f, 8, SR)
        out += signal.lfilter(b, a, y)
    return out * np.interp(t_axis(d), [0, 0.1, d - 0.15, d], [0, 1, 0.8, 0])


def rustle(d, lo=1800, hi=7000, count=160, amp=1.0):
    return grains(d, count, lo, hi, (0.006, 0.025), amp=(0.1 * amp, 0.5 * amp)) + bp(noise(d), lo, hi) * 0.04 * amp


def sfx_tree_fall():
    d = 1.8
    x = silence(d)
    place(x, creak(0.75) * 0.6, 0)
    place(x, rustle(0.6) * np.interp(t_axis(0.6), [0, 0.2, 0.6], [0.2, 1, 0.3]), 0.7)
    th = mix(soil_thump(0.4, 70) * 1.4, lp(noise(0.4), 300) * env_exp(0.4, 0.08) * 0.8)
    place(x, th, 1.25)
    place(x, rustle(0.4, count=60) * 0.5, 1.27)
    return norm(trim(room(x, 0.3, 0.2)), -2)


def stone_ring(a=1.0):
    return modes(0.35, [1830, 2960, 4340, 6120, 7900], [0.08, 0.06, 0.04, 0.025, 0.015], [0.6, 0.5, 0.35, 0.2, 0.1], jitter=0.03) * a


def sfx_pickaxe_hit():
    d = 0.45
    x = silence(d)
    place(x, click(0.003, 2000, 12000), 0)
    place(x, stone_ring(), 0.001)
    place(x, grains(0.25, 14, 2000, 7000, density_decay=0.05, amp=(0.05, 0.25)), 0.01)
    return norm(trim(room(x, 0.15, 0.12)), -2)


def sfx_rock_break():
    d = 0.75
    x = silence(d)
    place(x, click(0.006, 1000, 10000) * 1.2, 0)
    place(x, stone_ring(0.6), 0.002)
    place(x, lp(noise(0.12), 1800) * env_exp(0.12, 0.03), 0)
    place(x, soil_thump(0.25, 75) * 0.6, 0.01)
    for _ in range(22):
        at = RNG.exponential(0.12)
        if at < d - 0.1:
            place(x, modes(0.08, [RNG.uniform(2500, 6000)], [0.012], [RNG.uniform(0.05, 0.25)]), at + 0.03)
    place(x, grains(0.6, 50, 1200, 6000, density_decay=0.14, amp=(0.05, 0.3)), 0.02)
    return norm(trim(room(x, 0.2, 0.15)), -2)


def sfx_scythe_swish():
    d = 0.35
    w = sweep_noise(d, [1500, 3500, 4500, 2500], 1.0, [0, 0.5, 1, 0.5, 0])
    return norm(fade(mix(w, rustle(d, count=40) * 0.6), 0.01, 0.05), -6)


def sfx_bush_rustle():
    d = 0.45
    x = rustle(d, 1500, 6500, 120) * np.interp(t_axis(d), [0, 0.08, 0.3, 0.45], [0.2, 1, 0.6, 0])
    return norm(fade(room(x, 0.12, 0.1)), -6)


def bell(f0, d=1.2, a=1.0):
    return modes(d, [f0, f0 * 2.76, f0 * 5.4, f0 * 8.93], [0.5, 0.25, 0.12, 0.06], [1.0, 0.4, 0.2, 0.08]) * a


def marimba(f0, d=0.6, a=1.0):
    return modes(d, [f0, f0 * 3.93, f0 * 9.2], [0.35, 0.08, 0.03], [1.0, 0.25, 0.06], attack=0.002) * a


def glock(f0, d=0.8, a=1.0):
    return modes(d, [f0, f0 * 2.76, f0 * 5.4], [0.45, 0.15, 0.06], [1.0, 0.3, 0.1]) * a


def note(n):
    """MIDI 번호 → 주파수"""
    return 440.0 * 2 ** ((n - 69) / 12)


def sfx_tool_upgrade():
    d = 1.4
    x = silence(d)
    place(x, modes(1.0, [880, 2310, 3980, 5650], [0.6, 0.35, 0.2, 0.1], [1, 0.5, 0.3, 0.15]), 0)
    for i, n in enumerate([84, 88, 91, 96]):
        place(x, glock(note(n), 0.8, 0.35), 0.18 + i * 0.07)
    return norm(trim(room(x, 0.4, 0.25)), -3)


# 발소리
def step(kind, k):
    d = 0.22
    x = silence(d)
    if kind == "grass":
        place(x, lp(noise(0.06), 900) * env_exp(0.06, 0.012) * 0.6, 0)
        place(x, grains(0.16, 18, 1800, 6000, (0.004, 0.012), density_decay=0.04, amp=(0.05, 0.25)), 0.005)
    elif kind == "dirt":
        place(x, soil_thump(0.1, 85) * 0.5, 0)
        place(x, grains(0.15, 14, 700, 2600, (0.004, 0.012), density_decay=0.035, amp=(0.08, 0.35)), 0.004)
    elif kind == "stone":
        place(x, click(0.003, 1500, 7000) * 0.8, 0)
        place(x, modes(0.12, [RNG.uniform(1100, 1500), RNG.uniform(2300, 2900)], [0.02, 0.012], [0.3, 0.15]), 0.001)
        place(x, lp(noise(0.05), 1500) * env_exp(0.05, 0.01) * 0.5, 0)
        place(x, grains(0.1, 6, 2500, 7000, density_decay=0.02, amp=(0.03, 0.12)), 0.004)
    else:  # wood
        place(x, wood_knock(RNG.uniform(150, 190), 0.6, 0.2), 0)
        place(x, click(0.003, 800, 4000) * 0.4, 0)
    return norm(trim(fade(x, 0.001, 0.03)), -6 if kind != "stone" else -7)


# UI
def ui_click():
    return norm(trim(mix(wood_knock(1150, 1.0, 0.08, 0.25), click(0.002, 2000, 8000) * 0.3)), -8)


def ui_hover():
    return norm(trim(mix(modes(0.05, [2900, 5100], [0.008, 0.005], [1, 0.4]), click(0.002, 3000, 9000) * 0.2)), -20)


def paper_rustle(d, count=60, amp=1.0):
    return grains(d, count, 1500, 9000, (0.003, 0.02), amp=(0.1 * amp, 0.6 * amp)) + bp(noise(d), 2000, 9000) * 0.05 * amp


def ui_open():
    d = 0.32
    x = silence(d)
    place(x, paper_rustle(0.25) * np.interp(t_axis(0.25), [0, 0.05, 0.25], [0.3, 1, 0]), 0)
    place(x, lp(noise(0.05), 600) * env_exp(0.05, 0.012) * 0.6, 0.15)
    return norm(trim(room(x, 0.1, 0.1)), -9)


def ui_close():
    d = 0.3
    x = silence(d)
    place(x, lp(noise(0.05), 600) * env_exp(0.05, 0.012) * 0.7, 0)
    place(x, paper_rustle(0.18, 30) * np.interp(t_axis(0.18), [0, 0.04, 0.18], [1, 0.6, 0]), 0.02)
    return norm(trim(room(x, 0.1, 0.1)), -10)


def ui_error():
    d = 0.35
    x = silence(d)
    place(x, wood_knock(260, 1.0, 0.15), 0)
    place(x, wood_knock(220, 0.8, 0.15), 0.11)
    return norm(trim(lp(x, 2500)), -8)


def ui_notify():
    d = 0.9
    x = silence(d)
    place(x, marimba(note(76)), 0)
    place(x, marimba(note(81)), 0.12)
    return norm(trim(room(x, 0.3, 0.2)), -8)


def ui_quest_done():
    d = 1.6
    x = silence(d)
    for i, n in enumerate([72, 76, 79, 84]):
        place(x, marimba(note(n), 0.8), i * 0.09)
    for i, n in enumerate([96, 100, 103]):
        place(x, glock(note(n), 0.9, 0.25), 0.36 + i * 0.06)
    return norm(trim(room(x, 0.4, 0.22)), -5)


def ui_save():
    d = 0.6
    x = silence(d)
    for i in range(3):
        s = bp(noise(0.06), 2500, 7000) * np.interp(t_axis(0.06), [0, 0.01, 0.06], [0, 1, 0]) * 0.5
        place(x, s, i * 0.08)
    place(x, mix(lp(noise(0.08), 500) * env_exp(0.08, 0.02), soil_thump(0.1, 110) * 0.3), 0.32)
    return norm(trim(room(x, 0.12, 0.1)), -10)


def ui_dialog_blip():
    return norm(trim(mix(modes(0.06, [1250, 2600], [0.012, 0.006], [1, 0.25]), click(0.002, 1500, 5000) * 0.15)), -14)


def ui_purchase(coin):
    d = 0.9
    x = silence(d)
    place(x, coin * 0.7, 0)
    place(x, bell(note(91), 0.8, 0.5), 0.05)
    return norm(trim(room(x, 0.25, 0.15)), -6)


# 작물
def sfx_seed_plant():
    d = 0.3
    x = silence(d)
    place(x, lp(noise(0.05), 700) * env_exp(0.05, 0.01) * 0.6, 0)
    place(x, grains(0.2, 10, 800, 3000, density_decay=0.04, amp=(0.05, 0.25)), 0.005)
    place(x, lp(noise(0.05), 600) * env_exp(0.05, 0.01) * 0.5, 0.11)
    return norm(trim(room(x, 0.1, 0.08)), -8)


def pop(f0=650, f1=230, d=0.06, a=1.0):
    t = t_axis(d)
    f = f0 * (f1 / f0) ** (t / d)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / (d / 3)) * a


def sfx_harvest_pop():
    d = 0.45
    x = silence(d)
    place(x, grains(0.08, 12, 700, 2500, amp=(0.05, 0.2)), 0)
    place(x, pop(), 0.07)
    place(x, grains(0.3, 18, 900, 3500, density_decay=0.07, amp=(0.04, 0.2)), 0.09)
    return norm(trim(room(x, 0.12, 0.1)), -4)


def sfx_drum_deong():
    """축제 북 "덩": 낮은 가죽 울림(음이 살짝 떨어진다) + 채가 닿는 소리."""
    d = 0.9
    t = t_axis(d)
    f = 78 + 34 * np.exp(-t / 0.045)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.22)
    skin = modes(d, [168, 236, 305], [0.12, 0.08, 0.06], [0.35, 0.2, 0.12])
    x = mix(body, skin)
    place(x, lp(noise(0.03), 1400) * env_exp(0.03, 0.007) * 0.5, 0)
    return norm(trim(room(x, 0.3, 0.14)), -5)


def sfx_drum_tak():
    """축제 북테 "딱": 짧은 나무 소리."""
    d = 0.25
    x = modes(d, [820, 1370, 2240], [0.035, 0.022, 0.012], [1.0, 0.5, 0.25])
    place(x, bp(noise(0.012), 1500, 6000) * env_exp(0.012, 0.003) * 0.6, 0)
    return norm(trim(room(x, 0.2, 0.12)), -9)


def sfx_spit():
    """수박씨 "퉤": 입술 터지는 소리 + 짧은 바람."""
    d = 0.22
    x = silence(d)
    place(x, pop(420, 190, 0.04, 0.7), 0)
    w = bp(noise(0.1), 900, 5200) * env_exp(0.1, 0.022)
    place(x, w * 0.7, 0.012)
    return norm(trim(room(x, 0.08, 0.06)), -7)


def _lantern(n):
    """소원 등이 떠오르는 소리: 작은 종 두 음과 숨 같은 바람. 5음계의 n 번째 음."""
    f = note([74, 76, 79, 81, 83, 86][n])
    d = 1.6
    x = mix(glock(f, d, 0.7), glock(f * 1.5, d, 0.22))
    t = t_axis(0.7)
    place(x, bp(noise(0.7), 500, 1600) * np.sin(np.pi * t / 0.7) ** 2 * 0.05, 0)
    return norm(trim(room(x, 0.45, 0.3)), -12)


def sfx_eat():
    """작물을 두 번 베어 무는 소리: 아삭한 알갱이 + 낮은 턱 울림, 끝에 꿀꺽."""
    d = 0.75
    x = silence(d)
    for at, a in ((0.0, 1.0), (0.24, 0.8)):
        place(x, grains(0.09, 26, 1800, 6500, gdur=(0.002, 0.008), density_decay=0.03, amp=(0.2, 0.9)) * a, at)
        place(x, lp(noise(0.06), 400) * env_exp(0.06, 0.015) * 0.7 * a, at)
    place(x, bubble(260, 0.08, rise=1.5, amp=0.35), 0.55)
    return norm(trim(room(x, 0.08, 0.06)), -9)


def sfx_harvest_leafy():
    d = 0.45
    x = silence(d)
    place(x, rustle(0.25, count=50) * 0.7, 0)
    place(x, pop(700, 300, 0.05, 0.8), 0.1)
    return norm(trim(room(x, 0.12, 0.1)), -5)


def sfx_crop_grow():
    d = 0.5
    x = silence(d)
    place(x, pop(500, 900, 0.05, 0.6), 0)
    for i, n in enumerate([91, 95]):
        place(x, glock(note(n), 0.4, 0.2), 0.03 + i * 0.05)
    return norm(trim(room(x, 0.2, 0.15)), -10)


def sfx_item_pickup():
    d = 0.25
    x = silence(d)
    place(x, pop(520, 980, 0.08, 1.0), 0)
    place(x, marimba(note(84), 0.2, 0.25), 0.04)
    return norm(trim(x), -8)


def sfx_shipping_bin():
    d = 0.5
    x = silence(d)
    place(x, wood_knock(150, 1.0, 0.35), 0)
    place(x, wood_knock(290, 0.4, 0.2), 0.06)
    place(x, lp(noise(0.08), 800) * env_exp(0.08, 0.02) * 0.6, 0)
    return norm(trim(room(x, 0.2, 0.15)), -4)


def sfx_crop_wither():
    d = 0.6
    x = rustle(d, 1200, 4500, 70) * np.interp(t_axis(d), [0, 0.1, 0.6], [0.3, 1, 0])
    x = lp(x, 3500)
    return norm(fade(room(x, 0.15, 0.12)), -10)


# 자연
def sfx_door_open():
    d = 0.9
    x = silence(d)
    place(x, mix(modes(0.1, [1900, 3300], [0.015, 0.01], [0.6, 0.3]), click(0.003) * 0.4), 0)
    place(x, creak(0.6, 140) * 0.35, 0.1)
    return norm(trim(room(x, 0.25, 0.2)), -6)


def sfx_door_close():
    d = 0.6
    x = silence(d)
    place(x, mix(wood_knock(120, 1.0, 0.4), lp(noise(0.1), 500) * env_exp(0.1, 0.03)), 0)
    place(x, mix(modes(0.1, [1900, 3300], [0.015, 0.01], [0.5, 0.25]), click(0.003) * 0.3), 0.09)
    return norm(trim(room(x, 0.25, 0.2)), -4)


def sfx_bed_sleep():
    d = 1.2
    x = lp(pink(d), 2500) * np.interp(t_axis(d), [0, 0.3, 0.8, 1.2], [0, 1, 0.6, 0]) * 0.6
    x = mix(x, lp(rustle(d, 800, 3500, 80), 3000) * 0.5)
    return norm(fade(room(x, 0.3, 0.2)), -12)


def chirp(f0, f1, d=0.08, a=1.0):
    t = t_axis(d)
    f = np.interp(t, [0, d * 0.4, d], [f0, f1, f0 * 0.9])
    vib = 1 + 0.03 * np.sin(2 * np.pi * 45 * t)
    return np.sin(2 * np.pi * np.cumsum(f * vib) / SR) * np.sin(np.pi * t / d) ** 2 * a


def sfx_bird_chirp():
    d = 0.7
    x = silence(d)
    at = 0.0
    for i in range(RNG.integers(3, 6)):
        f0 = RNG.uniform(2800, 4200)
        place(x, chirp(f0, f0 * RNG.uniform(1.2, 1.5), RNG.uniform(0.05, 0.09), RNG.uniform(0.5, 1)), at)
        at += RNG.uniform(0.07, 0.13)
    return norm(trim(room(x, 0.3, 0.25)), -10)


def sfx_rooster():
    # 멀리서 들리는 수탉 대신 아침 새 지저귐(합성 수탉은 어색해서 쓰지 않는다)
    return sfx_bird_chirp()


def sfx_splash_small():
    d = 0.6
    x = silence(d)
    place(x, bp(noise(0.15), 800, 6000) * env_exp(0.15, 0.04), 0)
    for _ in range(14):
        place(x, bubble(RNG.uniform(600, 2000), RNG.uniform(0.02, 0.05), 1.5, RNG.uniform(0.1, 0.4)), RNG.uniform(0.03, 0.4))
    return norm(trim(room(x, 0.2, 0.2)), -6)


def sfx_chest_open():
    """걸쇠가 풀리는 딸깍(누르자마자) → 경첩 삐걱 → 뚜껑이 뒤로 닿는 소리"""
    d = 0.6
    x = silence(d)
    place(x, click(0.004, 1200, 6000) * 0.5, 0)
    place(x, wood_knock(300, 0.7, 0.2), 0.0)
    place(x, norm(creak(0.22, 160), -10), 0.04)
    place(x, wood_knock(170, 0.8, 0.3), 0.24)
    return norm(trim(room(x, 0.2, 0.15)), -5)


def sfx_mailbox():
    """작은 나무 우체통 뚜껑: 톡 열리고 짧게 삐걱, 종이 스치는 소리"""
    d = 0.5
    x = silence(d)
    place(x, click(0.003, 1500, 7000) * 0.4, 0)
    place(x, wood_knock(420, 0.8, 0.18), 0.0)
    place(x, norm(creak(0.14, 230), -14), 0.05)
    place(x, wood_knock(330, 0.45, 0.2), 0.17)
    place(x, bp(noise(0.16), 2500, 8000) * env_exp(0.16, 0.05) * 0.12, 0.24)
    return norm(trim(room(x, 0.15, 0.12)), -6)


# ---------------------------------------------------------------- 주민 목소리(말이 아닌 짧은 웅얼거림)
# 배음을 더해 만들고 모음의 울림(포먼트)으로 세기를 정한다. 높이는 주민마다 게임에서 바꾼다(NpcData.voice_pitch).

VOWELS = {  # 울림 세 곳의 주파수(Hz)와 전체 세기
    "a": ((860, 1350, 2850), 1.0), "e": ((520, 2050, 2900), 0.95), "i": ((330, 2550, 3300), 0.85),
    "o": ((480, 880, 2700), 1.0), "u": ((360, 820, 2600), 0.9), "m": ((270, 1050, 2300), 0.5),
}


def voice(seq, pitch, d, breath=0.02, peak=-8.0):
    """seq: [(때 0~1, 모음)…], pitch: [(때 0~1, Hz)…]. 사이는 부드럽게 잇는다."""
    t = t_axis(d)
    u = t / d
    ease = lambda pts: np.interp(u, [p[0] for p in pts], [p[1] for p in pts])
    f0 = ease(pitch) * (1.0 + 0.012 * np.sin(2 * np.pi * 5.5 * t))
    phase = 2 * np.pi * np.cumsum(f0) / SR
    formants = [ease([(at, VOWELS[v][0][k]) for at, v in seq]) for k in range(3)]
    level = ease([(at, VOWELS[v][1]) for at, v in seq])
    x = np.zeros(len(t))
    for k in range(1, 40):
        f = f0 * k
        if np.min(f) > 6500:
            break
        amp = np.zeros(len(t))
        for F, bw, g in zip(formants, (110, 150, 220), (1.0, 0.5, 0.22)):
            amp += g / (1.0 + ((f - F) / bw) ** 2)
        # 목청의 울림은 높은 배음일수록 약하다
        x += np.sin(phase * k) * (amp + 0.02) / (1.0 + (f / 700.0) ** 1.1) * (f < 6500)
    x = x * level
    if breath > 0:
        x += bp(noise(d), 1200, 5000)[: len(x)] * breath * np.max(np.abs(x))
    a = min(0.018, d * 0.2)
    r = min(0.09, d * 0.45)
    env = np.minimum(np.clip(t / a, 0, 1), np.clip((d - t) / r, 0, 1))
    return norm(x * (0.5 - 0.5 * np.cos(np.pi * env)), peak)


def vo_syllable(v):
    """대화 글이 찍힐 때 나는 한 글자"""
    return lambda: voice([(0, v), (1, v)], [(0, 262), (0.3, 270), (1, 250)], 0.085, 0.015, -12.0)


def vo_laugh():
    x = silence(0.62)
    for i, (f, g) in enumerate([(300, 1.0), (285, 0.85), (262, 0.6)]):
        place(x, voice([(0, "a"), (1, "e")], [(0, f), (1, f * 0.88)], 0.15, 0.08, -8.0) * g, i * 0.19)
    return norm(x, -9)


VOICES = {
    "vo_npc_hey": lambda: voice([(0, "e"), (0.45, "e"), (1, "i")], [(0, 255), (0.5, 330), (1, 315)], 0.3, peak=-9),
    "vo_npc_yay": lambda: voice([(0, "i"), (0.25, "a"), (0.7, "e"), (1, "i")], [(0, 290), (0.45, 420), (1, 380)], 0.46, peak=-12),
    "vo_npc_oh": lambda: voice([(0, "o"), (1, "u")], [(0, 330), (0.25, 350), (1, 250)], 0.34, peak=-12),
    "vo_npc_hmm": lambda: voice([(0, "m"), (1, "m")], [(0, 235), (0.5, 220), (1, 262)], 0.42, 0.005, -16),
    "vo_npc_huh": lambda: voice([(0, "a"), (1, "m")], [(0, 235), (1, 345)], 0.26, 0.04, -9),
    "vo_npc_sigh": lambda: voice([(0, "a"), (1, "u")], [(0, 265), (1, 175)], 0.55, 0.22, -13),
    "vo_player_yawn": lambda: voice([(0, "a"), (0.6, "o"), (1, "u")], [(0, 210), (0.35, 290), (1, 160)], 1.0, 0.15, -13),
    "vo_npc_laugh": vo_laugh,
    **{f"vo_say_{v}": vo_syllable(v) for v in "aeiou"},
}


# ---------------------------------------------------------------- 환경음(이음매 없이 반복)

def loopable(x, xfade=1.5):
    """끝을 처음과 겹쳐 이음매 없이 반복되게 한다. 결과는 xfade 만큼 짧다.
    y 의 처음은 x 의 처음에서 x 의 꼬리(길이 밖 부분)로 서서히 넘어가므로, y 의 끝(x[L-1]) 다음에 y[0](=x[L])가 이어진다."""
    n = int(xfade * SR)
    L = len(x) - n
    y = x[:L].copy()
    w = np.linspace(0, 1, n)
    y[:n] = x[:n] * w + x[L:L + n] * (1 - w)
    return y


def crickets(d, count=3, base=4300):
    x = silence(d)
    t = t_axis(d)
    for c in range(count):
        f = base * RNG.uniform(0.9, 1.15)
        rate = RNG.uniform(2.2, 3.6)  # 한 번 울고 쉬는 주기(초당)
        pulses = RNG.integers(3, 6)
        gate = np.zeros_like(t)
        start = RNG.uniform(0, 1 / rate)
        k = start
        while k < d:
            for p in range(pulses):
                a = int((k + p * 0.018) * SR)
                b = min(a + int(0.011 * SR), len(gate))
                if a < len(gate):
                    gate[a:b] = np.sin(np.linspace(0, np.pi, b - a))
            k += 1 / rate * RNG.uniform(0.85, 1.15)
        swell = 0.6 + 0.4 * np.sin(2 * np.pi * RNG.uniform(0.02, 0.06) * t + RNG.uniform(0, 6))
        x += np.sin(2 * np.pi * f * t) * gate * swell * RNG.uniform(0.15, 0.35)
    return x


def wind(d, level=1.0):
    t = t_axis(d)
    w = lp(pink(d), 900) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.07 * t) * np.sin(2 * np.pi * 0.031 * t + 1))
    return hp(w, 60) * level


def amb_night():
    d = 32.0
    x = mix(crickets(d + 1.5, 4), wind(d + 1.5, 0.5))
    return norm(loopable(x), -14)


def amb_evening(birds):
    d = 32.0
    b = lp(birds[: int((d + 1.5) * SR)], 6000) * 0.45
    x = mix(b, crickets(d + 1.5, 2) * 0.6, wind(d + 1.5, 0.35))
    return norm(loopable(x), -14)


def amb_rain():
    d = 24.0
    n = d + 1.5
    x = mix(lp(pink(n), 7000) * 0.55, lp(brown(n), 400) * 0.02)
    drops = silence(n)
    for _ in range(int(n * 70)):
        place(drops, bubble(RNG.uniform(1500, 5000), RNG.uniform(0.006, 0.015), 0.5, RNG.uniform(0.02, 0.1)), RNG.uniform(0, n - 0.05))
    x = mix(x / np.max(np.abs(x)), drops * 0.6)
    return norm(loopable(x), -12)


def amb_town(birds):
    d = len(birds) / SR
    fountain = bp(noise(d), 600, 5000) * 0.18
    for _ in range(int(d * 25)):
        place(fountain, bubble(RNG.uniform(500, 1800), RNG.uniform(0.02, 0.05), 1.2, RNG.uniform(0.05, 0.2)), RNG.uniform(0, d - 0.1))
    x = mix(birds / np.max(np.abs(birds)), lp(fountain, 4000) * 0.5)
    return norm(loopable(x), -13)


def amb_indoor():
    d = 20.0
    x = mix(lp(brown(d + 1.5), 300) * 0.05, lp(pink(d + 1.5), 1200) * 0.01)
    return norm(loopable(x), -30)


# ---------------------------------------------------------------- 저장

def write_wav(rel, x, sr=SR):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    y = np.clip(x, -1, 1)
    wavfile.write(path, sr, (y * 32767).astype(np.int16))
    return path


def write_ogg(rel, x, quality=3):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp.wav"
    wavfile.write(tmp, SR, (np.clip(x, -1, 1) * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-ac", "1", "-ar", "32000", "-c:a", "libvorbis", "-q:a", str(quality), path], check=True)
    os.remove(tmp)
    return path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kenney", default="/home/claude/ext")
    ap.add_argument("--only", default="")
    ap.add_argument("--preview", default="")
    args = ap.parse_args()
    k = args.kenney
    only = set(filter(None, args.only.split(",")))

    # Kenney 폴더가 없으면(합성한 소리만 --only 로 만들 때) 빈 소리로 둔다.
    load = load_ext if os.path.isdir(k) else (lambda _path: np.tile(np.r_[np.zeros(4000), np.ones(400)], 12))
    kn = {
        "coin": load(f"{k}/Starter-Kit-3D-Platformer/sounds/coin.ogg"),
        "land": load(f"{k}/Starter-Kit-3D-Platformer/sounds/land.ogg"),
        "rotate": load(f"{k}/Starter-Kit-City-Builder/sounds/rotate.ogg"),
        "birds": load(f"{k}/Starter-Kit-City-Builder/sounds/ambience.ogg"),
        "walk_soft": load(f"{k}/Starter-Kit-3D-Platformer/sounds/walking.ogg"),
        "walk_hard": load(f"{k}/Starter-Kit-FPS/sounds/walking.ogg"),
    }
    sfx = {
        "sfx_tool_swing": sfx_tool_swing, "sfx_hoe_till": sfx_hoe_till, "sfx_hoe_till_rock": sfx_hoe_till_rock,
        "sfx_water_pour": sfx_water_pour, "sfx_water_refill": sfx_water_refill, "sfx_water_empty": sfx_water_empty,
        "sfx_axe_chop": sfx_axe_chop, "sfx_tree_fall": sfx_tree_fall, "sfx_pickaxe_hit": sfx_pickaxe_hit,
        "sfx_rock_break": sfx_rock_break, "sfx_scythe_swish": sfx_scythe_swish, "sfx_tool_upgrade": sfx_tool_upgrade,
        "ui_click": ui_click, "ui_hover": ui_hover, "ui_open": ui_open, "ui_close": ui_close,
        "ui_error": ui_error, "ui_notify": ui_notify, "ui_quest_done": ui_quest_done, "ui_save": ui_save,
        "ui_dialog_blip": ui_dialog_blip,
        "ui_hotbar_select": lambda: norm(trim(hp(kn["rotate"], 300)), -12),
        "ui_coins": lambda: norm(trim(kn["coin"]), -8),
        "ui_purchase": lambda: ui_purchase(kn["coin"]),
        "sfx_seed_plant": sfx_seed_plant, "sfx_crop_grow": sfx_crop_grow, "sfx_harvest_pop": sfx_harvest_pop,
        "sfx_harvest_leafy": sfx_harvest_leafy, "sfx_item_pickup": sfx_item_pickup, "sfx_eat": sfx_eat,
        "sfx_item_drop": lambda: norm(trim(kn["land"]), -8),
        "sfx_shipping_bin": sfx_shipping_bin, "sfx_crop_wither": sfx_crop_wither,
        "sfx_door_open": sfx_door_open, "sfx_door_close": sfx_door_close, "sfx_bed_sleep": sfx_bed_sleep,
        "sfx_rooster": sfx_rooster, "sfx_bird_chirp": sfx_bird_chirp, "sfx_bush_rustle": sfx_bush_rustle,
        "sfx_splash_small": sfx_splash_small, "sfx_chest_open": sfx_chest_open, "sfx_mailbox": sfx_mailbox,
        **VOICES,
        "sfx_drum_deong": sfx_drum_deong, "sfx_drum_tak": sfx_drum_tak, "sfx_spit": sfx_spit,
        "sfx_lantern_a": lambda: _lantern(0), "sfx_lantern_b": lambda: _lantern(2), "sfx_lantern_c": lambda: _lantern(4),
    }
    # 발소리: 흙길·풀은 Kenney 부드러운 발소리 + 합성, 돌·나무는 Kenney 딱딱한 발소리
    soft = slice_steps(kn["walk_soft"])
    hard = slice_steps(kn["walk_hard"])
    for i, v in enumerate("abc"):
        sfx[f"sfx_step_grass_{v}"] = (lambda i=i: norm(mix(lp(soft[i % len(soft)], 5000) * 0.6, step("grass", i) * 0.5), -10))
        sfx[f"sfx_step_dirt_{v}"] = (lambda i=i: norm(mix(lp(soft[(i + 1) % len(soft)], 2500) * 0.7, step("dirt", i) * 0.4), -9))
        sfx[f"sfx_step_stone_{v}"] = (lambda i=i: norm(hard[(i * 3) % len(hard)], -11))
        sfx[f"sfx_step_wood_{v}"] = (lambda i=i: norm(mix(lp(hard[(i * 3 + 1) % len(hard)], 2000) * 0.6, step("wood", i) * 0.5), -10))

    made = {}
    for sid, fn in sfx.items():
        if only and sid not in only:
            continue
        made[sid] = write_wav(f"sfx/{sid}.wav", fn())
    amb = {
        "amb_farm_day": lambda: norm(loopable(kn["birds"]), -14),
        "amb_farm_evening": lambda: amb_evening(kn["birds"]),
        "amb_farm_night": amb_night,
        "amb_rain": amb_rain,
        "amb_town_day": lambda: amb_town(kn["birds"]),
        "amb_indoor": amb_indoor,
    }
    for aid, fn in amb.items():
        if only and aid not in only:
            continue
        made[aid] = write_ogg(f"amb/{aid}.ogg", fn())
    # 아침은 낮과 같은 새소리(같은 파일)
    if not only or "amb_farm_morning" in only:
        made["amb_farm_morning"] = made.get("amb_farm_day", os.path.join(OUT, "amb/amb_farm_day.ogg"))

    _update_manifest(made)
    if args.preview:
        _preview(made, args.preview)
    for sid, p in sorted(made.items()):
        print(f"{sid:24s} {os.path.relpath(p, ROOT)} {os.path.getsize(p) // 1024}KB")


def _update_manifest(made):
    path = os.path.join(ROOT, "data", "audio_manifest.csv")
    rows = list(csv.reader(open(path, encoding="utf-8")))
    head = rows[0]
    ci = {c: i for i, c in enumerate(head)}
    for r in rows[1:]:
        sid = r[ci["id"]]
        if sid in made:
            r[ci["file"]] = os.path.relpath(made[sid], OUT)
            r[ci["generator"]] = "kenney_cc0" if sid in ("ui_coins", "sfx_item_drop", "amb_farm_day", "amb_farm_morning") else "synth"
            r[ci["status"]] = "placeholder"
    with open(path, "w", encoding="utf-8", newline="") as f:
        csv.writer(f, lineterminator="\n").writerows(rows)


def _preview(made, folder):
    os.makedirs(folder, exist_ok=True)
    for sid, p in made.items():
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", p, "-t", "6", "-lavfi",
                        f"showspectrumpic=s=400x160:legend=0:scale=log:fscale=log,drawtext=text='{sid}':fontcolor=white:x=4:y=4",
                        os.path.join(folder, sid + ".png")])


if __name__ == "__main__":
    sys.exit(main())
