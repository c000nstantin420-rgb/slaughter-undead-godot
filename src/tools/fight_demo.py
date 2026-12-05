#!/usr/bin/env python3
"""Capture a real firefight moment-by-moment: blood in the air, hits, corpses."""
import asyncio, base64, json, os, shutil, signal, subprocess, sys, time, urllib.request
import websockets

PORT = 9401
PROFILE = "/tmp/fight-demo"
SHOTS = "/home/constantin/Documents/slaughter-godot/docs/verify"
URL = "http://127.0.0.1:8002/index.html"


async def main():
    shutil.rmtree(PROFILE, ignore_errors=True)
    env = {
        "DISPLAY": ":0",
        "HOME": "/home/constantin",
        "XDG_RUNTIME_DIR": "/run/user/1000",
        "PATH": "/usr/bin:/bin",
    }
    proc = subprocess.Popen(
        ["/usr/lib/chromium/chromium", f"--remote-debugging-port={PORT}",
         f"--user-data-dir={PROFILE}", "--no-first-run", "--window-size=1280,800",
         "--window-position=0,0", "--no-proxy-server", "about:blank"],
        env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        ts = None
        for _ in range(60):
            try:
                with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/json/list", timeout=1) as f:
                    ts = json.load(f)
                if any(t["type"] == "page" for t in ts):
                    break
            except Exception:
                pass
            time.sleep(0.5)
        page = next(t for t in ts if t["type"] == "page")
        async with websockets.connect(page["webSocketDebuggerUrl"], max_size=None) as ws:
            cid = 0

            async def cmd(method, params=None, timeout=60):
                nonlocal cid
                cid += 1
                await ws.send(json.dumps({"id": cid, "method": method, "params": params or {}}))
                while True:
                    msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=timeout))
                    if msg.get("id") == cid:
                        return msg.get("result", {})

            async def ev(expr):
                r = await cmd("Runtime.evaluate", {"expression": expr, "returnByValue": True})
                return r.get("result", {}).get("value")

            async def shot(name):
                res = await cmd("Page.captureScreenshot", {"format": "png"}, timeout=40)
                path = os.path.join(SHOTS, name)
                open(path, "wb").write(base64.b64decode(res["data"]))
                print("shot", path, flush=True)
                return path

            await cmd("Runtime.enable")
            await cmd("Page.enable")
            await ev(f"location.href='{URL}'")
            for _ in range(120):
                await asyncio.sleep(1)
                if await ev("!!window.__game"):
                    break
            print("booted", flush=True)

            await ev("window.__slaughterCmd('start')")
            await asyncio.sleep(1.0)
            await ev("window.__slaughterCmd('god')")
            await ev("window.__slaughterCmd('scenario','horde_10')")
            await asyncio.sleep(1.5)
            await shot("70_fight_horde.png")

            # pistol volley at close range, catching droplets mid air
            await ev("window.__slaughterCmd('weapon','pistol')")
            await ev("window.__slaughterCmd('spawn',4)")
            await asyncio.sleep(1.2)
            for i in range(6):
                await ev("window.__slaughterCmd('shoot')")
                await asyncio.sleep(0.10)
                await shot(f"71_blood_{i}.png")

            # close-up of a wounded body
            await ev("window.__slaughterCmd('scenario','gore_layers')")
            await asyncio.sleep(1.2)
            await shot("72_gore_closeup.png")

            st = await ev("JSON.stringify(window.__game.state ? window.__game.state() : window.__game)")
            print("state", (st or "")[:400], flush=True)
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


asyncio.run(main())
