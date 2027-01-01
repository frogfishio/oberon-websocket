# Limits

## control-payload
- Value: 125
- Why: RFC 6455 section 5.5 limits each control-frame payload to 125 bytes. Buffering one whole control payload lets the decoder validate its complete close reason and lets the sender queue control frames without retaining the caller's control buffer.
- At the limit: A 125-byte control payload is accepted if the caller's frame limit allows it. Larger controls are rejected as protocol errors on input and invalid input on output; nothing is admitted to the output queue.

## frame-header
- Value: 14, 4, 3, 2, 8, 10, 126, 127, 65535, 65536
- Why: RFC 6455 section 5.2 specifies a two-byte base header, extended payload lengths, and a four-byte mask; a masked extended header is at most 14 bytes. The length boundaries select the required minimal wire encoding; opcode 8 starts the control-opcode range. The mask-copy loop ends at index 3 and a 64-bit-length header without its mask is 10 bytes.
- At the limit: The decoder rejects nonminimal extended lengths and an invalid high bit. The sender chooses the shortest encoding and preserves its mask across partial drains.

## upgrade-fields
- Value: 2, 16, 20, 23, 24, 25, 28, 35, 36, 37, 60
- Why: RFC 6455 sections 4.1 and 4.2.2 define version 13, a Base64 key decoding to 16 bytes, a 36-byte GUID, a 20-byte digest, and its encoded response. The challenge is 24 encoded key bytes plus the 36-byte GUID. The 24-byte name scratch fits the longest recognized header name; longer names cannot match one. The 25-character comparison buffer holds that name and its terminator. The 37-character GUID buffer includes its terminating zero; the key and GUID copy loops end at indices 23 and 35 respectively.
- At the limit: The adapter rejects a key that is not exactly canonical or does not decode to 16 bytes, rejects other version values, and asks the callback for exactly 20 digest bytes. Other header names remain HTTP parser data and are not restricted by this scratch array.

## close-payload
- Value: 2
- Why: RFC 6455 section 5.5.1 defines a close status as two network-order bytes; any reason follows it as UTF-8.
- At the limit: An empty close is valid, a one-byte close is rejected, and a two-byte close has its status checked before delivery or queuing.
