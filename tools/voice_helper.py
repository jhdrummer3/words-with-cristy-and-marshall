# Words with Cristy & Marshall: natural voices for Cristy and Marshall on Linux.
#
# The game starts this helper once. It loads two Piper voices (natural-sounding
# neural voices that run on this computer, no internet) and then answers the
# game over a local web address that only this computer can reach:
#   GET  /ping       -> "ok"
#   POST /cristy     (the text to say) -> a WAV file
#   POST /marshall   (the text to say) -> a WAV file
# It writes the port it listens on to the file named on the command line, and
# stops by itself when the game stops.
#
# Usage: word-fun-voices PORT_FILE CRISTY_MODEL MARSHALL_MODEL
#        word-fun-voices --check CRISTY_MODEL MARSHALL_MODEL
import io
import os
import sys
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from piper import PiperVoice, SynthesisConfig

# Cristy speaks a little quicker and brighter, Marshall a little slower.
STYLE = {
    "cristy": SynthesisConfig(length_scale=0.95, noise_scale=0.6, noise_w_scale=0.8),
    "marshall": SynthesisConfig(length_scale=1.02, noise_scale=0.6, noise_w_scale=0.8),
}
LOCK = threading.Lock()


def speak(voice, who, text):
    out = io.BytesIO()
    with LOCK, wave.open(out, "wb") as w:
        voice.synthesize_wav(text, w, syn_config=STYLE[who])
    return out.getvalue()


def main():
    if len(sys.argv) != 4:
        sys.exit("usage: word-fun-voices PORT_FILE|--check CRISTY_MODEL MARSHALL_MODEL")
    voices = {"cristy": PiperVoice.load(sys.argv[2]), "marshall": PiperVoice.load(sys.argv[3])}
    if sys.argv[1] == "--check":
        for who, v in voices.items():
            wav = speak(v, who, "Hello! I am ready.")
            assert wav[:4] == b"RIFF" and len(wav) > 10000, who
        print("voices ok")
        return
    # Say something once, so the first real line is quick.
    for who, v in voices.items():
        speak(v, who, "Ready.")

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def reply(self, code, body, kind):
            self.send_response(code)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path == "/ping":
                self.reply(200, b"ok", "text/plain")
            else:
                self.reply(404, b"", "text/plain")

        def do_POST(self):
            who = self.path.strip("/")
            size = int(self.headers.get("Content-Length") or 0)
            if who not in voices or size <= 0 or size > 20000:
                self.reply(400, b"", "text/plain")
                return
            text = self.rfile.read(size).decode("utf-8", "replace").strip()
            try:
                self.reply(200, speak(voices[who], who, text), "audio/wav")
            except Exception:  # noqa: BLE001 - the game falls back to eSpeak
                self.reply(500, b"", "text/plain")

    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    tmp = sys.argv[1] + ".tmp"
    with open(tmp, "w") as f:
        f.write(str(server.server_address[1]))
    os.replace(tmp, sys.argv[1])

    parent = os.getppid()

    def watch():
        while os.getppid() == parent:
            time.sleep(1)
        server.shutdown()

    threading.Thread(target=watch, daemon=True).start()
    server.serve_forever()
    try:
        os.unlink(sys.argv[1])
    except OSError:
        pass


if __name__ == "__main__":
    main()
