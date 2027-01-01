# WebSocket for Oberon

WebSocket incrementally decodes and emits bounded RFC 6455 frames without sockets or ambient state. An opt-in server upgrade adapter validates a bounded HTTP request and uses a caller-supplied digest provider. The caller owns transport and all buffers.

## Getting started

```sh
curl -fsSL https://get.gritpack.org/install/gritpack | sh
export PATH="$HOME/.frogfish/gritpack/bin:$PATH"
gritpack install oberon
oberon new demo
cd demo
gritpack add @oberon/websocket '=0.1.0'
gritpack add @oberon/http '=0.1.0'
gritpack add @oberon/stdlib '=1.0.0'
```

Put this in `src/main.ob`:

```oberon
(* SPDX-FileCopyrightText: Copyright (C) Alexander R. Croft *)
(* SPDX-License-Identifier: MIT *)
MODULE Main;
IMPORT W := WebSocket, IO, C := IO.Console;
PROCEDURE main(): INTEGER;
VAR decoder: W.Decoder; event: W.Event; wire: ARRAY 4 OF BYTE; clear: ARRAY 2 OF BYTE; consumed: INTEGER;
BEGIN
  wire[0] := 129; wire[1] := 2; wire[2] := 104; wire[3] := 105;
  ASSERT(W.Open(decoder, W.Client, 1024, 1024) = W.Ok);
  ASSERT(W.Feed(decoder, wire, 0, 4, clear, consumed, event) = W.Ready);
  ASSERT((consumed = 4) & (event.kind = W.Data) & (event.count = 2) & event.last);
  ASSERT((clear[0] = 104) & (clear[1] = 105)); ASSERT(C.PrintLine("hi") = IO.Ok)
RETURN 0 END main;
END Main.
```

`oberon run` prints:

```text
hi
```

## Reference

`Open(decoder, role, frameLimit, messageLimit)` resets a decoder with nonnegative cumulative byte limits. `Server` receives masked frames, `Client` receives unmasked frames. `Feed(decoder, src, start, count, clear, consumed, event)` advances by exactly `consumed` wire bytes. Source and clear arrays must be disjoint and are never retained. Invalid input ranges return `InvalidInput`, consume nothing and leave decoder and event unchanged.

`Ready` publishes an `Event` and bytes in `clear[0..event.count)`. `Data` events carry the original text opcode 1 or binary opcode 2, the current frame's declared `length`, and the wire FIN bit in `final`. `first` and `last` mark the first and last output chunk of this frame, including an empty frame. `continuation` identifies a wire continuation opcode. Text bytes are provisional until the final message event has validated the complete UTF-8 sequence. `Ping`, `Pong` and `Close` events contain the entire control payload; `closeCode` is zero if no close code was sent. Control frames can interrupt fragmented messages. A received Close is delivered once, after which Feed and Finish return `Done`.

`NeedInput` requests another input span; `NeedOutput` requires a larger clear buffer or more room. A complete buffered control event can be retried with an empty input span. `ProtocolError`, `InvalidText` and `TooLarge` are terminal. `Finish` returns `Done` at a frame boundary with no fragmented message, otherwise `Truncated`; existing terminal errors remain unchanged. `Ok` is the initialization success result.

### Output cursor

`WebSocket.Output.Cursor` owns bounded output state. `WebSocket.Output.Open(cursor, role)` initializes a sender, using the same
`Server` and `Client` role constants. `Start(cursor, opcode, body, start, count,
mask)` admits one complete text (opcode 1) or binary (opcode 2) message after
validating the range and, for text, all UTF-8. The caller must keep the body
bytes immutable and supply the same array on every `Drain` until the frame is
finished. The cursor retains no reference to that array. For every client frame,
the caller supplies a fresh, unpredictable four-byte mask from an appropriate
random source; the codec does not generate or verify entropy. Server masks are
ignored. Body and output storage must be disjoint.

`Queue(cursor, opcode, body, start, count, mask)` copies one pending pong
(opcode 10) or close (opcode 8), including its client mask. It validates close
codes and UTF-8 reasons. A queued close takes priority over and discards a queued
pong; controls wait until the active frame ends and never interrupt a partially
written frame. A full pong slot returns `NeedOutput`; after close is queued or
being emitted, new messages return `Done`.

