#!/bin/sh
# claude-parity-apply.sh -- unpack a parity tar into the Claude home volume.
#
# Usage: claude-parity-apply.sh TAR TARGET [SETTINGS_TEMPLATE]
#   TAR       tar built by tools/Export-ShieldParity.ps1 (paths relative to .claude)
#   TARGET    the .claude dir, e.g. <claude-home volume>/_data/.claude
#   SETTINGS_TEMPLATE  optional; copied to TARGET/settings.json ONLY if absent
#
# Env: OWNER (default 1000:1000, the in-container claude user)
#      CHOWN_CMD (default chown; tests stub it)
#
# Idempotent: a second run over the same tar leaves an identical tree.
# Refuses tars with absolute paths, '..' segments, or link entries.
# POSIX sh only (runs on Android's toybox/busybox userland).
set -eu

[ $# -ge 2 ] || { echo "usage: $0 TAR TARGET [SETTINGS_TEMPLATE]" >&2; exit 2; }
TAR_FILE=$1
TARGET=$2
SETTINGS=${3:-}
OWNER=${OWNER:-1000:1000}
CHOWN_CMD=${CHOWN_CMD:-chown}

[ -f "$TAR_FILE" ] || { echo "no such tar: $TAR_FILE" >&2; exit 2; }

# Validate before touching anything.
if tar -tf "$TAR_FILE" | grep -Eq '(^/|(^|/)\.\.(/|$))'; then
  echo "refusing: tar has absolute or .. paths" >&2; exit 3
fi
if tar -tvf "$TAR_FILE" | grep -Eq '^[lh]'; then
  echo "refusing: tar has link entries" >&2; exit 3
fi

mkdir -p "$TARGET"
tar -xf "$TAR_FILE" -C "$TARGET"

if [ -n "$SETTINGS" ] && [ ! -e "$TARGET/settings.json" ]; then
  [ -f "$SETTINGS" ] || { echo "no such settings template: $SETTINGS" >&2; exit 2; }
  cp "$SETTINGS" "$TARGET/settings.json"
fi

# Windows tar.exe stamps 0777; strip group/other write.
chmod -R go-w "$TARGET"
"$CHOWN_CMD" -R "$OWNER" "$TARGET"
echo "applied $TAR_FILE -> $TARGET"
