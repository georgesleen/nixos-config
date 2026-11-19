import importlib.util
import io
import struct
import sys
import unittest
import wave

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


if __name__ == "__main__":
    unittest.main(argv=sys.argv[:1])
