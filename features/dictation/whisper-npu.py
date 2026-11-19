"""OpenAI-compatible Whisper transcription server on an OpenVINO device."""

import array
import io
import json
import os
import sys
import wave
from email import policy
from email.parser import BytesParser
from http.server import BaseHTTPRequestHandler, HTTPServer

SAMPLE_RATE = 16000
TRANSCRIBE_PATH = "/v1/audio/transcriptions"


class BadRequest(Exception):
    """A request that the server cannot transcribe."""


def form_fields(content_type, body):
    """Return the fields of a multipart/form-data body as a name to bytes dict.

    Raises:
        BadRequest: if the body is not multipart/form-data.
    """
    if not content_type.startswith("multipart/form-data"):
        raise BadRequest(f"expected multipart/form-data, got {content_type!r}")
    header = f"Content-Type: {content_type}\r\n\r\n".encode()
    message = BytesParser(policy=policy.HTTP).parsebytes(header + body)
    fields = {}
    for part in message.iter_parts():
        name = part.get_param("name", header="content-disposition")
        if name:
            fields[name] = part.get_payload(decode=True) or b""
    return fields


def wav_samples(data):
    """Return 16 kHz mono 16-bit WAV data as floats in [-1, 1).

    Raises:
        BadRequest: if the WAV is unreadable or in another format.
    """
    try:
        with wave.open(io.BytesIO(data)) as wav:
            shape = (wav.getframerate(), wav.getnchannels(), wav.getsampwidth())
            frames = wav.readframes(wav.getnframes())
    except (wave.Error, EOFError) as err:
        raise BadRequest(f"unreadable WAV: {err}") from err
    if shape != (SAMPLE_RATE, 1, 2):
        raise BadRequest(f"expected 16 kHz mono 16-bit WAV, got {shape}")
    pcm = array.array("h", frames)
    if sys.byteorder == "big":
        pcm.byteswap()
    return [sample / 32768 for sample in pcm]


def transcription_request(content_type, body):
    """Return the samples and generation options for a transcription request.

    Ignores the prompt field.

    Raises:
        BadRequest: if the request has no usable audio file.
    """
    fields = form_fields(content_type, body)
    if "file" not in fields:
        raise BadRequest("missing file field")
    options = {"task": "transcribe"}
    language = fields.get("language", b"").decode().strip()
    if language and language != "auto":
        options["language"] = f"<|{language}|>"
    return wav_samples(fields["file"]), options


def serve(model_dir, device, cache_dir, port):
    """Load the model on the device and answer transcription requests until killed."""
    import openvino_genai

    pipeline = openvino_genai.WhisperPipeline(model_dir, device, CACHE_DIR=cache_dir)
    config_path = os.path.join(model_dir, "generation_config.json")
    print(f"loaded {model_dir} on {device}", flush=True)

    class Handler(BaseHTTPRequestHandler):
        def do_POST(self):
            if self.path != TRANSCRIBE_PATH:
                self.reply(404, {"error": f"no route {self.path}"})
                return
            length = int(self.headers.get("Content-Length", 0))
            try:
                samples, options = transcription_request(
                    self.headers.get("Content-Type", ""), self.rfile.read(length)
                )
            except BadRequest as err:
                self.reply(400, {"error": str(err)})
                return
            if not samples:
                self.reply(200, {"text": ""})
                return
            # A fresh config per request: generate() keeps keyword options.
            config = openvino_genai.WhisperGenerationConfig(config_path)
            config.update_generation_config(**options)
            try:
                text = str(pipeline.generate(samples, config)).strip()
            except RuntimeError as err:
                self.reply(500, {"error": str(err)})
                return
            self.reply(200, {"text": text})

        def reply(self, status, payload):
            body = json.dumps(payload).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    HTTPServer(("127.0.0.1", port), Handler).serve_forever()


if __name__ == "__main__":
    serve(
        os.environ["WHISPER_MODEL"],
        os.environ.get("WHISPER_DEVICE", "NPU"),
        os.environ["WHISPER_CACHE"],
        int(os.environ["WHISPER_PORT"]),
    )
