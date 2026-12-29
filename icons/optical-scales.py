#!/usr/bin/env python3
"""Measure alpha bounding boxes of dock icons and compute macOS-grid optical scale factors.

Cache is stored outside the plugin directory under ~/.local/state/omarchy/sojiroh.dock/
so runtime cache updates never trigger Omarchy's plugin directory watcher.
"""
import json
import os
import struct
import subprocess
import sys
import tempfile
import zlib


CACHE_VERSION = 2

# Icons are whatever is installed, so each is bounded before it is read or
# unpacked: a larger file, or a picture of more pixels, is left unscaled.
MAX_ICON_BYTES = 8 * 1024 * 1024
MAX_ICON_PIXELS = 1024 * 1024


def png_bbox(raw, drop_omarchy_shadow=False):
    if len(raw) < 24 or raw[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    pos = 8
    idat = bytearray()
    w = h = bd = ct = ilace = 0
    has_trns = False
    while pos + 8 <= len(raw):
        length, ctype = struct.unpack(">I4s", raw[pos : pos + 8])
        data = raw[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR" and len(data) >= 13:
            w, h, bd, ct, _, _, ilace = struct.unpack(">IIBBBBB", data[:13])
        elif ctype == b"tRNS":
            has_trns = True
        elif ctype == b"IDAT":
            idat.extend(data)
    if w <= 0 or h <= 0 or ilace != 0 or w * h > MAX_ICON_PIXELS:
        return None
    if ct in (0, 2) and not has_trns:
        return (1.0, 1.0)
    if ct not in (4, 6) or bd not in (8, 16):
        return None

    channels = 4 if ct == 6 else 2
    sample_bytes = bd // 8
    bpp = channels * sample_bytes
    alpha_off = bpp - sample_bytes
    stride = w * bpp
    # Unpacked only as far as the picture's own size, whatever the data holds.
    expected = h * (stride + 1)
    dec = zlib.decompressobj().decompress(idat, expected)
    if len(dec) < expected:
        return None

    p = 0
    prev = bytearray(stride)
    minx, miny, maxx, maxy = w, h, -1, -1
    for y in range(h):
        ft = dec[p]
        p += 1
        cur = bytearray(dec[p : p + stride])
        p += stride
        if ft == 1:
            for i in range(bpp, stride):
                cur[i] = (cur[i] + cur[i - bpp]) & 0xFF
        elif ft == 2:
            for i in range(stride):
                cur[i] = (cur[i] + prev[i]) & 0xFF
        elif ft == 3:
            for i in range(stride):
                a = cur[i - bpp] if i >= bpp else 0
                cur[i] = (cur[i] + ((a + prev[i]) >> 1)) & 0xFF
        elif ft == 4:
            for i in range(stride):
                a = cur[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                q = a + b - c
                pa, pb, pc = abs(q - a), abs(q - b), abs(q - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                cur[i] = (cur[i] + pr) & 0xFF
        prev = cur
        for x in range(w):
            # Ignore faint anti-aliased fringes (<25% opacity)
            if cur[x * bpp + alpha_off] <= 64:
                continue
            if drop_omarchy_shadow and channels == 4:
                # Omarchy Papercraft SVGs add a near-black #0e0e14 drop shadow
                # that disappears against dark dock shelves; exclude it so
                # Terminal / Agent / Cliamp align cleanly to visible cap-height.
                r = cur[x * bpp]
                g = cur[x * bpp + sample_bytes]
                b = cur[x * bpp + 2 * sample_bytes]
                if r <= 20 and g <= 20 and b <= 24:
                    continue
            if x < minx:
                minx = x
            if x > maxx:
                maxx = x
            if y < miny:
                miny = y
            if y > maxy:
                maxy = y

    if maxx < minx or maxy < miny:
        return None
    return ((maxx - minx + 1) / w, (maxy - miny + 1) / h)


def compute_scale(path, axis="h"):
    low = path.lower()
    size = os.path.getsize(path)
    if size > MAX_ICON_BYTES:
        return 1.0
    raw = None
    if low.endswith(".svg"):
        try:
            raw = subprocess.check_output(
                ["rsvg-convert", "-w", "128", "-h", "128", path],
                stderr=subprocess.DEVNULL,
                timeout=2,
            )
        except Exception:
            # Not measured: rsvg-convert may be missing, or too slow right now.
            return None
    elif low.endswith(".png"):
        with open(path, "rb") as f:
            raw = f.read(size)
    else:
        return 1.0

    is_omarchy = "/.local/state/omarchy/" in path
    bb = png_bbox(raw, drop_omarchy_shadow=is_omarchy and low.endswith(".svg"))
    if not bb:
        bb = png_bbox(raw, drop_omarchy_shadow=False)
    if not bb:
        return 1.0

    wf, hf = bb
    max_dim = max(wf, hf)
    if max_dim <= 0.05:
        return 1.0

    # Align icons along the dock's cross-axis (height on horizontal docks,
    # width on vertical docks) to a uniform 84% cap-height so adjacent icons
    # form a level visual baseline without rollercoaster jumps.
    primary = wf if axis == "v" else hf
    if primary <= 0.05:
        return 1.0
    sc = max(0.80, min(1.18, 0.84 / primary))
    # Cap both axes at 94% of iconSize so wide/tall icons never crowd neighbors.
    if max_dim * sc > 0.94:
        sc = 0.94 / max_dim
    return round(sc, 3)


def resolve_icon_token(token):
    if not token:
        return None
    if not token.startswith("icon:"):
        return token if os.path.isfile(token) else None
    name = token[5:].strip()
    if not name:
        return None
    if os.path.isabs(name) and os.path.isfile(name):
        return name
    home = os.path.expanduser("~")
    xdg_data = os.environ.get("XDG_DATA_HOME") or os.path.join(home, ".local/share")
    bases = [
        os.path.join(xdg_data, "icons/hicolor"),
        "/usr/local/share/icons/hicolor",
        "/usr/share/icons/hicolor",
    ]
    sizes = ["512x512", "256x256", "128x128", "scalable", "96x96", "64x64", "48x48"]
    for base in bases:
        for sz in sizes:
            for ext in (".png", ".svg"):
                cand = os.path.join(base, sz, "apps", name + ext)
                if os.path.isfile(cand):
                    return cand
    for pixdir in (os.path.join(xdg_data, "pixmaps"), "/usr/share/pixmaps"):
        for ext in (".png", ".svg"):
            cand = os.path.join(pixdir, name + ext)
            if os.path.isfile(cand):
                return cand
    return None


def main():
    if len(sys.argv) < 3:
        print("{}")
        return

    cache_path = sys.argv[1]
    axis = "v" if sys.argv[2] == "v" else "h"
    targets = sys.argv[3:]
    cache = {}
    try:
        if os.path.isfile(cache_path):
            with open(cache_path, "r", encoding="utf-8") as f:
                loaded = json.load(f)
                if isinstance(loaded, dict):
                    cache = loaded
    except Exception:
        cache = {}

    dirty = False
    result = {}
    for token in targets:
        path = resolve_icon_token(token)
        if not path:
            continue
        try:
            st = os.stat(path)
            mtime = st.st_mtime_ns
            size = st.st_size
        except OSError:
            continue

        cache_key = axis + ":" + token
        entry = cache.get(cache_key)
        if (
            isinstance(entry, dict)
            and entry.get("v") == CACHE_VERSION
            and entry.get("path") == path
            and entry.get("mtime") == mtime
            and entry.get("size") == size
            and isinstance(entry.get("scale"), (int, float))
        ):
            result[token] = float(entry["scale"])
            continue

        try:
            sc = compute_scale(path, axis=axis)
        except Exception:
            sc = None
        # A failure is answered but not cached, so a later run tries again.
        if sc is None:
            result[token] = 1.0
            continue
        cache[cache_key] = {
            "v": CACHE_VERSION,
            "path": path,
            "mtime": mtime,
            "size": size,
            "scale": sc,
        }
        result[token] = sc
        dirty = True

    if dirty:
        try:
            parent = os.path.dirname(cache_path)
            if parent:
                os.makedirs(parent, exist_ok=True)
            fd, tmp = tempfile.mkstemp(prefix=".optscale-", dir=parent or None)
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(cache, f)
            os.replace(tmp, cache_path)
        except Exception:
            pass

    print(json.dumps(result))


if __name__ == "__main__":
    main()
