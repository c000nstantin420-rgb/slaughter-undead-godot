import asyncio, base64, json, os, shutil, signal, subprocess, sys, time, urllib.request, websockets

PORT = 9394
PROFILE = "/tmp/gore-demo"
SHOTS = "/home/constantin/Documents/slaughter-godot/docs/verify"


async def main():
    url = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8002/index.html"
    scenario = sys.argv[2] if len(sys.argv) > 2 else "gore_layers"
    name = sys.argv[3] if len(sys.argv) > 3 else "50_gore"
    os.makedirs(SHOTS, exist_ok=True)
    shutil.rmtree(PROFILE, ignore_errors=True)
    env = {"DISPLAY": ":0", "HOME": "/home/constantin", "XDG_RUNTIME_DIR": "/run/user/1000", "PATH": "/usr/bin:/bin"}
    proc = subprocess.Popen([
        "/usr/lib/chromium/chromium", f"--remote-debugging-port={PORT}", f"--user-data-dir={PROFILE}",
        "--no-first-run", "--window-size=1280,800", "--window-position=0,0",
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
            i = 0

            async def cmd(m, p=None, timeout=30):
                nonlocal i
                i += 1
                await ws.send(json.dumps({"id": i, "method": m, "params": p or {}}))
                while True:
                    msg = json.loads(await asyncio.wait_for(ws.recv(), timeout=timeout))
                    if msg.get("id") == i:
                        return msg.get("result", {})

            async def ev(e):
                r = await cmd("Runtime.evaluate", {"expression": e, "returnByValue": True})
                return r.get("result", {}).get("value")

            await cmd("Runtime.enable")
            await cmd("Page.enable")
            await ev(f"location.href='{url}'")
            for _ in range(120):
                await asyncio.sleep(1)
                if await ev("!!window.__game"):
                    break
            await ev("window.__slaughterCmd('start')")
            await asyncio.sleep(0.7)
            await ev("window.__slaughterCmd('god')")
            await ev(f"window.__slaughterCmd('scenario', '{scenario}')")
            await asyncio.sleep(1.0)
            st = json.loads(await ev("JSON.stringify(window.__game)"))
            print("iframes", st.get("iframes"), "zombies", st.get("zombies"), "wounds", st.get("nearest"))
            res = await cmd("Page.captureScreenshot", {"format": "png"}, timeout=40)
            path = os.path.join(SHOTS, name + ".png")
            open(path, "wb").write(base64.b64decode(res["data"]))
            print("shot", path, os.path.getsize(path))
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=5)
        except Exception:
            proc.kill()


asyncio.run(main())
