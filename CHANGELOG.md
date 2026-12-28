# Changelog

## 1.0.0

- The first version.
- `WebSocket`: accept and open connections over a TCP stream, and exchange whole messages. Every wait has an end, and a message may
  take as long as it needs while it keeps moving.
- `WebSocket.Handshake`: check and produce the opening handshake as text, with a required list of allowed origins.
- `WebSocket.Reader` and `WebSocket.Writer`: read and write the frames of RFC 6455 in pieces of any size, without a heap.
- `AttachToLoop`: one loop for many connections, in which no call waits for anybody. `examples/many` is such a server.
