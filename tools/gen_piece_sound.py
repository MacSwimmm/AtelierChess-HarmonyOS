"""合成真实木质国际象棋棋子落在实木棋盘上的清脆“哒”声（纯 Python，无第三方依赖）

物理声学建模：
1. 接触瞬态（0~3.5ms）：宽带木面撞击脉冲（2.3kHz + 4.1kHz 带通），形成干脆利落的“哒”音头；
2. 硬木棋子模态（0~14ms）：非谐波硬木共振峰快速衰减，带微弱冲击下弯音高，杜绝电子“嘟”声；
3. 棋盘箱体闷响（0~26ms）：165Hz / 315Hz 短促低频，赋予 weighted Staunton 实木棋子的沉稳质感；
4. 吃子音效（piece_capture.wav）：先轻微擦碰移子（0ms）+ 28ms 后厚实有力落盘“哒”。
"""
import math
import random
import struct
import sys
import wave

SR = 44100


def biquad_bandpass(samples, freq, q):
    w0 = 2.0 * math.pi * freq / SR
    alpha = math.sin(w0) / (2.0 * q)
    b0, b1, b2 = alpha, 0.0, -alpha
    a0, a1, a2 = 1.0 + alpha, -2.0 * math.cos(w0), 1.0 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    out = []
    x1 = x2 = y1 = y2 = 0.0
    for x in samples:
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        out.append(y)
        x2, x1, y2, y1 = x1, x, y1, y
    return out


def biquad_lowpass(samples, freq, q=0.707):
    w0 = 2.0 * math.pi * freq / SR
    cos_w0 = math.cos(w0)
    alpha = math.sin(w0) / (2.0 * q)
    b0 = (1.0 - cos_w0) / 2.0
    b1 = 1.0 - cos_w0
    b2 = (1.0 - cos_w0) / 2.0
    a0 = 1.0 + alpha
    a1 = -2.0 * cos_w0
    a2 = 1.0 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    out = []
    x1 = x2 = y1 = y2 = 0.0
    for x in samples:
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        out.append(y)
        x2, x1, y2, y1 = x1, x, y1, y
    return out


def wooden_clack(
    seed,
    dur=0.14,
    body_hz=168.0,
    wood_modes=((710.0, 0.0085, 0.42), (1240.0, 0.0058, 0.34), (1920.0, 0.0040, 0.24), (2980.0, 0.0026, 0.16)),
    gain=1.0,
):
    rnd = random.Random(seed)
    n = int(SR * dur)

    # 1. 硬木撞击瞬态（极短噪声包络 -> 双带通塑造真实木头敲击声）
    raw_impulse = [rnd.uniform(-1.0, 1.0) * math.exp(-(i / SR) / 0.0015) for i in range(n)]
    snap_mid = biquad_bandpass(raw_impulse, 2350.0, 1.1)
    snap_hi = biquad_bandpass(raw_impulse, 4150.0, 1.4)

    # 2. 极短宽带木纹微粒（3.5ms 衰减，增加实木干燥质感）
    grain = [rnd.uniform(-1.0, 1.0) * math.exp(-(i / SR) / 0.0036) for i in range(n)]
    grain_lp = biquad_bandpass(grain, 1150.0, 0.85)

    out = [0.0] * n
    for i in range(n):
        t = i / SR
        # 0.25ms 超短起音防爆音同时保留清脆“哒”字音头
        attack = min(1.0, t / 0.00025)

        # 硬木非谐波短衰减模态（含 3ms 微小撞击下弯）
        bend = 1.0 + 0.07 * math.exp(-t / 0.0025)
        wood = 0.0
        for idx, (freq, tau, amp) in enumerate(wood_modes):
            wood += amp * math.sin(2.0 * math.pi * freq * bend * t + idx * 1.1) * math.exp(-t / tau)

        # 实木棋盘桌面共鸣（短促厚实，不拖泥带水）
        body = (
            0.58 * math.sin(2.0 * math.pi * body_hz * t) * math.exp(-t / 0.017)
            + 0.24 * math.sin(2.0 * math.pi * body_hz * 1.88 * t + 0.4) * math.exp(-t / 0.011)
        )

        sample = 2.4 * snap_mid[i] + 1.35 * snap_hi[i] + 0.85 * grain_lp[i] + wood + body
        out[i] = gain * attack * sample

    # 轻微低通去除 9.5kHz 以上毛刺，让声音温暖自然
    return biquad_lowpass(out, 9200.0)


def write_wav(path, data, peak=0.88):
    # 去直流偏置
    mean = sum(data) / max(1, len(data))
    centered = [v - mean for v in data]
    m = max(abs(v) for v in centered) or 1.0
    scale = peak / m
    fade = int(SR * 0.010)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        frames = bytearray()
        for i, v in enumerate(centered):
            if i > len(centered) - fade:
                v *= (len(centered) - i) / fade
            val = max(-1.0, min(1.0, v * scale))
            frames += struct.pack("<h", int(val * 32767))
        wf.writeframes(bytes(frames))


def inspect_wav(path):
    with wave.open(path, "rb") as wf:
        n = wf.getnframes()
        sr = wf.getframerate()
        raw = wf.readframes(n)
    vals = [s / 32767.0 for (s,) in struct.iter_unpack("<h", raw)]
    peak = max(abs(v) for v in vals)
    def rms(ms0, ms1):
        i0, i1 = int(sr * ms0 / 1000), min(n, int(sr * ms1 / 1000))
        seg = vals[i0:i1]
        return math.sqrt(sum(x * x for x in seg) / max(1, len(seg)))
    print(
        f"{path}: {n} frames ({n/sr*1000:.1f}ms), peak={peak:.3f}, "
        f"rms[0-5ms]={rms(0,5):.3f}, rms[5-25ms]={rms(5,25):.3f}, "
        f"rms[25-60ms]={rms(25,60):.3f}, rms[60-120ms]={rms(60,120):.4f}"
    )


if __name__ == "__main__":
    out_dir = sys.argv[1]
    move_path = out_dir + "/piece_move.wav"
    cap_path = out_dir + "/piece_capture.wav"

    # 普通落子：干脆清亮实木“哒”
    move = wooden_clack(seed=17, dur=0.14, body_hz=172.0, gain=1.0)
    write_wav(move_path, move, peak=0.86)

    # 吃子：轻碰被吃子 + 28ms 后厚实定子“哒”
    graze = wooden_clack(
        seed=31,
        dur=0.18,
        body_hz=230.0,
        wood_modes=((920.0, 0.006, 0.35), (1680.0, 0.004, 0.28), (2750.0, 0.0025, 0.18)),
        gain=0.40,
    )
    land = wooden_clack(
        seed=43,
        dur=0.15,
        body_hz=154.0,
        wood_modes=((640.0, 0.0095, 0.46), (1120.0, 0.0065, 0.36), (1780.0, 0.0042, 0.24), (2820.0, 0.0028, 0.16)),
        gain=1.0,
    )
    offset = int(SR * 0.028)
    cap = graze[:]
    for i, v in enumerate(land):
        if offset + i < len(cap):
            cap[offset + i] += v
    write_wav(cap_path, cap, peak=0.92)

    inspect_wav(move_path)
    inspect_wav(cap_path)
