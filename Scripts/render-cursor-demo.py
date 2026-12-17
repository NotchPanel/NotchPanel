#!/usr/bin/env python3
"""Render a smooth NotchPanel cursor walkthrough from product-demo screenshots."""

from __future__ import annotations

import math
import struct
import subprocess
import sys
import wave
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path("/Users/tufail.sheikh/MacSound")
DEMO = ROOT / "product-demo"
LOGO = ROOT / "logo" / "new-logo-with-text.png"
CURSOR = ROOT / "logo" / "mac-cursor.png"
CLICK_DOWN = ROOT / "logo" / "mac-mousedown.wav"
CLICK_UP = ROOT / "logo" / "mac-mouseup.wav"
CLICK_FALLBACK = ROOT / "logo" / "mac-click.wav"
OUT = ROOT / "logo" / "product-demo-launch.mp4"

W, H = 1920, 1080
FPS = 60
BG = (247, 247, 248)

# Smaller than before — closer to real macOS pointer on a 1080p canvas
CURSOR_SCALE = 0.42

# Closed-notch speaker affordance (on 0-1.png), then open-panel tab icons (1-1…8-1)
SOUND_ICON = (0.5665, 0.028)  # speaker on the closed notch

# Tab icon centers on open panels (normalized 0..1), left→right
ICONS = [
    (0.368, 0.060),  # mixer
    (0.405, 0.060),  # history
    (0.443, 0.060),  # tray
    (0.480, 0.060),  # now playing
    (0.518, 0.060),  # share
    (0.555, 0.060),  # companion
    (0.593, 0.060),  # alerts
    (0.630, 0.060),  # plugins
]

# 0-1 = closed notch; 1-1…8-1 = open panels
SHOTS = [DEMO / f"{i}-1.png" for i in range(0, 9)]