`Drain(cursor, body, dst, offset, room, written)` copies the next wire prefix;
`NeedOutput` means the frame remains active, and `Ready` means one complete
frame has been copied. The caller must send the copied bytes in order and retain
unsent bytes across short transport writes. `NeedInput` means no frame is
pending, and `Done` means close has been sent. Invalid ranges preserve state and
`written`. A zero-room call does not start a queued control frame. `Start` and
`Queue` return `InvalidInput`, `InvalidText`, or `ProtocolError` for invalid
requests without admitting them.

`Start` always emits one final data frame; `Queue` emits only pong or close. This API does not initiate ping or send fragmented messages.

### Server HTTP upgrade

`WebSocket.Handshake.Accept(parser, head, fields, originAllowed, digest, writer, backing)` accepts only
an HTTP parser prepared with `HTTP.ResetUpgrade` and completed with
`HTTP.UpgradeReady`. HTTP validates GET, HTTP/1.1, Host, Upgrade and Connection
and rejects request bodies. The adapter requires exactly one version `13` and
one canonical standard Base64 key decoding to 16 bytes. It rejects duplicate
Origin, extension or subprotocol offers, and any request for which the caller's
explicit origin policy is false. The caller must derive that decision from its
own origin policy; the adapter does not grant or inspect an origin on its own.

For caller-owned HTTP storage, import `HTTP` and `WebSocket.Handshake`, then
initialize a `HTTP.Parser` with `HTTP.ResetUpgrade` and feed it with
`HTTP.Feed`. Once `HTTP.UpgradeReady` is true, call
`WebSocket.Handshake.Accept(parser, head, fields, originAllowed, digest,
writer, backing)` with its `HTTP.Parser`, the same retained header and
field arrays, a `HTTP.Writer`, and caller-owned writer backing. Keep the
parser arrays and their contents unchanged while validating; equal-sized
replacement arrays cannot be identified by the API. Keep parser storage,
writer backing and transport buffers disjoint. Failed header access rejects
before the digest callback. A short or busy writer returns `WriterFailed`
without replacing pending output; retry with suitable backing or an idle writer.

`Challenge` is the 24-byte encoded key plus the 36-byte protocol GUID;
`DigestBytes` is 20 bytes. `Digest` is a callback taking both by VAR and returning BOOLEAN. It
must compute SHA-1 over exactly the supplied bytes, not retain its arguments,
and return FALSE on failure. Use a qualified implementation from the caller's
provider; the package supplies no digest implementation. `Accept` returns its
own `Ok`, `Rejected`, `DigestFailed`, or `WriterFailed` status. It calls the HTTP switching writer only after validation and successful digest, and does not
reset or replace pending writer output on failure. The complete HTTP 101 response
is 129 bytes. For a caller-storage writer, repeatedly call
`HTTP.Pull(writer, backing, dst, start, count, written)` and send the copied
bytes in order until `HTTP.Sent(writer)` is true. Retain any bytes a short
transport write has not sent. Drain the response before sending WebSocket frames. Bytes beyond the HTTP request are left for the
frame decoder; no transport or peer validation is performed.

The following complete program exercises a single upgrade and preserves the first
following frame. Its digest callback is a deterministic fixture for the RFC
example key only; it is not a SHA-1 implementation. Production code must replace
it with a callback backed by a SHA-1 provider and apply its own origin policy.

