# @oberon/websocket

WebSocket (RFC 6455) for servers and clients. You give it a connected TCP stream, and send and receive
whole messages. It answers Pings, closes properly, and gives every wait an end. The handshake is
also available as plain text processing, and the frames as a core that needs no heap.

```oberon
MODULE Main;
(* An echo server for one visitor. To have a visitor, it starts itself again as the client. *)
IMPORT WebSocket, IO, IO.Console, Net.IP, Net.TCP, Process, Process.Children, Text;

PROCEDURE Serve(VAR stream: TCP.Stream);
VAR ws: WebSocket.Socket; message: WebSocket.Message; status: INTEGER;
BEGIN
  status := WebSocket.Accept(ws, stream, "https://example.com " + WebSocket.NoOrigin);
  WHILE status = WebSocket.Ok DO
    status := WebSocket.Receive(ws, message);
    IF status = WebSocket.Ok THEN status := WebSocket.SendText(ws, "You said: " + message.text) END
  END;
  ASSERT(Console.PrintLine("Server: " + WebSocket.Describe(status)) = IO.Ok);
  ASSERT((status = WebSocket.Closed) & (WebSocket.CloseCode(ws) = WebSocket.Normal))
END Serve;

PROCEDURE Visit(port: STRING);
VAR ws: WebSocket.Socket; message: WebSocket.Message; stream: TCP.Stream; server: IP.Endpoint;
    status: INTEGER;
BEGIN
  ASSERT(IP.ParseEndpoint("127.0.0.1:" + port, server));
  status := TCP.Connect(stream, server); ASSERT((status = IO.Ok) OR (status = IO.WouldBlock));
  ASSERT(WebSocket.Connect(ws, stream, "ws://localhost:" + port + "/") = WebSocket.Ok);
  ASSERT(WebSocket.SendText(ws, "Hello") = WebSocket.Ok);
  ASSERT(WebSocket.Receive(ws, message) = WebSocket.Ok);
  ASSERT(Console.PrintLine("Client: " + message.text) = IO.Ok);
  ASSERT(message.text = "You said: Hello");
  ASSERT(WebSocket.Close(ws, WebSocket.Normal, "") = WebSocket.Ok)
END Visit;

PROCEDURE main(): INTEGER;
VAR listener: TCP.Listener; stream: TCP.Stream; here: IP.Endpoint; port: INTEGER;
    child: Children.Child; outcome: Children.Outcome; program: STRING; args: ARRAY 1 OF STRING;
BEGIN
  IF Process.Argument(0, args[0]) = Process.Ok THEN Visit(args[0])
  ELSE
    ASSERT(IP.ParseEndpoint("127.0.0.1:0", here)); ASSERT(TCP.Listen(listener, here, 8) = IO.Ok);
    ASSERT(TCP.Port(listener, port) = IO.Ok); args[0] := Text.FromInt(port);
    ASSERT(Process.ProgramName(program) = Process.Ok);
    ASSERT(Children.Start(child, program, args, 1) = Children.Ok);
    ASSERT(WebSocket.NextStream(listener, stream, 10000) = WebSocket.Ok); Serve(stream);
    ASSERT(Children.Wait(child, 10000, outcome) = Children.Ok); ASSERT(Children.Succeeded(outcome));
    ASSERT(TCP.CloseListener(listener) = IO.Ok)
  END
RETURN 0 END main;
END Main.
```

