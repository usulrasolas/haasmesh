# setupnodebuild.sh must make it hard to ship a gateway with no password, or to publish an image with keys inside
. "$(dirname "$0")/lib.sh"
mkstub "$TMP/bin" make 'exit 0'
export HAASMESH_VERSION=202612300000 HAASMESH_SKIP_LUCI_PIN=1
H="$TMP/home"; mkdir -p "$H"
secrets() { { printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\n"; printf '%s\n' "$@"; } > "$H/.haasmesh-secrets"; }
run() { t=$1; shift; (cd "$t" && HOME="$H" sh haasmesh/script/setupnodebuild.sh "$@" >"$t/out.log" 2>&1); }

# ---- arguments
secrets "ROOT_PW='correct horse 42'"
t=$(fake_tree)
refute "a misplaced flag (rt3200 --publish) is refused, not built as a local image" run "$t" rt3200 --publish
refute "the refused run leaves no image overlay behind" test -e "$t/files"
check  "a local build succeeds" run "$t" rt3200
refute "a later refused run (--publish rt3200mesh) removes the local overlay with its keys" run "$t" --publish rt3200mesh
refute "no stale overlay is left for a following make" test -e "$t/files"
refute "an unknown extra argument is refused" run "$t" --publish rt3200 extra

# ---- root password
secrets
t=$(fake_tree)
refute "a local build without ROOT_PW is refused" run "$t" rt3200
check  "the refusal names ROOT_PW" grep -q "ROOT_PW" "$t/out.log"
rm -f "$H/.haasmesh-secrets"
refute "an r4s (gateway) build without a secrets file is refused: it would have no root password" run "$t" r4s
secrets
check  "HAASMESH_ALLOW_NO_ROOT_PW=1 builds anyway" env HAASMESH_ALLOW_NO_ROOT_PW=1 sh -c "cd '$t' && HOME='$H' sh haasmesh/script/setupnodebuild.sh rt3200 > out.log 2>&1"
check  "and warns that anyone on the LAN can log in as root" grep -qi "no root password" "$t/out.log"
check  "--publish needs no ROOT_PW" run "$t" --publish rt3200
secrets "ROOT_PW='correct horse 42'"
refute "a secrets path that is set but unreadable is refused, even for r4s" env HAASMESH_SECRETS="$TMP/does-not-exist" sh -c "cd '$t' && HOME='$H' sh haasmesh/script/setupnodebuild.sh r4s > out.log 2>&1"

# ---- the build host's umask must not leak into the image
t=$(fake_tree)
check  "a build under umask 077 succeeds" sh -c "umask 077; cd '$t' && HOME='$H' sh haasmesh/script/setupnodebuild.sh rt3200 > out.log 2>&1"
check  "directories in the image are 755" test "$(stat -c %a "$t/files/etc")" = 755
check  "ordinary files in the image are 644" test "$(stat -c %a "$t/files/etc/config/network")" = 644
check  "scripts in the image stay executable" test -x "$t/files/root/script/hasradio.sh"
check  "the secret files stay private" test "$(stat -c %a "$t/files/etc/haasmesh/rootpw.hash")" = 600

# ---- local images carry a mark in their FILE NAME that the signing script refuses
check  "a local build marks its images in the file name" grep -q '^CONFIG_VERSION_CODE=".*local-keys-inside"$' "$t/.config"
check  "the mark is switched on for file names" grep -qx "CONFIG_VERSION_CODE_FILENAMES=y" "$t/.config"
t=$(fake_tree); run "$t" --publish rt3200
refute "a release build carries no such mark" grep -q "local-keys-inside" "$t/.config"
if command -v usign >/dev/null 2>&1 || [ -x "${HAASMESH_USIGN:-${TMPDIR:-/tmp}/haasmesh-usign/usign}" ]; then
  command -v usign >/dev/null 2>&1 || { PATH="$(dirname "${HAASMESH_USIGN:-${TMPDIR:-/tmp}/haasmesh-usign/usign}"):$PATH"; export PATH; }
  mkdir -p "$TMP/k" "$TMP/w"; cd "$TMP/w"; usign -G -s "$TMP/k/sec" -p "$TMP/k/pub" >/dev/null 2>&1; echo 202612300600 > v
  bad=openwrt-25.12.7-r1-abc-local-keys-inside-release-mediatek-mt7622-linksys_e8450-ubi-squashfs-sysupgrade.itb; echo x > $bad
  refute "signrelease.sh refuses a local image even when its name also says release" env HAASMESH_PUBKEY="$TMP/k/pub" sh "$REPO/script/signrelease.sh" "$TMP/k/sec" v $bad
  refute "nothing is packaged" test -e "$TMP/w/release"
  cd "$REPO"
else echo "SKIP - signrelease check (no usign; run test_release.sh first to build it)"; fi

# ---- a release build must not contain any real key, whatever the wireless file says
t=$(fake_tree); sed -i "s/__MESH_KEY__/RealMeshKey123/" "$t/haasmesh/etc/config/wireless_ea8300"
refute "--publish refuses a wireless file with a real key in it" run "$t" --publish ea8300

# ---- mesh-management key
t=$(fake_tree); rm -f "$H/.haasmesh-meshkey" "$H/.haasmesh-meshkey.pub"; ssh-keygen -q -t ed25519 -N "secret-phrase" -f "$H/.haasmesh-meshkey"
refute "a passphrase-protected mesh-management key is refused (the hub could not use it)" run "$t" r4s
rm -f "$H/.haasmesh-meshkey" "$H/.haasmesh-meshkey.pub"
finish
