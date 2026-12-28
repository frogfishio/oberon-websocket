#!/bin/sh
# handles.sh PROGRAM: run it with few file handles.
program=${1:?program missing}
ulimit -n 64 && exec "$program"
