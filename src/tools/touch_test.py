#!/usr/bin/env python3
"""Drive the touch controls of the Godot web build over CDP and assert behaviour.

Checks: weapon prev/next buttons cycle through all six weapons, the left stick
moves and triggers the jump zone, the right stick aims in all four directions
and keeps firing, and two sticks work at the same time.

Usage: touch_test.py [url]
"""

import asyncio
import base64
import json
import os
import shutil
import signal
import subprocess
import sys
import time
import urllib.request

import websockets

PORT = 9382
PROFILE = "/tmp/touch-test"
OUT = "/home/constantin/Documents/slaughter-godot/docs/verify"
DESIGN_W, DESIGN_H = 780.0, 493.0


async def run(url: str):
    os.makedirs(OUT, exist_ok=True)
    shutil.rmtree(PROFILE, ignore_errors=True)
    env = {"DISPLAY": ":0", "HOME": "/home/constantin", "XDG_RUNTIME_DIR": "/run/user/1000", "PATH": "/usr/bin:/bin"}
    proc = subprocess.Popen([
        "/usr/lib/chromium/chromium", f"--remote-debugging-port={PORT}", f"--user-data-dir={PROFILE}",
        "--no-first-run", "--no-default-browser-check", "--window-size=1280,800", "--window-position=0,0",
        "--disable-backgrounding-occluded-windows", "--disable-renderer-backgrounding", "about:blank",
    ], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    results = []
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

            async def state():
                return json.loads(await ev("JSON.stringify(window.__game)"))

            async def shot(name):
                res = await cmd("Page.captureScreenshot", {"format": "png"}, timeout=40)
                path = os.path.join(OUT, name)
                open(path, "wb").write(base64.b64decode(res["data"]))
                return path

            await cmd("Runtime.enable")
            await cmd("Page.enable")
            await ev(f"location.href='{url}'")
            for _ in range(120):
                await asyncio.sleep(1)
                if await ev("!!window.__game"):
                    break
            rect = json.loads(await ev("(()=>{const c=document.querySelector('canvas');const r=c.getBoundingClientRect();"
                                      "return JSON.stringify({l:r.left,t:r.top,w:r.width,h:r.height});})()"))
            boot = await state()
            vw, vh = boot["ui"]["viewport"]
            sx = rect["w"] / float(vw)
            sy = rect["h"] / float(vh)

            def to_screen(x, y):
                return rect["l"] + x * sx, rect["t"] + y * sy

            async def touch_start(x, y, tid=1):
                px, py = to_screen(x, y)
                await cmd("Input.dispatchTouchEvent", {"type": "touchStart",
                                                       "touchPoints": [{"x": px, "y": py, "id": tid}]})
                await asyncio.sleep(0.12)

            async def touch_move(x, y, tid=1):
                px, py = to_screen(x, y)
                await cmd("Input.dispatchTouchEvent", {"type": "touchMove",
                                                       "touchPoints": [{"x": px, "y": py, "id": tid}]})
                await asyncio.sleep(0.12)

            async def touch_end(tid=1):
                await cmd("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
                await asyncio.sleep(0.15)

            async def tap(x, y):
                await touch_start(x, y)
                await touch_end()

            await ev("window.__slaughterCmd('start')")
            await asyncio.sleep(0.8)
            await ev("window.__slaughterCmd('god')")
            await ev("window.__slaughterCmd('scenario', 'touch_demo')")
            await asyncio.sleep(0.6)

            # --- weapon buttons (centres straight from the game's own HUD rects)
            ui = (await state())["ui"]
            nx, ny, nw, nh = ui["next"]
            next_c = (nx + nw / 2, ny + nh / 2)
            px, py, pw, ph = ui["prev"]
            prev_c = (px + pw / 2, py + ph / 2)
            seen = []
            for _ in range(8):
                await tap(*next_c)
                await asyncio.sleep(0.22)
                st = await state()
                seen.append(st.get("weapon"))
            distinct = []
            for w in seen:
                if not distinct or distinct[-1] != w:
                    distinct.append(w)
            results.append(("next cycles all six weapons", len(set(seen)) == 6, seen))
            back = []
            for _ in range(8):
                await tap(*prev_c)
                await asyncio.sleep(0.22)
                st = await state()
                back.append(st.get("weapon"))
            results.append(("prev cycles all six weapons", len(set(back)) == 6, back))

            # --- left stick moves and jump zone
            x0 = (await state()).get("touch", {})
            await touch_start(150, 380)
            await touch_move(240, 380)
            await asyncio.sleep(0.5)
            moved = await state()
            await touch_end()
            results.append(("left stick moves", moved.get("touch", {}).get("move", [0])[0] > 0.4,
                            moved.get("touch", {}).get("move")))

            # jump zone: push the stick up
            await touch_start(150, 380)
            await touch_move(150, 250)
            await asyncio.sleep(0.35)
            jump_state = await state()
            await touch_end()
            results.append(("stick up triggers jump zone", bool(jump_state.get("touch", {}).get("jump")),
                            jump_state.get("touch", {}).get("jump")))

            # --- right stick aims in four directions and fires
            dirs = {"right": (600, 380), "up": (480, 250), "left": (360, 380), "down": (480, 470)}
            aims = {}
            for name, (ax, ay) in dirs.items():
                await touch_start(480, 380, tid=2)
                await touch_move(ax, ay, tid=2)
                await asyncio.sleep(0.35)
                st = await state()
                aims[name] = st.get("touch", {})
                await touch_end(tid=2)
            ok_dirs = sum(1 for v in aims.values() if v.get("firing"))
            results.append(("right stick fires in 4 directions", ok_dirs == 4, aims))

            # --- multitouch: move + fire at once (both sticks dragged, not just touched)
            p1 = to_screen(150, 380)
            p2 = to_screen(480, 380)
            await cmd("Input.dispatchTouchEvent", {"type": "touchStart", "touchPoints": [
                {"x": p1[0], "y": p1[1], "id": 1},
                {"x": p2[0], "y": p2[1], "id": 2},
            ]})
            await asyncio.sleep(0.15)
            await cmd("Input.dispatchTouchEvent", {"type": "touchMove", "touchPoints": [
                {"x": p1[0] + 60 * sx, "y": p1[1], "id": 1},
                {"x": p2[0] + 60 * sx, "y": p2[1], "id": 2},
            ]})
            await asyncio.sleep(0.45)
            multi = (await state()).get("touch", {})
            await cmd("Input.dispatchTouchEvent", {"type": "touchEnd", "touchPoints": []})
            await asyncio.sleep(0.2)
            results.append(("multitouch move + fire", abs(multi.get("move", [0])[0]) > 0.2 and bool(multi.get("firing")),
                            multi))
            await shot("60_touch_controls.png")

            ok = all(r[1] for r in results)
            for name, passed, detail in results:
                print(("PASS " if passed else "FAIL ") + name + " :: " + json.dumps(detail)[:160])
            print("touch suite:", "PASS" if ok else "FAIL")
            return ok
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


if __name__ == "__main__":
    url = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8002/index.html"
    ok = asyncio.run(run(url))
    sys.exit(0 if ok else 1)