def ease_in_out(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def ease_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    return 1 - (1 - t) ** 3


def ease_in_out_cubic(t: float) -> float:
    t = max(0.0, min(1.0, t))
    if t < 0.5:
        return 4 * t * t * t
    return 1 - (-2 * t + 2) ** 3 / 2


def fit_cover(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Cover the canvas, top-aligned so the Mac notch stays in frame."""
    tw, th = size
    sw, sh = im.size
    scale = max(tw / sw, th / sh)
    nw, nh = int(sw * scale + 0.5), int(sh * scale + 0.5)
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x = (nw - tw) // 2
    y = 0  # keep the notch / menu bar
    return im.crop((x, y, x + tw, y + th))


def fit_contain(im: Image.Image, size: tuple[int, int], pad: float = 0.12) -> Image.Image:
    tw, th = size
    canvas = Image.new("RGB", size, BG)
    max_w = int(tw * (1 - pad * 2))
    max_h = int(th * (1 - pad * 2))
    sw, sh = im.size
    scale = min(max_w / sw, max_h / sh)
    nw, nh = max(1, int(sw * scale)), max(1, int(sh * scale))
    resized = im.convert("RGBA").resize((nw, nh), Image.Resampling.LANCZOS)
    x = (tw - nw) // 2
    y = (th - nh) // 2
    canvas.paste(resized, (x, y), resized)
    return canvas


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def make_cursor() -> Image.Image:
    """Crisp small macOS-style arrow (drawn large, scaled down at paste)."""
    # Draw at 2x for sharpness
    w, h = 48, 72
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # white outline
    pts = [(4, 2), (4, 54), (14, 44), (22, 66), (30, 63), (20, 40), (38, 40)]
    d.polygon(pts, fill=(255, 255, 255, 255))
    # black fill
    pts2 = [(7, 8), (7, 48), (15, 40), (21, 58), (26, 56), (18, 37), (33, 37)]
    d.polygon(pts2, fill=(15, 15, 15, 255))
    if CURSOR.exists():
        # Prefer a refined local asset if present, but shrink-friendly redraw above is default.
        # Keep redraw for consistent tip math.
        pass
    im.save(CURSOR)
    return im


def paste_cursor(
    frame: Image.Image,
    cursor: Image.Image,
    nx: float,
    ny: float,
    scale: float = CURSOR_SCALE,
    alpha: float = 1.0,
) -> None:
    cw = max(1, int(cursor.width * scale))
    ch = max(1, int(cursor.height * scale))
    c = cursor.resize((cw, ch), Image.Resampling.LANCZOS)
    if alpha < 1:
        a = c.split()[3].point(lambda p: int(p * alpha))
        c.putalpha(a)
    tip_x, tip_y = int(0.12 * cw), int(0.05 * ch)
    x = int(nx * W) - tip_x
    y = int(ny * H) - tip_y
    frame.paste(c, (x, y), c)


def crossfade(a: Image.Image, b: Image.Image, t: float) -> Image.Image:
    return Image.blend(a.convert("RGB"), b.convert("RGB"), ease_in_out(t))


def click_ring(frame: Image.Image, nx: float, ny: float, t: float) -> None:
    if t <= 0 or t >= 1:
        return
    cx, cy = int(nx * W), int(ny * H)
    r = int(5 + 16 * ease_out_cubic(t))
    opacity = int(120 * (1 - t))
    overlay = Image.new("RGBA", frame.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(30, 30, 30, opacity), width=1)
    frame.paste(Image.alpha_composite(frame.convert("RGBA"), overlay).convert("RGB"))


def load_wav_mono(path: Path, target_sr: int = 44100) -> list[float]:
    """Load wav as mono float samples at target_sr (via ffmpeg if needed)."""
    tmp = Path("/tmp/np-click-load.wav")
    subprocess.check_call(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(path),
            "-ac",
            "1",
            "-ar",
            str(target_sr),
            "-c:a",
            "pcm_s16le",
            str(tmp),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    with wave.open(str(tmp), "rb") as w:
        n = w.getnframes()
        raw = w.readframes(n)
    samples = [struct.unpack_from("<h", raw, i)[0] / 32768.0 for i in range(0, len(raw), 2)]
    return samples


def mix_click_track(click_times: list[float], total: float, out_wav: Path, gain: float = 0.9) -> None:
    sr = 44100
    n = int(sr * total) + sr
    buf = [0.0] * n

    down = load_wav_mono(CLICK_DOWN if CLICK_DOWN.exists() else CLICK_FALLBACK, sr)
    up = load_wav_mono(CLICK_UP if CLICK_UP.exists() else CLICK_FALLBACK, sr)

    def stamp(src: list[float], t0: float, amp: float = 1.0) -> None:
        start = int(t0 * sr)
        for i, s in enumerate(src):
            idx = start + i
            if 0 <= idx < n:
                buf[idx] += s * amp * gain

    for t in click_times:
        stamp(down, t, 1.0)
        stamp(up, t + 0.045, 0.85)

    samples = [max(-1.0, min(1.0, x)) for x in buf]
    with wave.open(str(out_wav), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))


def main() -> int:
    shots = [fit_cover(Image.open(p).convert("RGB"), (W, H)) for p in SHOTS]
    logo_im = fit_contain(Image.open(LOGO), (W, H), pad=0.18)
    cursor = make_cursor()

    # Timing — cursor moves + clicks on the *current* panel, then content switches
    logo_in = 1.6
    logo_out = 1.8
    move_dur = 0.52
    click_hold = 0.16
    after_open = 1.1  # dwell after the panel has opened
    fade_dur = 0.22
    closed_dwell = 0.45  # brief beat on closed notch before moving

    # shots[0] = closed (0-1), shots[1..] = open panels (1-1…8-1)
    segments: list[dict] = []
    t = logo_in

    # Closed notch: settle → move to speaker → click → open mixer
    start_pos = (0.52, 0.16)
    segments.append(
        {"kind": "dwell", "start": t, "dur": closed_dwell, "at": start_pos, "shot": 0}
    )
    t += closed_dwell
    segments.append(
        {
            "kind": "move",
            "start": t,
            "dur": move_dur,
            "from": start_pos,
            "to": SOUND_ICON,
            "shot": 0,
        }
    )
    t += move_dur
    segments.append({"kind": "click", "start": t, "dur": click_hold, "at": SOUND_ICON, "shot": 0})
    t += click_hold
    segments.append(
        {
            "kind": "fade",
            "start": t,
            "dur": fade_dur,
            "from_shot": 0,
            "to_shot": 1,
            "at": SOUND_ICON,
            "to": ICONS[0],
        }
    )
    t += fade_dur
    segments.append({"kind": "dwell", "start": t, "dur": after_open, "at": ICONS[0], "shot": 1})
    t += after_open

    # Later tabs: move/click while still on previous open panel, then fade into the next
    for tab_i in range(1, len(ICONS)):
        prev_icon = ICONS[tab_i - 1]
        icon = ICONS[tab_i]
        prev_shot = tab_i  # open panel index in shots[]
        next_shot = tab_i + 1
        segments.append(
            {
                "kind": "move",
                "start": t,
                "dur": move_dur,
                "from": prev_icon,
                "to": icon,
                "shot": prev_shot,
            }
        )
        t += move_dur
        segments.append(
            {"kind": "click", "start": t, "dur": click_hold, "at": icon, "shot": prev_shot}
        )
        t += click_hold
        segments.append(
            {
                "kind": "fade",
                "start": t,
                "dur": fade_dur,
                "from_shot": prev_shot,
                "to_shot": next_shot,
                "at": icon,
            }
        )
        t += fade_dur
        segments.append(
            {"kind": "dwell", "start": t, "dur": after_open, "at": icon, "shot": next_shot}
        )
        t += after_open

    body_end = t
    total = body_end + logo_out
    nframes = int(total * FPS + 0.5)
    click_times = [s["start"] for s in segments if s["kind"] == "click"]

    silent = OUT.with_suffix(".silent.mp4")
    cmd = [
        "ffmpeg",
        "-y",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        f"{W}x{H}",
        "-r",
        str(FPS),
        "-i",
        "pipe:0",
        "-c:v",
        "libx264",
        "-pix_fmt",
        "yuv420p",
        "-preset",
        "medium",
        "-crf",
        "17",
        "-movflags",
        "+faststart",
        str(silent),
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)

    def frame_at(sec: float) -> Image.Image:
        if sec < logo_in:
            u = sec / logo_in
            if u < 0.28:
                a = ease_out_cubic(u / 0.28)
                return Image.blend(Image.new("RGB", (W, H), BG), logo_im, a)
            return logo_im.copy()

        if sec >= body_end:
            u = (sec - body_end) / logo_out
            last = shots[-1]
            fade_t = min(1.0, u / 0.5) if u < 0.5 else 1.0
            return Image.blend(last, logo_im, ease_in_out(fade_t))

        active = segments[0]
        for s in segments:
            if s["start"] <= sec < s["start"] + s["dur"]:
                active = s
                break
            if s["start"] + s["dur"] <= sec:
                active = s

        kind = active["kind"]
        local = (sec - active["start"]) / max(1e-6, active["dur"])

        if kind == "move":
            shot = shots[active["shot"]].copy()
            fx, fy = active["from"]
            tx, ty = active["to"]
            e = ease_in_out_cubic(local)
            cx = lerp(fx, tx, e)
            cy = lerp(fy, ty, e) - 0.012 * math.sin(math.pi * e)
            paste_cursor(shot, cursor, cx, cy)
            return shot

        if kind == "click":
            shot = shots[active["shot"]].copy()
            ax, ay = active["at"]
            sc = CURSOR_SCALE * (0.90 if 0.12 < local < 0.72 else 1.0)
            paste_cursor(shot, cursor, ax, ay, scale=sc)
            click_ring(shot, ax, ay, local)
            return shot

        if kind == "dwell":
            shot = shots[active["shot"]].copy()
            ax, ay = active["at"]
            drift = 0.0025 * math.sin(local * math.pi * 2)
            paste_cursor(shot, cursor, ax + drift, ay + drift * 0.35)
            return shot

        if kind == "fade":
            a = shots[active["from_shot"]]
            b = shots[active["to_shot"]]
            frame = crossfade(a, b, local)
            ax, ay = active["at"]
            if "to" in active:
                tx, ty = active["to"]
                e = ease_in_out_cubic(local)
                paste_cursor(frame, cursor, lerp(ax, tx, e), lerp(ay, ty, e))
            else:
                paste_cursor(frame, cursor, ax, ay)
            return frame

        return shots[-1].copy()

    assert proc.stdin is not None
    for i in range(nframes):
        sec = i / FPS
        fr = frame_at(sec)
        proc.stdin.write(fr.tobytes())
        if i % (FPS * 2) == 0:
            print(f"  {sec:.1f}s / {total:.1f}s", flush=True)

    proc.stdin.close()
    err = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
    code = proc.wait()
    if code != 0:
        print(err[-2000:], file=sys.stderr)
        return code

    clicks_wav = Path("/tmp/np-mac-clicks.wav")
    mix_click_track(click_times, total, clicks_wav)
    subprocess.check_call(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(silent),
            "-i",
            str(clicks_wav),
            "-c:v",
            "copy",
            "-c:a",
            "aac",
            "-b:a",
            "160k",
            "-shortest",
            str(OUT),
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    silent.unlink(missing_ok=True)

    print(f"Wrote {OUT} ({total:.1f}s, {nframes} frames)")
    print("CLICKS", ",".join(f"{c:.3f}" for c in click_times))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
