# WebSocket · incremental framing and explicit upgrade

The bounded frame decoder is implemented pending qualification. A bounded outbound frame cursor is implemented pending qualification. The opt-in server upgrade uses an external SHA-1 provider; transport remains separate work. The caller supplies buffers and limits; no source or output array is retained.

- [ ] Qualify split headers, fragmented text, control interleaving and malformed frames against independent fixtures.
- [x] Add a bounded output cursor, prioritised controls and caller-provided unpredictable client masks.
- [x] Add opt-in server HTTP upgrades for caller-storage HTTP with caller-provided digest and origin policy.
- [ ] Qualify the external digest provider and full dependency integration before release.
- [ ] Integrate transport, peer identity and bounded close timeouts separately.

## Oberon Patterns review

Feed follows reverse communication: consumed bytes and each output event are explicit, while caller arrays remain caller-owned. Its bounded control buffer retains only data that must be delivered whole. The caller must hold text provisionally until the final validated event. Output follows reverse communication too: the cursor advances only when bytes are copied and retains a stable mask; the caller owns and keeps the body immutable. The upgrade adapter applies preflight and commit: it validates retained HTTP fields and obtains the digest before starting either writer. No handbook change is proposed.
