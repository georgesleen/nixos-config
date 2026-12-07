import importlib.util
import io
import os
import socket
import struct
import sys
import threading
import unittest
import urllib.request
import wave
from http.server import BaseHTTPRequestHandler

spec = importlib.util.spec_from_file_location("whisper_npu", sys.argv[1])
server = importlib.util.module_from_spec(spec)
spec.loader.exec_module(server)

BOUNDARY = "voxtype-boundary"
CONTENT_TYPE = f"multipart/form-data; boundary={BOUNDARY}"


def wav_bytes(samples, rate=16000, channels=1):
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as wav:
        wav.setnchannels(channels)
        wav.setsampwidth(2)
        wav.setframerate(rate)
        wav.writeframes(struct.pack(f"<{len(samples)}h", *samples))
    return buffer.getvalue()


def multipart(**fields):
    """Build a body shaped like voxtype's remote transcriber request."""
    body = b""
    for name, value in fields.items():
        body += f"--{BOUNDARY}\r\n".encode()
        if name == "file":
            body += b'Content-Disposition: form-data; name="file"; filename="audio.wav"\r\n'
            body += b"Content-Type: audio/wav\r\n\r\n"
        else:
            body += f'Content-Disposition: form-data; name="{name}"\r\n\r\n'.encode()
            value = value.encode()
        body += value + b"\r\n"
    return body + f"--{BOUNDARY}--\r\n".encode()


class TranscriptionRequestTests(unittest.TestCase):
    def test_voxtype_request_gives_samples_and_options(self):
        body = multipart(
            file=wav_bytes([0, 16384, -32768]),
            model="whisper-1",
            language="en",
            prompt="KiCad, NixOS",
            response_format="json",
        )
        samples, options = server.transcription_request(CONTENT_TYPE, body)
        self.assertEqual(samples, [0.0, 0.5, -1.0])
        self.assertEqual(options, {"task": "transcribe", "language": "<|en|>"})

    def test_auto_language_is_omitted(self):
        body = multipart(file=wav_bytes([0]), language="auto")
        _, options = server.transcription_request(CONTENT_TYPE, body)
        self.assertEqual(options, {"task": "transcribe"})

    def test_missing_file_is_rejected(self):
        with self.assertRaises(server.BadRequest):
            server.transcription_request(CONTENT_TYPE, multipart(model="whisper-1"))

    def test_non_multipart_body_is_rejected(self):
        with self.assertRaises(server.BadRequest):
            server.transcription_request("application/json", b"{}")

    def test_other_sample_rates_are_rejected(self):
        body = multipart(file=wav_bytes([0], rate=44100))
        with self.assertRaises(server.BadRequest):
            server.transcription_request(CONTENT_TYPE, body)

    def test_stereo_is_rejected(self):
        body = multipart(file=wav_bytes([0, 0], channels=2))
        with self.assertRaises(server.BadRequest):
            server.transcription_request(CONTENT_TYPE, body)

    def test_garbage_audio_is_rejected(self):
        with self.assertRaises(server.BadRequest):
            server.transcription_request(CONTENT_TYPE, multipart(file=b"not a wav"))


class SocketActivationTests(unittest.TestCase):
    def test_systemd_listen_fd_matches_pid_and_count(self):
        self.assertEqual(server.systemd_listen_fd({"LISTEN_PID": "42", "LISTEN_FDS": "1"}, 42), 3)
        self.assertIsNone(server.systemd_listen_fd({"LISTEN_PID": "99", "LISTEN_FDS": "1"}, 42))
        self.assertIsNone(server.systemd_listen_fd({"LISTEN_PID": "42", "LISTEN_FDS": "0"}, 42))
        self.assertIsNone(server.systemd_listen_fd({}, 42))

    def test_idle_server_adopts_fd_serves_request_and_exits_on_idle(self):
        class OkHandler(BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(200)
                self.send_header("Content-Length", "2")
                self.end_headers()
                self.wfile.write(b"ok")

            def log_message(self, *args):
                pass

        listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        listener.bind(("127.0.0.1", 0))
        listener.listen(5)
        port = listener.getsockname()[1]
        dup_fd = os.dup(listener.fileno())
        listener.close()

        with server.IdleHTTPServer(("127.0.0.1", 0), OkHandler, listen_fd=dup_fd, idle_seconds=0.1) as httpd:
            thread = threading.Thread(target=httpd.serve_until_idle)
            thread.start()
            opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
            with opener.open(f"http://127.0.0.1:{port}/", timeout=2) as resp:
                self.assertEqual(resp.read(), b"ok")
            thread.join(timeout=2)
            self.assertFalse(thread.is_alive())
            self.assertTrue(httpd.timed_out)


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
