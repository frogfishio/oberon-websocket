# WebSocket: what remains

## Needs a decision elsewhere

- [ ] An upgrade path in @oberon/http. Its parser answers Unsupported to any Upgrade field (HTTP/Head.ob), and its
      writer refuses every status below 200 (HTTP/Writer.ob). It would need to offer:
  - an opt-in, off by default, under which the parser accepts Upgrade in a GET without a body. The refusal of
    ordinary requests with Upgrade must stay as it is without it;
  - the exact bytes of the request head, from the request line through the blank line, or else the method,
    the version, the target and every field in order, with repeated fields kept apart. Handshake.Answer takes the
    head as BYTES;
  - the bytes that it has read after the blank line and not used. They belong to the first frame, and
    WebSocket.Attach takes them as received;
  - a way to write a 101 head, with Upgrade and Connection and no Content-Length, or to write the text of
    agreed.response untouched;
  - a way to leave the connection: no further parsing, keep-alive or closing, and the TCP.Stream handed over.

## Needs a change in the compiler's runtime

- [ ] A healthy connection can be ended when the system is out of network memory for a moment, see LIMITS.md. The write should give
      `IO.WouldBlock`, for it would succeed some milliseconds later. That is a repair in the runtime of Oberon, noted there for 1.4.

## Checks not done

- [ ] Try real browsers. None has been tried.
- [ ] Run the Autobahn test suite, or another widely used implementation, against both roles.
- [ ] Windows.

## Later

- [ ] TLS (`wss://`), over TLS.Stream, as `https` in HTTP.Client does it. Until then a wss URL is `Unsupported`.
      For 1.1. The trap: TLS may hold decrypted bytes that no event of the system announces. `HasMore` must tell of them, or a loop sleeps
      while a message is there. A test for it comes with it.
- [ ] `AttachToLoop` for a client, and the time when `Receive` and `Advance` have something to do without an event. Now once a second is enough.
- [ ] Read while a large Send is blocked. Two peers that both send more than the system buffers hold, and do not
      read meanwhile, wait until `timeoutMillis` ends the connection.
- [ ] Sending one message in several calls, for content that does not fit in memory. The frame core can do it.
- [ ] permessage-deflate (RFC 7692).
- [ ] An adapter for the asynchronous libraries, on the frame core and the handshake.
- [ ] A program that only accepts connections still links the system's random source (getentropy), because both roles
      share one module. It never calls it. This matters only on a system without that function.
- [ ] Speed on Linux has not been measured.
