# Opens film.js in Chrome and keeps the layers it sends back: plates.py header, or plates.py play.
import http.server, os, subprocess, sys, threading
root = os.path.abspath("../../.."); here = os.path.relpath(os.getcwd(), root); ART = sys.argv[1]; keep = f"out/plates-{ART}"; os.makedirs(keep, exist_ok=True); done = threading.Event(); why = []
class Keep(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a): super().__init__(*a, directory=root)
    def log_message(self, *a): pass
    def do_POST(self):
        name = os.path.basename(self.path); data = self.rfile.read(int(self.headers["Content-Length"]))
        if name in ("done", "failed"): why.append(data.decode() if name == "failed" else ""); done.set()
        else: open(f"{keep}/{name}.f32", "wb").write(data)
        self.send_response(204); self.end_headers()
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Keep); threading.Thread(target=server.serve_forever, daemon=True).start()
chrome = subprocess.Popen(["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "--headless=new", "--disable-gpu", f"--user-data-dir={os.getcwd()}/out/profile-plates-{ART}", "--enable-logging=stderr", f"http://127.0.0.1:{server.server_port}/{here}/paint-film.html#{ART}"], stderr=open(f"{keep}.log", "w"))
ok = done.wait(100); chrome.terminate(); sys.exit(why[0] or 0 if ok else "the layers never finished; see " + keep + ".log")
