#!/bin/sh
# same.sh PROGRAM FOLDER: the stored modules are those that the oracle writes.
"$1" frames >"$2/frames" && cmp "$2/frames" tests/frames/src/Fixtures.ob || exit 1
"$1" handshake >"$2/handshake" && cmp "$2/handshake" tests/handshake/src/Keys.ob
