#!/usr/bin/env python3
"""Polish check: horde shot, blood mid-flight (zoomed), single body portrait."""
import asyncio, base64, json, os, shutil, signal, subprocess, time, urllib.request
import websockets

PORT = 9403
PROFILE = "/tmp/polish-demo"
SHOTS = "/home/constantin/Documents/slaughter-godot/docs/verify"
URL = "http://127.0.0.1:8002/index.html"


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
            print("booted", flush=True)
            await ev("window.__slaughterCmd('start')")
            await asyncio.sleep(0.8)
            await ev("window.__slaughterCmd('god')")

            # portrait of an untouched body: clip around the nearest body, 3x
            await ev("window.__slaughterCmd('scenario','one_zombie')")
            await asyncio.sleep(1.6)
            geo = await ev("""(() => {
                const c = document.querySelector('canvas');
                const r = c.getBoundingClientRect();
                const vp = window.__game.ui.viewport;
                const t = window.__game.target || [0, 0];
                return {x: r.x, y: r.y, w: r.width, h: r.height, vw: vp[0], vh: vp[1], tx: t[0], ty: t[1]};
            })()""")
            print("geo", geo, flush=True)
            if geo:
                sx = geo["w"] / geo["vw"]
                sy = geo["h"] / geo["vh"]
                cx = geo["x"] + geo["tx"] * sx
                cy = geo["y"] + geo["ty"] * sy
                await shot("80_zombie_portrait.png", (cx - 45, cy - 60, 90, 120, 4))
            await shot("80b_zombie_horde.png")

            # shotgun blast into the crowd, capture the airborne droplets
            await ev("window.__slaughterCmd('scenario','horde_10')")
            await asyncio.sleep(1.5)
            await ev("window.__slaughterCmd('weapon','shotgun')")
            aim = await ev("""(() => {
                const c = document.querySelector('canvas');
                const r = c.getBoundingClientRect();
                const vp = window.__game.ui.viewport;
                const t = window.__game.target || [0, 0];
                return [r.x + t[0] * (r.width / vp[0]), r.y + t[1] * (r.height / vp[1])];
            })()""")
            print("aim", aim, flush=True)
            if aim:
                await cmd("Input.dispatchMouseEvent", {"type": "mouseMoved", "x": aim[0], "y": aim[1], "button": "none"})
            for i, delay in enumerate([0.04, 0.07, 0.10, 0.16, 0.30]):
                await ev("window.__slaughterCmd('shoot')")
                await asyncio.sleep(delay)
                await shot(f"81_blood_{i}.png", (420, 240, 330, 230, 3))
            await asyncio.sleep(1.2)
            await shot("82_aftermath.png")
            await shot("82b_aftermath_zoom.png", (360, 300, 420, 200, 2))
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


asyncio.run(main())
