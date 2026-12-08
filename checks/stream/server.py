"""A stand-in for the Claude API's POST /v1/messages, for checks/stream.

python3 server.py PORT. The request's model picks the answer:
  stream      a streamed message, sent 5 bytes at a time
  error       the start of a stream, then an error event
  cut         a stream that ends before message_stop
  whole       the whole message as JSON (a request without stream)
  overloaded  a 529 with an error body, as the API sends when overloaded
Each answer is checked against the request: the key (x-api-key: test),
the version header and, but for whole, "stream": true. A mismatch is a
400 that says what is wrong.
"""

import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

START = {"type": "message_start", "message": {
    "id": "msg_01", "type": "message", "role": "assistant", "model": "claude-test", "content": [],
    "stop_reason": None, "stop_sequence": None,
    "usage": {"input_tokens": 12, "output_tokens": 1}}}


def event(name, data):
    return "event: %s\ndata: %s\n\n" % (name, json.dumps(data))


def text_events():
    return [
        event("message_start", START),
        event("content_block_start", {"type": "content_block_start", "index": 0,
                                      "content_block": {"type": "text", "text": ""}}),
        event("ping", {"type": "ping"}),
        event("content_block_delta", {"type": "content_block_delta", "index": 0,
                                      "delta": {"type": "text_delta", "text": "Hello"}}),
        event("content_block_delta", {"type": "content_block_delta", "index": 0,
                                      "delta": {"type": "text_delta", "text": " there"}}),
        event("content_block_stop", {"type": "content_block_stop", "index": 0}),
    ]


def stop():
    return [
        event("message_delta", {"type": "message_delta",
                                "delta": {"stop_reason": "end_turn", "stop_sequence": None},
                                "usage": {"output_tokens": 7}}),
        event("message_stop", {"type": "message_stop"}),
    ]


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, status, body):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def events(self, text):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        data = text.encode()
        for i in range(0, len(data), 5):
            piece = data[i:i + 5]
            self.wfile.write(b"%x\r\n%s\r\n" % (len(piece), piece))
            self.wfile.flush()
            time.sleep(0.001)
        self.wfile.write(b"0\r\n\r\n")

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        req = json.loads(self.rfile.read(length) or b"{}")
        model = req.get("model")
        wrong = []
        if self.headers.get("x-api-key") != "test":
            wrong.append("x-api-key: %s" % self.headers.get("x-api-key"))
        if self.headers.get("anthropic-version") != "2023-06-01":
            wrong.append("anthropic-version: %s" % self.headers.get("anthropic-version"))
        if self.path != "/v1/messages":
            wrong.append("path " + self.path)
        if model != "whole" and req.get("stream") is not True:
            wrong.append("stream: %s" % req.get("stream"))
        if wrong:
            return self.reply(400, {"type": "error", "error": {"type": "invalid_request_error",
                                                               "message": ", ".join(wrong)}})
        if model == "stream":
            self.events("".join(text_events() + stop()))
        elif model == "error":
            self.events("".join(text_events()[:4]) + event(
                "error", {"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}}))
        elif model == "cut":
            self.events("".join(text_events()))
        elif model == "whole":
            m = dict(START["message"])
            m.update(content=[{"type": "text", "text": "Hello there"}], stop_reason="end_turn")
            self.reply(200, m)
        else:
            self.reply(529, {"type": "error", "error": {"type": "overloaded_error", "message": "Overloaded"}})


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