This serves one visitor at a time. **A server for many, or for strangers, looks different**: [`examples/many`](examples/many/src/Loop.ob) serves up
to 1000 connections in one process, and nobody holds up the others. [More about that](#in-front-of-the-internet-and-what-a-stranger-can-do).

## Install

The commands below use a Unix shell. Gritpack shows you the [Oberon](https://oberonlang.org) compiler licence and asks you to accept it.

```sh
curl -fsSL https://get.gritpack.org/install/gritpack | sh
export PATH="$HOME/.frogfish/gritpack/bin:$PATH"
gritpack install oberon
oberon new demo
cd demo
gritpack add @oberon/websocket 1.0.0
gritpack add @oberon/stdlib 1.0.0
```

Then put the program above in `src/main.ob` and run it with `oberon run`.

It is written for Oberon 1.2.0 or later. It was tested with 1.2.0, 1.3.0 and 1.3.1, see [What was checked](#what-was-checked). On Linux add `--crt -l c` to `oberon build` and `oberon run`, since the random numbers come from the C library there. macOS needs no such flag.

## A server

```oberon
PROCEDURE NextStream*(VAR listener: TCP.Listener; VAR stream: TCP.Stream; millis: INTEGER): INTEGER;
PROCEDURE Accept*(VAR ws: Socket; VAR stream: TCP.Stream; origins: STRING): INTEGER;
```

`NextStream` waits for the next connection. `Failed` means that the system has no room, or, on macOS, that somebody hung up before he was let in: a server
that goes on calls it again after a moment. `Accept` reads the request and either opens the WebSocket
or sends an HTTP refusal.

**`origins` lists the web pages that may connect.** Any page on the web can make a visitor's browser
open a WebSocket to your server, with the visitor's cookies. Only the Origin check stops it. Separate
several origins with spaces: `"https://example.com http://localhost:8080"`. Give each as browsers send
it: scheme and host, a port only if it is not the default, and no path. A list that could never match,
such as one with a path, a wildcard inside, or an address in another form than browsers use (`http://[0:0::1]` instead of `http://[::1]`), is
refused with `InvalidRange`. A host with letters outside ASCII stands there as
browsers send it, `https://xn--caf-dma.example`.

| Entry | Admits |
|---|---|
| `https://example.com` | Pages of exactly this origin |
| `WebSocket.NoOrigin` | Programs that send no Origin, as most clients outside browsers do |
| `WebSocket.AnyOrigin` | Everyone |

After `Accept`, `Target(ws)` is the request target, such as `/chat?room=1`, and
`Header(ws, "Cookie", value)` finds a header field. To turn someone away for what they say, call
`Close(ws, WebSocket.PolicyViolation, "")`.

## A client

```oberon
PROCEDURE Connect*(VAR ws: Socket; VAR stream: TCP.Stream; url: STRING): INTEGER;
```

Call `TCP.Connect` first. `Connect` accepts the stream when that returned `IO.Ok` or `IO.WouldBlock`,
and finishes the connection itself. The library does not look up host names.

`@oberon/uri` reads the address, as it does for `@oberon/http`, so both send the same `Host` for the same address. `url` must be escaped:
a space, brackets in a query or a letter outside ASCII give `InvalidRange`, and so do a user, a password and a part after `#`. The client of
`@oberon/http` differs there: it escapes the brackets, and leaves out the part after `#`. Take the name
and the port for `TCP.Connect` with `URI.Strings.Split` from the same text, not with a search of your own.

The handshake key and the mask of each frame come from the operating system's random source, through
`Crypto.Random`. If the system refuses, you get `NoRandom`, and nothing goes out without a mask.

## Messages

```oberon
PROCEDURE Receive*(VAR ws: Socket; VAR message: Message): INTEGER;
PROCEDURE SendText*(VAR ws: Socket; text: STRING): INTEGER;
PROCEDURE SendBytes*(VAR ws: Socket; data: BYTES): INTEGER;
PROCEDURE Ping*(VAR ws: Socket): INTEGER;
PROCEDURE Close*(VAR ws: Socket; code: INTEGER; reason: STRING): INTEGER;
```

`message.kind` is `Text`, with the content in `message.text`, or `Binary`, with the content in
`message.data`.

`Receive` returns `TimedOut` when no whole message has arrived in `receiveMillis`. That is harmless: nothing
is lost, and you may call again. A message that has begun and then stops coming ends the connection with
`Lost`, see `timeoutMillis`. `Closed` means that the peer has closed properly. `CloseCode(ws)` and
`CloseReason(ws)` tell why. **After any other failure of these calls the connection has ended**, and
`IsOpen(ws)` is FALSE. A send that comes to a halt also ends it, with `Lost`, because half a
message cannot be taken back.

**When the peer has hung up**, `Receive` still gives you the messages that are here, one by one, then `Closed` if his Close is among them, and else `Lost`.
**A send that fails ends the connection at once**, and messages that you have not received yet are dropped. If his Close is found among the first
64 KiB of them, `CloseCode` and `CloseReason` tell it. When a connection breaks, the system itself may throw away what was still unread. So a code tells
why the peer left, and `NoClose` does not prove that he gave no reason. The same holds in `Receive`, if the peer is still there but too slow to take the
answer to his Ping, or what waits in the queue.

**What still waits in the queue when he hangs up is lost**, also if `Receive` then gives `Closed`. The queue exists only after `AttachToLoop`. Whoever has to
know that a message arrived needs an answer from the peer.

`Close` sends the code, waits for the peer's answer and closes the stream. Messages that arrive
meanwhile are dropped. Closing twice is harmless. Use `Normal`, `GoingAway`, `PolicyViolation`,
`InternalError`, or your own code from 3000 to 4999.

**Who closes the stream.** `Accept` and `Connect` move the stream into `ws`. From then on the library
closes it, after every failure too. You only need to call `Close` on a socket that is still open. After
`InvalidRange`, `Busy`, `Unsupported` and `NoRandom` from `Accept` or `Connect`, the stream is still yours.

Pings are answered only while `Receive` runs, so call it regularly. After `AttachToLoop` one answer stands for all Pings that one `Receive` takes.

## Settings

`AcceptWith` and `ConnectWith` take a `Settings` record as one more argument. Zero or empty means the default.

| Field | Default | Meaning |
|---|---|---|
| maxMessage | 16777216, and 65536 after `AttachToLoop` | The most bytes in one received message |
| handshakeMillis | 10000 | For the whole handshake. It ends then whatever moves, because it is only a head |
| receiveMillis | 60000 | How long one `Receive` waits. `Unlimited` waits until something comes |
| timeoutMillis | 30000 | For each message from its first byte on, when it is sent and when it comes. A longer one goes on as long as `leastRate` moves in each such time |
| leastRate | 1024 | Bytes a second. When a message comes, only its content counts |
| longestMillis | `Unlimited` | The end of a message, whatever moves |
| closeMillis | 5000 | For the peer to answer a Close and hang up |
| maxQueued | 65536 | Only after `AttachToLoop`: how much may wait for the peer before `QueueFull`. At least 1024 |
| protocols | none | Subprotocols, best first, separated by spaces. `Protocol(ws)` is the agreed one |
| headers | none | Client: more header lines, such as `"Authorization: Bearer abc"`, separated by `\n` |

So a large message over a slow line may take as long as it needs, and a peer that sends a byte now and then
cannot hold anything up. The time of a message that is coming runs only while `Receive` does, so your
program may do something else between two calls. After `AttachToLoop` it always runs. A `Receive` that must answer a Ping or a failure can take
`timeoutMillis` or `closeMillis` in addition.

## Statuses

| Status | Meaning |
|---|---|
| Ok | Done |
| InvalidRange | An argument cannot be used. Nothing changed |
| Busy | The socket is open already. Nothing changed |
| TimedOut | The time ran out |
| Later | Only after `AttachToLoop`: no whole message is here yet |
| QueueFull | Only after `AttachToLoop`: the peer does not take what waits already. Nothing was sent |
| Closed | The peer has closed properly, or the connection had ended before |
| Lost | The connection broke, or a message moved too slowly |
| ProtocolError, InvalidText, TooLarge | The peer broke a rule, sent text that is not UTF-8, or sent too much. It was told so with code 1002, 1007 or 1009 |
| Syntax, NotUpgrade, WrongVersion, Forbidden, TooLarge | Server: the request was refused with HTTP 400, 426, 426, 403 or 431 |
| Refused, BadReply, Syntax | Client: the server answered with another HTTP status, see `ResponseStatus(ws)`, or its handshake was wrong |
| Unsupported | The URL starts with `wss:`. TLS is not supported |
| NoRandom | The system gave no random bytes |
| Failed | The system refused a request, for example for want of file handles |

`TooLarge` from `Close` means a reason of more than 123 bytes, and changes nothing.
`WebSocket.Describe(status)` gives a short sentence for each status.

## Many visitors in one loop

```oberon
PROCEDURE AttachToLoop*(VAR ws: Socket; VAR stream: TCP.Stream; received: BYTES; settings: Settings): INTEGER;
PROCEDURE Advance*(VAR ws: Socket): BOOLEAN;
PROCEDURE Watch*(VAR ws: Socket; VAR events: Host.Events.Handle; token: INTEGER): INTEGER;
PROCEDURE HasMore*(ws: Socket): BOOLEAN;
PROCEDURE Wants*(ws: Socket): INTEGER;
```

The calls above wait for the other side, and meanwhile everybody else waits too. After `AttachToLoop`, in place of `Attach`, **no call for this
connection waits**:

| Call | What is different |
|---|---|
| `Receive` | Takes what is there. `Later` if that is no whole message yet |
| `SendText`, `SendBytes`, `Ping` | What the system does not take at once waits in a queue. `QueueFull` if `maxQueued` bytes wait already. Then nothing was sent, and the connection goes on |
| `Close`, and `Receive` after a broken rule or the Close of the peer | Begins the closing and returns |

Call `Watch(v.ws, events, token)` once, right after `AttachToLoop`. From then on every call keeps the events up to date. Then, each time the
events tell of a connection, and once a second for every connection because no event tells that a time is over, do this
([whole program](examples/many/src/Loop.ob)):

```oberon
status := WebSocket.Receive(v.ws, message);
IF status = WebSocket.Ok THEN ... END;                  (* answer it *)
stays := WebSocket.Advance(v.ws);                       (* send what waits, go on with a closing *)
hasMore := stays & WebSocket.HasMore(v.ws)              (* a second message came with the first: no event will tell, so do not wait *)
```

**Take one message, and then go on to the others.** `WHILE Receive(...) = Ok DO` looks right, but somebody who never stops sending keeps you for
himself. Take all events that are there, or some hundred, before you go to those with `hasMore`. With one event for each such round, a visitor waits as many
rounds as there are busy strangers before him.

If `stays` is FALSE, the connection has ended, its stream is closed, and you forget it. That is so for every failure, so nothing else needs a
check. While `maxQueued` bytes or more wait, `Receive` takes nothing, so there is always room to answer the message that it gave you.

**Send to others** at any time, as a chat does. The events tell when the other connection can take the rest, and nothing has to be called for it:

```oberon
FOR i := 0 TO LEN(visitors) - 1 DO
  IF visitors[i] # NIL THEN status := WebSocket.SendText(visitors[i].ws, text) END
END
```

`QueueFull` means that he has not read what you sent before. Either he misses this message, or you say good-bye with `Close(ws, WebSocket.PolicyViolation, "too slow")`.
After every other failure he has gone, and the round of once a second finds that.

If you have your own way to wait, `Wants(ws)` says for what: `TCP.Readable`, `TCP.Writable` or `TCP.Both`.

**What 1,000 strangers cost.** One connection takes about 9 KB, a half message up to `maxMessage`, and answers that nobody reads up to
`maxQueued` and the last one that you sent. In a loop the default of both is 65536, so with answers as long as the messages that is about 200 KB for
each at the worst, and 200 MB for 1,000. The example adds 16 KB for the request. It is all given back when they leave or their time is over.
Measured on a Mac at commit b0d2607: 26 MB for 990 connections of the example, and less than 100 MB when each has sent 64,000 bytes of a message and leaves answers unread.
Each connection needs one file handle of the system, and two if it came with `Accept`, `Attach` or `Connect`, which wait. A shell on the Mac often
allows only 256: `ulimit -n 4096` before the start. If none is left, `TCP.Accept` fails. Linux then keeps the visitor at the door, and the events
tell of him again at once, so do not watch the listener for a moment. But on macOS `TCP.Accept` fails in the same way for a visitor who hung up before
he was let in, and he may not hold up the others. The example asks the system for a file handle to tell the two apart. It rests for 0.1 s if there is
none, and after 129 failures in a row, since a lack of memory shows itself in no other way. So a stranger who comes and leaves without a pause can cost
the others 0.1 s for each 129 times, and nothing before that.

## Your own HTTP server

`WebSocket.Handshake` works on text and has no socket.

```oberon
PROCEDURE Answer*(head: BYTES; origins, protocols: STRING; VAR agreed: Agreement): INTEGER;
PROCEDURE Refusal*(status: INTEGER): STRING;
PROCEDURE ValidPolicy*(origins, protocols: STRING): BOOLEAN;
PROCEDURE Ask*(url, protocols, headers: STRING; nonce: Nonce; VAR request: STRING): INTEGER;
PROCEDURE Check*(head: BYTES; nonce: Nonce; protocols: STRING; VAR agreed: Agreement): INTEGER;
PROCEDURE StatusCode*(head: BYTES): INTEGER;
PROCEDURE Header*(head: BYTES; name: STRING; VAR value: STRING): BOOLEAN;
```

A server gives `Answer` the request head through its blank line. `Truncated` means that the blank line
is missing. After `Ok`, send `agreed.response` and pass the stream to `WebSocket.Attach` or `AttachToLoop`, together with
the bytes that followed the head. Otherwise send `Refusal(status)`. Requests with a body are refused,
and a head may have at most 16384 bytes. `@oberon/http` cannot hand over an upgrade yet.
`ValidPolicy` tells at the start of a program whether `Answer` can use its lists. `StatusCode` gives a client the code after `Refused`.

## Frames without a heap

`WebSocket.Reader` and `WebSocket.Writer` work on byte arrays that you own, in pieces of any size. They
compile with `--heap none`.

```oberon
(* WebSocket.Reader: role is the side that reads, Server or Client *)
PROCEDURE Open*(VAR r: Reader; role, maxFrame, maxMessage: INTEGER): INTEGER;
PROCEDURE Next*(VAR r: Reader; VAR data: ARRAY OF BYTE; VAR input, part: Bytes.Range): INTEGER;
PROCEDURE Finish*(VAR r: Reader): INTEGER;

(* WebSocket.Writer: role is the side that writes *)
PROCEDURE Open*(VAR w: Writer; role: INTEGER): INTEGER;
PROCEDURE SetKey*(VAR w: Writer; key: Key): INTEGER;
PROCEDURE Start*(VAR w: Writer; kind, length: INTEGER; final: BOOLEAN): INTEGER;
PROCEDURE Step*(VAR w: Writer; src: ARRAY OF BYTE; VAR input: Bytes.Range;
                VAR dst: ARRAY OF BYTE; VAR room: Bytes.Range): INTEGER;
```

`Next` reads `data[input]`, moves `input` on, and unmasks inside `data`. Call it until it returns
`NeedInput`.

| Status of `Next` | Meaning |
|---|---|
| NeedInput | `input` is used up |
| Data | `part` is the next piece of a message, inside `data`. `Kind` says Text or Binary |
| EndOfMessage | The message is complete |
| Control | A Ping, Pong or Close has arrived. See `Kind`, `ReadControl` and `CloseCode` |
| Closed | A Close came earlier. Nothing more is read |
| Any other | The stream has failed for good. `ErrorAt` is the offset where it was noticed |

The limits are checked when a frame's header is complete, before any of its content is delivered. Text
is checked before each piece is delivered, but a later piece of the same message can still fail.

The writer takes a frame's `length` at `Start` and the content in any number of `Step` calls, until
`Done`. A client must call `SetKey` with a fresh unpredictable key before each frame. The writer refuses
to use a key twice.

## Limits and what is not supported

- No TLS, no extensions such as compression, no host name lookup, no HTTP proxies.
- One call at a time. While a large `Send` waits, nothing is read, and after `AttachToLoop` nothing while `maxQueued` bytes wait. If both
  sides send more than the system can hold and neither reads, `timeoutMillis` ends the connection.
- `AttachToLoop` is for servers. A client always waits.
- Do not copy a `Socket`: both copies would use one stream. It holds two buffers of 4096 bytes.
- Memory running out while a message grows is a trap, as everywhere in Oberon. `maxMessage` is the
  protection against it.
- [LIMITS.md](LIMITS.md) has every number, and why it is there.

## In front of the internet, and what a stranger can do

**`wss://` is missing, for the client and the server.** The library has no TLS, so everybody on the way can read and change what goes over
`ws://`. Until it has, put a reverse proxy on the same computer, which speaks `wss://` to the outside and passes `Upgrade`, `Connection` and `Origin` on, and let your program listen at 127.0.0.1
only. The proxy also has to limit how many connections one address has. This library cannot, because it is not told where a connection
comes from.

**`Accept` serves one connection, and all others wait for it.** A stranger who says nothing keeps everybody else out for `handshakeMillis`. That is
fine for one visitor on your own computer, and not for a public server. For many visitors read the request yourself as it arrives, call
`Handshake.Answer` once it is whole, and then [`AttachToLoop`](#many-visitors-in-one-loop). [`examples/many`](examples/many/src/Loop.ob) does that for up to
1000 connections in one process, and nothing in it waits for one of them. Who says nothing, stops in the middle of a request or a message, reads no
answer or does not hang up takes one place until his time is over: 5 seconds in the example, and 2 for hanging up. A stranger who does all that
right can still take a place for as long as he likes. And although nobody waits for a stranger, one process does one thing at a time: with 100 who
send as fast as they can, a visitor waited 381 ms in the middle and 570 ms at the worst, and with 300 up to 1,758 ms, measured on a busy Mac at commit 4ab447e. So somebody has to limit the places of one address.

| Somebody | Then |
|---|---|
| sends the request byte by byte | `Accept` ends after `handshakeMillis`, however steadily it comes |
| sends a message slowly, or takes one slowly | `Lost`, when less than `leastRate` moved in one `timeoutMillis`. Empty frames and Pings do not count |
| sends a huge message | `TooLarge` and the code 1009 when the header of a frame says so, before its content is read |
| sends a huge head, or two requests in one | 431 above 16384 bytes. A request with a body is refused |
| sends a frame without a mask, a reserved bit, a wrong length or text that is no UTF-8 | The connection ends with the code 1002 or 1007, and `Receive` says which |
| opens it from a web page elsewhere | 403, unless `origins` names that page |

## Speed

Oberon 1.3.0 with `-O`, between two processes on one computer, there and back. The client masks what it sends, and the server unmasks it.
The computer was at work with other things:

| Message | Apple M1, macOS |
|---|---|
| Text of 5 bytes | 55 to 82 µs |
| Text of 1 MiB | 135 to 137 ms |
| 1 MiB of bytes | 49 to 55 ms |

`benchmarks` measures it on your computer: `oberon run --release --member benchmarks`, in a clone as the next section makes it.

## What was checked

All tests pass on macOS arm64 with Oberon 1.2.0, 1.3.0 and 1.3.1, and on Linux x86-64 with 1.3.1. An earlier state of its server has
talked to the WebSocket client of Node.js and to hand-made strangers on macOS. **No browser has been tried, and no other implementation as a server.**

- `tests/frames` runs with `--heap none`: the examples of RFC 6455, every framing rule broken at least
  once, and 164 seeded sessions with what a separate reader makes of them, many cut at every byte.
- `tests/handshake` has the RFC's example, accept keys computed apart from the library, each requirement broken
  once, and seeded damage.
- `tests/addresses` gives 85 addresses, most of them nasty, to this library and to the client of `@oberon/http`. Both refuse each of them, or both
  send the same `Host` and the same target.
- `tests/whole` has the library at both ends: texts around the size of its blocks, with characters of one to four bytes and NUL. And one peer reads
  nothing until the system itself takes no more.
- `tests/loop` has both ends of `AttachToLoop` in one process, where a call that waited would wait for itself: messages that come together, a queue
  that is full, Pings that nobody reads the answers of, every way to close, and every time. The TCP module is replaced by one that keeps 256 KiB
  for a connection, so that the system need not hold megabytes for an end that does not read.
- `tests/ends` has no network: its peers exist only in the program, and the system refuses what is written to them. What they said before is
  still heard, by calls that wait and in a loop. Nothing is written after a refusal, and nobody waits for a peer who is there after all.
- `examples/many/Test.ob` sets 40 strangers on the example that break a rule, that say good-bye and stay, or that send half a message and
  then Pings, and 5 that send until the server takes nothing more, 512 KiB each at most, and read nothing. A visitor who comes meanwhile has his answer within a second.
  There are no more of them, and the TCP module is that of `tests/loop`, so that the test does not use up the network memory of the computer. With 300 it passed at commit 7750698.
- `examples/many/Door.ob` has no network: its visitors exist only in the program. 1, 100 and 128 hang up before somebody comes in, and he does not wait
  for them. Without file handles or memory the door rests, and nobody asks again and again.
- `examples/many/Handles.ob` runs the example with few file handles, and none is left when a visitor comes: the program rests, and lets him in later.
- `tests/oracle` is that separate reader, with its own SHA-1, and shares nothing with the library. It writes
  the stored sessions and keys, and `same.sh` there checks that they are still the same.
- `tests/socket` runs the library over loopback against a scripted peer in a second process. The peer
  sends single bytes, pauses, vanishes, never reads, and breaks one rule at a time. The random
  source is replaced by a scripted one, so that the peer can check the masks and the source can fail. The TCP module is replaced
  too: a slow peer is one for whom it takes only a little at a time, so that the system need not hold megabytes for him.
- `tests/choppy` replaces the TCP module by one that moves at most three bytes and blocks every other time.

## Running the tests

```sh
git clone https://github.com/frogfishio/oberon-websocket.git
cd oberon-websocket
gritpack sync
oberon run --release --member tests/frames
oberon run --release --member tests/handshake
oberon run --release --member tests/addresses
oberon run --release --member tests/whole
```

The tests open at most 43 connections on this computer at once, and one of them has the system hold what it can for a peer who does not read, 1 MiB
at most on macOS and 12 MiB on Linux.

Exit status 0 means that every test passed. A failure names the line that failed. On Linux add
`--crt -l c` to `oberon run`.

`tests/loop`, `tests/ends`, `tests/socket`, `tests/choppy`, `examples/many/Test.ob` and `examples/many/Door.ob` need more, because they replace modules of other packages. Clone `oberon-crypto`, `oberon-encoding`,
`oberon-stdlib` and `oberon-uri` next to this repository and run `gritpack workspace init` in the folder that holds them all. Then copy these over
the modules with the same names, run the test there, as `oberon run --member oberon-websocket/tests/socket`, and put the old modules back. After `tests/ends` and
`Door.ob` also delete `oberon-stdlib/src/Host`, which the standard library does not have:

| Test | Copy | To |
| --- | --- | --- |
| `tests/socket` | `tests/socket/provider/Crypto` | `oberon-crypto/src` |
| `tests/socket` | `tests/socket/stdlib/Net` | `oberon-stdlib/src` |
| `tests/choppy` | `tests/choppy/provider/Net` | `oberon-stdlib/src` |
| `tests/loop`, `examples/many/Test.ob` | `tests/loop/stdlib/Net` | `oberon-stdlib/src` |
| `tests/ends`, `examples/many/Door.ob` | `tests/door/stdlib/Host` and `tests/door/stdlib/Net` | `oberon-stdlib/src` |

## Licence

MIT, see [LICENSE](LICENSE).
