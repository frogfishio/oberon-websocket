# Limits

The README lists the settings, which you can change. These are the numbers that you cannot change, why they are there, and what
you lose by them.

| What | How much | Why, and what you lose | What happens then |
| --- | --- | --- | --- |
| Head of the opening request or answer, `Handshake.MaxHead` | 16,384 bytes | A stranger could send one without end. It is what Node takes for a head. You cannot serve a client that sends more, such as one with very many cookies | The server answers 431, the client gets `TooLarge`, and `Ask` does not make a longer one |
| Content of a Ping, Pong or Close, `Reader.MaxControl` | 125 bytes, so 123 for the reason of a Close | RFC 6455, section 5.5 | `TooLarge` from `Close`, `ProtocolError` for one that arrives |
| Length of a frame | below 2<sup>63</sup> bytes | RFC 6455, section 5.2 | `ProtocolError` |
| A message in memory | `maxMessage`, 16 MiB unless you say otherwise | The library gives whole messages, and a stranger decides how long they are. For content that does not fit in memory use `WebSocket.Reader` and `WebSocket.Writer` | The connection ends with 1009 and `TooLarge`, before a byte of that frame is kept |
| The same after `AttachToLoop` | 65,536 bytes unless you say otherwise | One program holds many connections | The same |
| What waits for a peer after `AttachToLoop`, `maxQueued` | 65,536 bytes unless you say otherwise, and at least 1,024. The last message may go beyond it | He may never read | `QueueFull`, and `Receive` takes nothing until he reads. If he does not, the connection ends after `timeoutMillis` |
| Any time in ms | 2,147,483,647, or 24 days | What the system can wait for. `receiveMillis` and `longestMillis` may be `Unlimited` | `InvalidRange` |
| `leastRate` | 1,000,000,000 bytes a second | So that rate times time is a number of 64 bits. No line is that slow | `InvalidRange` |

Frames in a message, and messages in a connection, are not counted. A peer that sends empty frames without end is stopped by the time:
only content counts for `leastRate`.

When the system runs out of network memory for a moment, a healthy connection can be ended as if it had failed, because `Net.TCP.WriteSome` gives
the same `IO.Failed` for both; seen on macOS, for 5 of 2,500 connections in a flood.

These are all the numbers in `src` that something is held against, with the reason for each.

## fixed-by-the-standards
- Value: 2, 3, 4, 5, 9, 11, 12, 14, 16, 18, 24, 28, 32, 125, 126, 65535, 65536
- Why: RFC 6455 and HTTP fix them: the bytes of a mask, of a nonce and of its Base64, of the answer to it, of the longest head of a
  frame and of a close code, from which length on a frame counts it in two or eight bytes, how long the content of a control frame may
  be, where the code stands in the first line of an answer, and how many digits and which numbers a port has. With any other number the
  result is wrong.
- At the limit: input that breaks one of them breaks the standard and gives `ProtocolError`, or `InvalidRange` for a port in an address.

## head-of-the-handshake
- Value: 16384
- Why: a stranger could send a head without end. It is what Node takes. The buffer is part of a `Handshake`, which needs no heap.
- At the limit: a server answers 431, a client gives `TooLarge`.

## defaults-of-settings
- Value: 16777216, 30 s, 30000, 1024
- Why: `Settings` protect a program that talks to strangers: a message of 16 MiB in memory, 30 s for a message to pass, and longer as
  long as 1,024 bytes a second move. You can set each of them, and none has a maximum but the ones above.
- At the limit: `TooLarge` for a message that is too long and `Lost` for one that is too slow. The connection is over.

## queue-of-a-connection
- Value: 65536, 1024
- Why: after `AttachToLoop` one program holds many connections, and strangers decide how much waits in each: half a message, and answers that
  they do not read. 65,536 bytes of each make about 200 MB for 1,000 of them. `maxMessage` and `maxQueued` change it. A `maxQueued` below
  1,024 would leave no room for the answers to Pings.
- At the limit: `TooLarge` for a longer message, which ends the connection, and `QueueFull` for one more message in the queue. If the peer goes on
  taking nothing, his time ends the connection. The others notice nothing.

## last-look
- Value: 16
- Why: when a send fails, the library looks for the peer's Close in what has already come, so that `CloseCode` can tell why he left. It does not wait
  for more. A peer who goes on sending would keep this up, and after `AttachToLoop` everybody else with it. 16 blocks of 4,096 bytes are 64 KiB,
  as much as the longest message that waits there by default.
- At the limit: a Close behind more than that is not found, and `CloseCode` gives `NoClose`. The connection has ended in any case.

## turns-in-a-loop
- Value: 4, 8
- Why: somebody who sends or reads without a pause would keep one call busy for as long as he likes. After 4 blocks of 4,096 bytes, or 8 steps of
  the reader because 4,096 bytes can hold 680 Pings, it is the turn of the others, so with 300 busy strangers a visitor still had his answer soon, at commit b0d2607.
- At the limit: `Later` from `Receive`, and `Advance` leaves the rest in the queue. The events or `HasMore` tell of him again at once.

## rate-times-time
- Value: 1000000000, 1000, 1 s
- Why: `leastRate` counts for a second and the clock in milliseconds, so one is multiplied by 1,000. The rate ends where this no longer
  fits an INTEGER with the longest time.
- At the limit: `InvalidRange` for a higher rate.

## blocks-for-copying
- Value: 4096, 128
- Why: bytes and texts are taken a block at a time, because adding them one by one copies the whole value each time. Fewer than 128 bytes of a
  message are moved one by one, because for them a copy of the whole block takes longer.
- At the limit: nothing happens. The block is handed over and the next one begins.
