# WebSocket · incremental framing and explicit upgrade

Phase 5 · @oberon/websocket has no implementation. Use @oberon/http and @oberon/encoding plus stdlib Bytes, Bits, Text.UTF8 and IO.Buffered. The HTTP request parser currently rejects Upgrade, and the final-response writer excludes 101. Add an opt-in HTTP handshake path before enabling sockets. Keep existing ordinary HTTP rejection tests. A reviewed provider must supply handshake SHA-1 and fresh client masks. Make this an explicit integration dependency or provider boundary. Do not use Hash or Random for these operations.

## Proposed frame client

```oberon
IMPORT W := WebSocket, Bytes;
VAR d: W.Decoder; src: ARRAY 256 OF BYTE; clear: ARRAY 256 OF BYTE;
    part: Bytes.Range; used, rc, n: INTEGER;
BEGIN
  ASSERT(W.Open(d, W.Server, 4096, 16384) = W.Ok);
  (* src contains used bytes. Feed returns one event. *)
  rc := W.Feed(d, src, 0, used, clear, n, part)
```

```oberon
PROCEDURE Open*(VAR d: Decoder; role, frameLimit, messageLimit: INTEGER): INTEGER;
PROCEDURE Feed*(VAR d: Decoder; src: ARRAY OF BYTE; start, count: INTEGER;
                VAR clear: ARRAY OF BYTE; VAR consumed: INTEGER; VAR part: Bytes.Range): INTEGER;
PROCEDURE Finish*(VAR d: Decoder): INTEGER;
```

Decoder owns a 14-byte frame header, masking position, UTF-8 continuation state and a bounded control payload. Do not retain either caller array. Body spans reference clear until reuse. Advance solely by consumed. NeedInput waits for more wire bytes. NeedOutput resumes with free storage. ProtocolError, InvalidText and TooLarge stop application delivery. Handle Close once and bound the close wait.

## Delivery and checks

- [ ] Implement [RFC 6455 framing](https://www.rfc-editor.org/rfc/rfc6455#section-5). Validate role-dependent masking, minimal lengths, reserved bits, opcodes and cumulative size before committing payload. Reject a set high bit in a 64-bit length before INTEGER conversion. Support fragmented UTF-8 without buffering whole messages.
- [ ] Split masked bytes 81 85 37 FA 21 3D 7F 9F 4D 51 58 at every position and decode Hello. Interleave Ping between a nonfinal text frame and its continuation. Return Ping intact and resume the original message. Reject orphan continuation, fragmented control, 126-byte control, bad close code and EOF inside the mask.
- [ ] Add an output cursor that survives partial writes. Bound queued controls, prioritize Pong and Close and reject sends after close starts. A client must use a different unpredictable mask for each new frame. A blocked write retains the same mask and offset.
- [ ] Verify the [example handshake](https://www.rfc-editor.org/rfc/rfc6455#section-1.3) with key dGhlIHNhbXBsZSBub25jZQ== and accept s3pPLMBiTxaQ9kYGzzhZRbK+xOo=. Require GET, version 13, valid connection tokens, one valid key, explicit origin policy and no unnegotiated extensions. Leave any bytes after the HTTP head for the first frame.
