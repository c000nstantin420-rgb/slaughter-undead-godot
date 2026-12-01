#!/usr/bin/env python3
"""Measure the rendered size of zombie body parts in the Godot port.

Loads the web build over CDP, runs the deterministic `one_zombie` scenario and
measures the pixel bounding boxes of the arm / torso / head colours. Compares
them against LIMB_DEF (the same numbers the canvas build uses) so "the body
parts look too fat" becomes a number instead of an opinion.

Usage: measure_limbs.py [url]
"""

import asyncio
import base64
import io
import json
import os
import shutil
import signal
import subprocess
import sys
import time
import urllib.request

import websockets
from PIL import Image

PORT = 9380
PROFILE = "/tmp/measure-limbs"
OUT_DIR = "/home/constantin/Documents/slaughter-godot/docs/measure"

# ZCOL.normal from src/config/constants.js
COLORS = {
    "head": (0x6A, 0xB0, 0x6A),
    "torso": (0x4A, 0x7A, 0x4A),
    "arm": (0x78, 0xC0, 0x78),
    "leg": (0x3A, 0x5A, 0x3A),
}
# LIMB_DEF (canvas + port share these), normal variant scale = 1.0
EXPECTED = {"head": (16.0, 16.0), "torso": (20.0, 24.0), "arm": (8.0, 18.0), "leg": (9.0, 20.0)}


def classify(r, g, b):
    """Nearest ZCOL part, but only when it is clearly closer than the runner-up."""
    best, best_d, second = None, 1e9, 1e9
    for part, (cr, cg, cb) in COLORS.items():
        d = (r - cr) ** 2 + (g - cg) ** 2 + (b - cb) ** 2
        if d < best_d:
            second = best_d
            best_d = d
            best = part
        elif d < second:
            second = d
    if best_d > 18 ** 2 or second < best_d * 2.5:
        return None
    return best


def bbox_for(img: Image.Image, part):
    """Bounding box of the biggest connected cluster of pixels classified as `part`."""
    px = img.load()
    w, h = img.size
    mask = [[False] * h for _ in range(w)]
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y][:3]
            if classify(r, g, b) == part:
                mask[x][y] = True
    seen = [[False] * h for _ in range(w)]
    best = None
    for y in range(h):
        for x in range(w):
            if not mask[x][y] or seen[x][y]:
                continue
            stack = [(x, y)]
            seen[x][y] = True
            minx = maxx = x
            miny = maxy = y
            count = 0
            while stack:
                cx, cy = stack.pop()
                count += 1
                if cx < minx:
                    minx = cx
                if cx > maxx:
                    maxx = cx
                if cy < miny:
                    miny = cy
                if cy > maxy:
                    maxy = cy
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < w and 0 <= ny < h and mask[nx][ny] and not seen[nx][ny]:
                        seen[nx][ny] = True
                        stack.append((nx, ny))
            if best is None or count > best[0]:
                best = (count, minx, miny, maxx, maxy)
    return best


async def run(url: str):
    shutil.rmtree(PROFILE, ignore_errors=True)
    env = {"DISPLAY": ":0", "HOME": "/home/constantin", "XDG_RUNTIME_DIR": "/run/user/1000", "PATH": "/usr/bin:/bin"}
    proc = subprocess.Popen([
        "/usr/lib/chromium/chromium", f"--remote-debugging-port={PORT}", f"--user-data-dir={PROFILE}",
        "--no-first-run", "--no-default-browser-check", "--window-size=1280,800", "--window-position=0,0",
        "--disable-backgrounding-occluded-windows", "--disable-renderer-backgrounding", "about:blank",
    ], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        targets = None
        for _ in range(60):
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/json/list", timeout=1) as f:
                    targets = json.load(f)
                if any(t["type"] == "page" for t in targets):
                    break
            except Exception:
                pass
            time.sleep(0.5)
        page = next(t for t in targets if t["type"] == "page")
        async with websockets.connect(page["webSocketDebuggerUrl"], max_size=None) as ws:
            counter = 0

            async def cmd(method, params=None, timeout=30):
                nonlocal counter
                counter += 1
                await ws.send(json.dumps({"id": counter, "method": method, "params": params or {}}))
                while True:
                    msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=timeout))
                    if msg.get("id") == counter:
                        return msg.get("result", {})

            async def ev(expr):
                res = await cmd("Runtime.evaluate", {"expression": expr, "returnByValue": True})
                return res.get("result", {}).get("value")

            await cmd("Runtime.enable")
            await cmd("Page.enable")
            await ev(f"location.href='{url}'")
            for _ in range(120):
                await asyncio.sleep(1)
                if await ev("!!window.__game"):
                    break
            await ev("window.__slaughterCmd('start')")
            await asyncio.sleep(0.6)
            await ev("window.__slaughterCmd('god')")
            await ev("window.__slaughterCmd('scenario', 'one_zombie')")
            await asyncio.sleep(1.5)
            state = json.loads(await ev("JSON.stringify(window.__game)"))
            shot = await cmd("Page.captureScreenshot", {"format": "png"}, timeout=40)
            raw = base64.b64decode(shot["data"])
            os.makedirs(OUT_DIR, exist_ok=True)
            path = os.path.join(OUT_DIR, "one_zombie.png")
            open(path, "wb").write(raw)
            img = Image.open(io.BytesIO(raw)).convert("RGB")
            rect = json.loads(await ev("(()=>{const c=document.querySelector('canvas');const r=c.getBoundingClientRect();"
                                      "return JSON.stringify({l:r.left,t:r.top,w:r.width,h:r.height});})()"))
            viewport_w = float(state["ui"]["viewport"][0])
            scale = rect["w"] / viewport_w  # design width of the game viewport
            box = (int(rect["l"]), int(rect["t"]), int(rect["l"] + rect["w"]), int(rect["t"] + rect["h"]))
            field = img.crop(box)
            print(f"canvas {rect['w']:.0f}x{rect['h']:.0f} scale {scale:.3f}")
            print(f"state nearest: {state.get('nearest')}")
            rows = []
            for part in COLORS:
                found = bbox_for(field, part)
                if not found:
                    print(f"{part:6s} NOT FOUND")
                    continue
                count, x0, y0, x1, y1 = found
                pw = (x1 - x0 + 1) / scale
                ph = (y1 - y0 + 1) / scale
                ew, eh = EXPECTED[part]
                rows.append((part, pw, ph, ew, eh, count))
                print(f"{part:6s} rendered {pw:5.1f}x{ph:5.1f}  expected {ew:.0f}x{eh:.0f}  "
                      f"delta {pw - ew:+.1f}x{ph - eh:+.1f}  px={count}")
            with open(os.path.join(OUT_DIR, "limbs.csv"), "w") as f:
                f.write("part,rendered_w,rendered_h,expected_w,expected_h,delta_w,delta_h,pixels\n")
                for part, pw, ph, ew, eh, count in rows:
                    f.write(f"{part},{pw},{ph},{ew:.0f},{eh:.0f},{pw - ew:+.1f},{ph - eh:+.1f},{count}\n")
            print("csv:", os.path.join(OUT_DIR, "limbs.csv"))
            return rows
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


if __name__ == "__main__":
    url = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8002/index.html"
    asyncio.run(run(url))