```oberon
(* SPDX-FileCopyrightText: Copyright (C) Alexander R. Croft *)
(* SPDX-License-Identifier: MIT *)
MODULE Main;
IMPORT HTTP, Bytes, IO, H := WebSocket.Handshake, W := WebSocket;
PROCEDURE Fixture(VAR input: H.Challenge; VAR output: H.DigestBytes): BOOLEAN;
VAR text: ARRAY 61 OF CHAR; i: INTEGER; ok: BOOLEAN;
BEGIN
  text := "dGhlIHNhbXBsZSBub25jZQ==258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
  ok := TRUE; FOR i := 0 TO 59 DO IF input[i] # ORD(text[i]) THEN ok := FALSE END END;
  output[0] := 179; output[1] := 122; output[2] := 79; output[3] := 44; output[4] := 192;
  output[5] := 98; output[6] := 79; output[7] := 22; output[8] := 144; output[9] := 246;
  output[10] := 70; output[11] := 6; output[12] := 207; output[13] := 56; output[14] := 89;
  output[15] := 69; output[16] := 178; output[17] := 190; output[18] := 196; output[19] := 234
RETURN ok END Fixture;

PROCEDURE main(): INTEGER;
VAR parser: HTTP.Parser; writer: HTTP.Writer; fields: ARRAY 32 OF HTTP.Field;
    head: ARRAY 4096 OF BYTE; line: ARRAY 1024 OF BYTE; backing: ARRAY 1024 OF BYTE;
    wire: ARRAY 512 OF BYTE; response: ARRAY 256 OF BYTE; clear: ARRAY 5 OF BYTE;
    text: ARRAY 256 OF CHAR; body: Bytes.Range; decoder: W.Decoder; event: W.Event;
    i, used, consumed, suffix, written, total, rc: INTEGER;
BEGIN
  text := "GET /chat HTTP/1.1\r\nHost: server.example.com\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n";
  WHILE text[used] # 0X DO wire[used] := ORD(text[used]); INC(used) END;
  (* A masked empty binary frame follows the HTTP request. *)
  wire[used] := 130; wire[used+1] := 128;
  FOR i := 2 TO 5 DO wire[used+i] := 0 END; INC(used, 6);
  ASSERT(HTTP.ResetUpgrade(parser, head, fields, line, 1024, 4096, 32));
  rc := HTTP.Feed(parser, head, fields, line, wire, 0, used, consumed, body);
  ASSERT((rc = HTTP.Headers) & HTTP.UpgradeReady(parser));
  suffix := consumed; (* wire[suffix..used) belongs to the frame decoder *)
  ASSERT(H.Accept(parser, head, fields, TRUE, Fixture, writer, backing) = H.Ok);
  WHILE ~HTTP.Sent(writer) DO
    ASSERT(HTTP.Pull(writer, backing, response, total, LEN(response)-total, written) = IO.Ok);
    ASSERT(written > 0); INC(total, written)
  END;
  ASSERT(total = 129); (* send response[0..total) before any frames *)
  ASSERT(W.Open(decoder, W.Server, 1024, 1024) = W.Ok);
  ASSERT(W.Feed(decoder, wire, suffix, used-suffix, clear, consumed, event) = W.Ready);
  ASSERT((consumed = 6) & (event.kind = W.Data) & (event.count = 0) & event.last)
RETURN 0 END main;
END Main.
```

A real transport may provide the request over multiple reads: feed each span,
advance by `consumed`, and continue on `HTTP.NeedMore`. Handle all other HTTP
and handshake statuses before sending a response. Send each pulled span in order,
retaining any unsent bytes after a short write. Never overwrite an unread suffix.

## Limits and cost

The decoder buffers at most 125 control bytes, as specified by RFC 6455. Caller frame and message limits bound payload bytes before delivery. Each output cursor stores a 14-byte maximum header and up to 125 bytes for each queued control and the active control; the caller owns data-message storage. Frame headers, masking position and UTF-8 validation use constant storage; processing costs time proportional to wire bytes. The benchmark repeatedly decodes a two-byte text frame, in units of 1,000 frames. Performance has not been measured.

## Running the tests

```sh
git clone https://github.com/frogfishio/oberon-websocket
cd oberon-websocket
gritpack sync
oberon run --member tests
oberon run --member tests/output
oberon run --member tests/handshake
```

Success exits zero. The caller-storage upgrade client in `tests/handshake/Owned.ob` checks validation,
writer refusal and retry, and preservation of bytes following the HTTP request. The frame codec does not validate an HTTP upgrade; the separate opt-in upgrade adapter performs that validation. Neither component generates masks, handles transport or implements close timeouts.

## Learn more

See [RFC 6455](https://www.rfc-editor.org/rfc/rfc6455) and [oberonlang.org](https://oberonlang.org).

## Licence

[MIT](LICENSE). Copyright (c) 2026 Alexander R. Croft. Published by Frogfish LLC.
