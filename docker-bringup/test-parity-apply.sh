#!/bin/bash
# Offline test for claude-parity-apply.sh. No device, no network, chown stubbed.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
W=$(mktemp -d)
case "$W" in /*/*) ;; *) echo "bad mktemp: $W" >&2; exit 1;; esac
trap 'rm -rf "$W"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
tree_hash() { (cd "$1" && find . -type f | LC_ALL=C sort | while read -r f; do printf '%s ' "$f"; cksum < "$f"; done | cksum); }

mkdir -p "$W/src/skills/demo" "$W/src/skills/council"
printf 'name: demo\n' > "$W/src/skills/demo/SKILL.md"
printf 'name: council\n' > "$W/src/skills/council/SKILL.md"
tar -cf "$W/ok.tar" -C "$W/src" .

# stub chown records its args
cat > "$W/chown-stub" <<'S'
#!/bin/sh
echo "$@" >> "$CHOWN_LOG"
S
chmod +x "$W/chown-stub"
export CHOWN_LOG="$W/chown.log" CHOWN_CMD="$W/chown-stub"

sh "$HERE/claude-parity-apply.sh" "$W/ok.tar" "$W/t" "$HERE/shield-settings.json" >/dev/null || fail "run 1"
[ -f "$W/t/skills/demo/SKILL.md" ] || fail "file not unpacked"
[ -f "$W/t/settings.json" ] || fail "settings not installed"
h1=$(tree_hash "$W/t")
grep -q -- '-R 1000:1000 ' "$CHOWN_LOG" || fail "chown not called with owner"
sh "$HERE/claude-parity-apply.sh" "$W/ok.tar" "$W/t" "$HERE/shield-settings.json" >/dev/null || fail "run 2"
h2=$(tree_hash "$W/t")
[ "$h1" = "$h2" ] || fail "tree differs after second run"

# existing settings.json is never overwritten
echo '{"mine":1}' > "$W/t/settings.json"
sh "$HERE/claude-parity-apply.sh" "$W/ok.tar" "$W/t" "$HERE/shield-settings.json" >/dev/null
grep -q mine "$W/t/settings.json" || fail "settings overwritten"

# link entries refused
ln -s demo "$W/src/skills/link"
tar -cf "$W/link.tar" -C "$W/src" .
if tar -tvf "$W/link.tar" | grep -q '^l'; then
  if sh "$HERE/claude-parity-apply.sh" "$W/link.tar" "$W/t2" >/dev/null 2>&1; then fail "link tar accepted"; fi
  [ ! -e "$W/t2" ] || fail "link tar touched target"
else
  echo "SKIP link case: ln -s made no real symlink on this platform"
fi
# traversal paths refused
printf 'x' > "$W/evil"
tar -cf "$W/evil.tar" -C "$W" --transform 's,^evil,../evil,' evil 2>/dev/null || tar -cf "$W/evil.tar" -P "$W/evil"
if [ -f "$W/evil.tar" ] && tar -tf "$W/evil.tar" 2>/dev/null | grep -Eq '^/|\.\.'; then
  if sh "$HERE/claude-parity-apply.sh" "$W/evil.tar" "$W/t4" >/dev/null 2>&1; then fail "unsafe path tar accepted"; fi
  [ ! -e "$W/t4" ] || fail "unsafe tar touched target"
else
  echo "SKIP traversal case: this tar cannot build unsafe paths"
fi

# missing tar fails
if sh "$HERE/claude-parity-apply.sh" "$W/nope.tar" "$W/t3" >/dev/null 2>&1; then fail "missing tar accepted"; fi
echo "PASS test-parity-apply"
