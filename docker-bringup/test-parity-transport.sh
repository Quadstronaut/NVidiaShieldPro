#!/bin/bash
# Offline test for parity-transport.sh using a stub ssh on PATH. No network.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
case "$W" in /*/*) ;; *) echo "bad mktemp: $W" >&2; exit 1;; esac
trap 'rm -rf "$W"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$W/bin" "$W/src/skills/a" "$W/remote"
printf 'x\n' > "$W/src/skills/a/SKILL.md"
tar -cf "$W/in.tar" -C "$W/src" .

# Stub ssh: logs argv; runs the remote command locally in $STUB_ROOT so stdin/stdout
# behave like the real thing. STUB_FAIL=1 makes it exit 255 like a dead link.
cat > "$W/bin/ssh" <<'S'
#!/bin/sh
echo "$@" >> "$STUB_LOG"
[ "${STUB_FAIL:-0}" = 1 ] && exit 255
shift
cd "$STUB_ROOT" && sh -c "$*"
S
chmod +x "$W/bin/ssh"
export PATH="$W/bin:$PATH" STUB_LOG="$W/ssh.log" STUB_ROOT="$W/remote"
unset SHIELD_SSH_HOST SHIELD_PARITY_DIR SSH_CMD

# push: tar lands unpacked remotely, host alias reaches ssh
sh "$HERE/parity-transport.sh" push shield-alias "$W/in.tar" .claude || fail "push"
[ -f "$W/remote/.claude/skills/a/SKILL.md" ] || fail "push: file missing remotely"
grep -q '^shield-alias ' "$W/ssh.log" || fail "host alias not passed"
if grep -qi base64 "$W/ssh.log"; then fail "base64 used"; fi

# host from env
SHIELD_SSH_HOST=envhost sh "$HERE/parity-transport.sh" push "$W/in.tar" .claude2 || fail "push env host"
grep -q '^envhost ' "$W/ssh.log" || fail "env host not used"
[ -f "$W/remote/.claude2/skills/a/SKILL.md" ] || fail "env push: file missing"

# pull: tar carries the content
sh "$HERE/parity-transport.sh" pull shield-alias "$W/out.tar" .claude || fail "pull"
tar -tf "$W/out.tar" | grep -q 'skills/a/SKILL.md' || fail "pull tar content"

# failure: ssh down -> non-zero, no half file
if STUB_FAIL=1 sh "$HERE/parity-transport.sh" push shield-alias "$W/in.tar" .claude 2>/dev/null; then fail "push should fail"; fi
if STUB_FAIL=1 sh "$HERE/parity-transport.sh" pull shield-alias "$W/out2.tar" .claude 2>/dev/null; then fail "pull should fail"; fi
if [ -e "$W/out2.tar" ] || [ -e "$W/out2.tar.part" ]; then fail "partial pull file left"; fi

# no host -> non-zero
if sh "$HERE/parity-transport.sh" push 2>/dev/null; then fail "no args should fail"; fi
echo "PASS test-parity-transport"
