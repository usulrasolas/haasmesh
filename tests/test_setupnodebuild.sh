# setupnodebuild.sh: device classes, overlays, build patches, LuCI pin
. "$(dirname "$0")/lib.sh"
mkstub "$TMP/bin" make 'exit 0'          # "make defconfig" keeps .config as written
export HAASMESH_VERSION=202612300000 HAASMESH_ALLOW_NO_ROOT_PW=1
NOSEC="$TMP/home-empty"; SEC="$TMP/home"; mkdir -p "$NOSEC" "$SEC"
printf "MESH_KEY='test-mesh-key-1'\nAP_KEY='test-ap-key-12'\n" > "$SEC/.haasmesh-secrets"
run() { home=$1; t=$2; shift 2; (cd "$t" && HOME="$home" sh haasmesh/script/setupnodebuild.sh "$@" >"$t/out.log" 2>&1); }

mark() { mkdir -p "$1/haasmesh/device/r4s/etc"; echo x > "$1/haasmesh/device/r4s/etc/overlay-marker"; }
t=$(fake_tree); mark "$t"
check  "r4s local build needs no Wi-Fi keys (root-password rule switched off here; see test_buildguards.sh)" run "$NOSEC" "$t" r4s
refute "r4s gets no wireless config" test -e "$t/files/etc/config/wireless"
refute "r4s dhcp is not ignored (it is the hub)" grep -q "option ignore" "$t/files/etc/config/dhcp"
check  "r4s device overlay is copied into files/" test -f "$t/files/etc/overlay-marker"
check  "r4s bootloader patch is copied into the tree" test -f "$t/package/boot/uboot-rockchip/patches/110-nanopi-r4s-1gb-ddr3.patch"
check  "r4s .config selects the R4S profile" grep -qx "CONFIG_TARGET_rockchip_armv8_DEVICE_friendlyarm_nanopi-r4s=y" "$t/.config"
refute "build inputs are not shipped in the image" test -e "$t/files/etc/config/network_r4s"

t=$(fake_tree)
check  "r4s --publish build succeeds" run "$NOSEC" "$t" --publish r4s
check  "r4s --publish prints the release naming instruction" grep -q "EXTRA_IMAGE_NAME=release" "$t/out.log"

t=$(fake_tree); mark "$t"
refute "rt3200 without a secrets file fails" run "$NOSEC" "$t" rt3200
check  "rt3200 with secrets succeeds" run "$SEC" "$t" rt3200
check  "rt3200 fresh node has DHCP ignored" grep -q "option ignore" "$t/files/etc/config/dhcp"
refute "rt3200 does not get the r4s overlay" test -e "$t/files/etc/overlay-marker"
refute "rt3200 does not get the r4s bootloader patch" test -e "$t/package/boot/uboot-rockchip/patches/110-nanopi-r4s-1gb-ddr3.patch"
check  "rt3200 keys are filled in" grep -q "test-ap-key-12" "$t/files/etc/config/wireless"
refute "rt3200 image has no placeholder left" grep -q "__[A-Z_]*KEY__" "$t/files/etc/config/wireless"

t=$(fake_tree); rm "$t/haasmesh/etc/config/wireless_luma"
refute "a radio device without its wireless file fails" run "$SEC" "$t" luma

refute "no managed diffconfig asks for luci-app-commands" sh -c "cat '$REPO'/etc/config/diffconfig_common '$REPO'/etc/config/diffconfig_r4s '$REPO'/etc/config/diffconfig_rt3200 '$REPO'/etc/config/diffconfig_luma '$REPO'/etc/config/diffconfig_ea8300 '$REPO'/etc/config/diffconfig_ew72 | grep -q luci-app-commands"
check  "every managed device has a diffconfig" sh -c "for d in r4s rt3200 luma ea8300 ew72; do test -s '$REPO'/etc/config/diffconfig_\$d || exit 1; done"

t=$(fake_tree); mkdir -p "$t/feeds/luci"
(cd "$t/feeds/luci" && git init -q && git -c user.name=t -c user.email=t@t commit -q --allow-empty -m x)
head=$(git -C "$t/feeds/luci" rev-parse HEAD)
refute "a LuCI feed at the wrong commit fails" run "$NOSEC" "$t" r4s
check  "the failure names the LuCI pin" grep -q "LuCI" "$t/out.log"
check  "a LuCI feed at the pinned commit passes" env HAASMESH_LUCI_PIN="$head" sh -c "cd '$t' && HOME='$NOSEC' sh haasmesh/script/setupnodebuild.sh r4s"
check  "HAASMESH_SKIP_LUCI_PIN=1 skips the check" env HAASMESH_SKIP_LUCI_PIN=1 sh -c "cd '$t' && HOME='$NOSEC' sh haasmesh/script/setupnodebuild.sh r4s"
check  "the built-in pin is the reviewed commit" grep -q "1d5ca2b3b30b378cb4147f9c0cb4d827e5bf7473" "$REPO/script/setupnodebuild.sh"
finish
