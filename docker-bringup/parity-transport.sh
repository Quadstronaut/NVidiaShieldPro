#!/bin/sh
# parity-transport.sh -- move a parity tar to/from the Shield over ssh.
# tar bytes ride ssh stdin/stdout. No base64, no scp/sftp, no rsync
# (dropbear on the Shield ships no sftp-server).
#
# Usage:
#   parity-transport.sh push HOST TAR [REMOTE_DIR]       send TAR, unpack there
#   parity-transport.sh pull HOST OUT_TAR [REMOTE_DIR]   fetch REMOTE_DIR as tar
#   (HOST may be omitted when $SHIELD_SSH_HOST is set)
#
# HOST is an ssh alias or user@host. It comes from the argument or
# $SHIELD_SSH_HOST; it is never hardcoded in this repo.
# REMOTE_DIR default: $SHIELD_PARITY_DIR or .claude (relative to remote home).
# SSH_CMD (default ssh) can be overridden; tests put a stub on PATH instead.
set -eu

usage() { echo "usage: $0 push|pull [HOST] TAR [REMOTE_DIR]  (HOST or \$SHIELD_SSH_HOST)" >&2; exit 2; }
[ $# -ge 2 ] || usage
MODE=$1; shift

# With HOST omitted, the first remaining arg is the tar and host comes from env.
# A tar path and a REMOTE_DIR as the two args are told apart by SHIELD_SSH_HOST
# being set AND the first arg existing as a file (push) or not a bare alias.
if [ -n "${SHIELD_SSH_HOST:-}" ] && { [ $# -eq 1 ] || { [ "$MODE" = push ] && [ -f "$1" ]; }; }; then
  HOST=$SHIELD_SSH_HOST
else
  HOST=$1; shift
fi
[ -n "$HOST" ] || { echo "no host: pass HOST or set SHIELD_SSH_HOST" >&2; exit 2; }
[ $# -ge 1 ] || usage
FILE=$1
REMOTE_DIR=${2:-${SHIELD_PARITY_DIR:-.claude}}
SSH_CMD=${SSH_CMD:-ssh}

case "$REMOTE_DIR" in
  *[!A-Za-z0-9._/-]*) echo "unsafe REMOTE_DIR: $REMOTE_DIR" >&2; exit 2;;
esac

case "$MODE" in
  push)
    [ -f "$FILE" ] || { echo "no such tar: $FILE" >&2; exit 2; }
    # Remote: make dir, unpack stdin. Ownership is fixed by claude-parity-apply.sh.
    "$SSH_CMD" "$HOST" "mkdir -p $REMOTE_DIR && tar -xf - -C $REMOTE_DIR" < "$FILE"
    ;;
  pull)
    TMP="$FILE.part"
    if "$SSH_CMD" "$HOST" "tar -cf - -C $REMOTE_DIR ." > "$TMP"; then
      mv "$TMP" "$FILE"
    else
      rc=$?
      rm -f "$TMP"
      echo "ssh failed (rc=$rc)" >&2
      exit "$rc"
    fi
    ;;
  *) usage;;
esac
