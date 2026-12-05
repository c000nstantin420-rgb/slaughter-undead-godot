#!/usr/bin/env python3
"""Deterministic blood inspection: fire, step N frames, freeze, screenshot."""
import asyncio, base64, json, os, shutil, signal, subprocess, sys, time, urllib.request
import websockets

PORT = 9405
PROFILE = "/tmp/blood-freeze"
SHOTS = "/home/constantin/Documents/slaughter-godot/docs/verify"
URL = "http://127.0.0.1:8002/index.html"
FRAMES = [3, 8, 16]


async def main():
    shutil.rmtree(PROFILE, ignore_errors=True)
    env = {"DISPLAY": ":0", "HOME": "/home/constantin",
           "XDG_RUNTIME_DIR": "/run/user/1000", "PATH": "/usr/bin:/bin"}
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

            async def shot(name, clip=None):
                params = {"format": "png"}
                if clip:
                    params["clip"] = {"x": clip[0], "y": clip[1], "width": clip[2], "height": clip[3], "scale": clip[4]}
                res = await cmd("Page.captureScreenshot", params, timeout=45)
                path = os.path.join(SHOTS, name)
                open(path, "wb").write(base64.b64decode(res["data"]))
                print("shot", path, flush=True)

            await cmd("Runtime.enable")
            await cmd("Page.enable")
            await ev(f"location.href='{URL}'")
            for _ in range(120):
                await asyncio.sleep(1)
                if await ev("!!window.__game"):
                    break
            await ev("window.__slaughterCmd('start')")
            await asyncio.sleep(0.6)
            await ev("window.__slaughterCmd('god')")

            geo = await ev("""(() => {
                const c = document.querySelector('canvas');
                const r = c.getBoundingClientRect();
                const vp = window.__game.ui.viewport;
                return {sx: r.width / vp[0], sy: r.height / vp[1], vw: vp[0], vh: vp[1]};
            })()""")
            print("geo", geo, flush=True)
            for n in FRAMES:
                await ev("window.__slaughterCmd('unfreeze')")
                await ev(f"window.__slaughterCmd('blood_freeze', {n})")
                await asyncio.sleep(0.45)
                st = await ev("JSON.stringify({p: window.__game.particles, d: window.__game.decals, proj: window.__game.projectiles})")
                print(n, st, flush=True)
                await shot(f"83_blood_f{n:02d}.png")
                # crop the stretch between the shooter and the target, 3x, with PIL
                tgt = await ev("window.__game.target || [0,0]")
                if geo and tgt:
                    sx = geo["sx"]
                    x0 = int(sx * (tgt[0] - 150))
                    y0 = int(geo["sy"] * (tgt[1] - 55))
                    ww = int(sx * 230)
                    hh = int(geo["sy"] * 130)
                    await cmd("Page.captureScreenshot", {"format": "png"}, timeout=45)
                    from PIL import Image
                    src = os.path.join(SHOTS, f"83_blood_f{n:02d}.png")
                    im = Image.open(src).convert("RGB")
                    box = (max(0, x0), max(0, y0), min(im.width, max(0, x0) + ww), min(im.height, max(0, y0) + hh))
                    im.crop(box).resize(((box[2] - box[0]) * 3, (box[3] - box[1]) * 3), Image.NEAREST).save(os.path.join(SHOTS, f"83z_blood_f{n:02d}.png"))
                    print("crop", box, flush=True)
                await shot(f"83b_blood_f{n:02d}_wide.png")
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


asyncio.run(main())
