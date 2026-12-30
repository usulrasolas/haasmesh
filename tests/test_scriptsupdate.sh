# signscripts.sh + updatehaasmesh.sh end to end: a node only installs scripts signed with your key
. "$(dirname "$0")/lib.sh"
if ! command -v usign >/dev/null 2>&1; then
  U=${HAASMESH_USIGN:-${TMPDIR:-/tmp}/haasmesh-usign/usign}
  [ -x "$U" ] || { echo "FAIL - usign not available (run test_release.sh first: it builds it)"; exit 1; }
  PATH="$(dirname "$U"):$PATH"; export PATH
fi
unset http_proxy HTTP_PROXY https_proxy HTTPS_PROXY
PORT=$((20000 + ($$ + 7) % 20000))
mkdir -p "$TMP/key"; usign -G -c test -s "$TMP/key/sec" -p "$TMP/key/pub" >/dev/null 2>&1; usign -G -s "$TMP/key/sec2" -p "$TMP/key/pub2" >/dev/null 2>&1
# a small git repository standing in for this one
G="$TMP/repo"; mkdir -p "$G/script" "$G/etc/haasmesh"; cp "$REPO/script/signscripts.sh" "$G/script/"; echo 'echo setup' > "$G/script/setupnode.sh"; echo v1 > "$G/marker"
cp "$TMP/key/pub" "$G/etc/haasmesh/firmware.pub"
(cd "$G" && git init -q && git add -A && git -c user.name=t -c user.email=t@t commit -q -m one)
sign() { (cd "$G" && sh script/signscripts.sh "$@" > "$TMP/sign.out" 2>&1); }
check  "signscripts.sh packs and signs the committed scripts" sign "$TMP/key/sec" 202612301000
REL="$G/scripts-release"
for f in haasmesh-scripts.tar.gz scripts-version.txt scripts.sha256sums scripts.sha256sums.sig; do check "the release holds $f" test -s "$REL/$f"; done
echo dirty > "$G/marker"
refute "signscripts.sh refuses uncommitted changes (it would sign something other than what you reviewed)" sign "$TMP/key/sec" 202612301001
(cd "$G" && git checkout -q marker)
refute "signscripts.sh refuses a secret key that does not match the committed public key" sign "$TMP/key/sec2" 202612301001
refute "signscripts.sh refuses a version that is not 12 digits" sign "$TMP/key/sec" 2026
check  "signing again after the refusals works" sign "$TMP/key/sec" 202612301000
cp -r "$REL" "$TMP/rel.orig"

if command -v busybox >/dev/null 2>&1; then busybox httpd -f -p 127.0.0.1:$PORT -h "$REL" &
else (cd "$REL" && exec python3 -m http.server --bind 127.0.0.1 $PORT >/dev/null 2>&1) & fi
HTTPD=$!; trap 'kill $HTTPD 2>/dev/null; rm -rf "$TMP"' EXIT
i=0; until wget -q -O /dev/null "http://127.0.0.1:$PORT/scripts-version.txt" 2>/dev/null || [ $i -ge 50 ]; do i=$((i+1)); sleep 0.1; done
restore() { rm -rf "$REL"/*; cp "$TMP/rel.orig"/* "$REL"/; }
N="$TMP/node"; mkdir -p "$N/haasmesh/script"; echo old > "$N/haasmesh/marker"
update() { # update <installed scripts version or ""> <firmware version> <pubkey>
  n=$((${n:-0}+1)); rm -f "$N/sv" "$TMP/setup.ran"; [ -z "$1" ] || echo "$1" > "$N/sv"; echo "$2" > "$N/fv"
  HAASMESH_SC_BASE=http://127.0.0.1:$PORT HAASMESH_FW_PUBKEY="$3" HAASMESH_SC_ROOT="$N" HAASMESH_SC_VERFILE="$N/sv" HAASMESH_FW_VERFILE="$N/fv" \
  HAASMESH_SC_WORKDIR="$TMP/sc$n" HAASMESH_SC_SETUP="touch $TMP/setup.ran" sh "$REPO/script/updatehaasmesh.sh" > "$TMP/out" 2> "$TMP/err"
}
check  "a node with older scripts installs the signed release" update 202601010000 202601010000 "$TMP/key/pub"
check  "the new scripts are in place" grep -qx v1 "$N/haasmesh/marker"
check  "setupnode.sh was run" test -e "$TMP/setup.ran"
check  "the installed version is recorded" grep -qx 202612301000 "$N/sv"
update 202612301000 202601010000 "$TMP/key/pub"
check  "the same release is not installed again" grep -q "No new scripts" "$TMP/out"
refute "and setupnode.sh is not run again" test -e "$TMP/setup.ran"
update "" 202612310000 "$TMP/key/pub"
check  "scripts older than the installed firmware are not installed (no downgrade after a firmware update)" grep -q "No new scripts" "$TMP/out"
echo old > "$N/haasmesh/marker"
refute "a release signed with another key is refused" update 202601010000 202601010000 "$TMP/key/pub2"
check  "it says the signature is bad" grep -q "BAD SIGNATURE" "$TMP/err"
check  "the old scripts stay" grep -qx old "$N/haasmesh/marker"
refute "setupnode.sh is not run" test -e "$TMP/setup.ran"
echo x >> "$REL/haasmesh-scripts.tar.gz"
refute "an archive changed after signing is refused" update 202601010000 202601010000 "$TMP/key/pub"
check  "the old scripts stay after a tampered archive" grep -qx old "$N/haasmesh/marker"
restore; echo 209912310000 > "$REL/scripts-version.txt"
refute "a changed version file is refused" update 202601010000 202601010000 "$TMP/key/pub"
restore; echo CHANGE_ME > "$TMP/key/ph"
refute "the placeholder key refuses every script update" update 202601010000 202601010000 "$TMP/key/ph"
refute "the updater no longer pulls unsigned code with git or from a branch archive" grep -qE "git pull|archive/refs/heads" "$REPO/script/updatehaasmesh.sh"
finish
