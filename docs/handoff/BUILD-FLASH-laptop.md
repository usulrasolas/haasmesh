# Handoff: build and flash companion (Linux laptop)

Read `README.md` in this folder first, then `RUNBOOK.md` sections 0, 1, 2, 2b and 3 (the section of the device in front of you, in full).

## Your job
1. Build the seven local images and keep them labelled.
2. Help the owner flash one unit at a time: identify, back up, dry-run, flash, first-boot checks.
You work on the unit in front of the owner. The coordinator on the Windows PC keeps the order; ask it (or the owner) before starting a unit.

## First: the names, passwords and keys (before any build)
Everything a node knows on first boot comes from `~/.haasmesh-secrets` on the build machine. The owner chooses; you help and check.
**You never read, print or echo that file or its values**, and the owner does not type them into chat. Whether it is right is tested by the
build: `script/setupnodebuild.sh <name>` stops with a clear message if a value is missing or malformed.

| Setting | What it is | Who needs to know it | Rule (the build enforces it) |
|---|---|---|---|
| `AP_SSID` | the Wi-Fi name people see | everyone | up to 32 printable characters, no `'` |
| `AP_KEY` | the Wi-Fi password | everyone who joins | 8-63 printable characters, no `'` |
| `MESH_KEY` | the key between mesh radios | nobody: nodes only | 8-63 characters; generated at random, never typed by a person |
| `ROOT_PW` | root password of every node (SSH and web page) | the owner | 8 or more characters; required |
| `SSH_PUBKEY` | the laptop's PUBLIC ssh key | not secret | one line, `ssh-ed25519 ...` |
| `TIMEZONE` | zone name | not secret | a name from `/usr/share/zoneinfo` |

Advice to give the owner:
- **New values for all three secrets.** Never the old mesh's Wi-Fi password, and never a key that was ever in a git repository.
- **Three different values.** `AP_KEY` is handed to guests; `ROOT_PW` and `MESH_KEY` must not be derivable from it.
- **Wi-Fi name: a new one for the cutover, not `WRTNRS`.** Old and new mesh run side by side for a while. With the same name and different
  passwords, every phone keeps failing against whichever mesh it hears. With a new name, people join the new one once and the old one just
  empties. The name can be changed later from the R4S (`script/setapssidpw.sh`, runbook rule 16).
- **A password people can type:** four or five random words is stronger than a short complicated one, and gets typed correctly on a TV remote.
- **The mesh name stays `HaasMesh`.** It is built into the images and is not a secret (the key is). Do not rename the mesh: a mesh-only node
  flashed later (the bedroom Luma) would come up with the built-in name and could not join.
- Write `AP_KEY` and `ROOT_PW` in the owner's password manager or on paper in the rack. A lost `ROOT_PW` means a reset and re-flash of every unit.

The owner runs this in a terminal on the build machine (bash). It asks for the values without showing the passwords, makes the mesh key
itself, and writes the file readable by the owner only:
```
[ -f ~/.ssh/id_ed25519.pub ] || ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519
( umask 077
  read -rp  "Wi-Fi name: " s
  read -rsp "Wi-Fi password (8-63, no quote): " a; echo
  read -rsp "root password for the nodes (8+): " r; echo
  read -rp  "time zone [America/Chicago]: " z; z=${z:-America/Chicago}
  m=$(openssl rand -base64 48 | tr -dc 'A-Za-z0-9' | cut -c1-40)
  printf "MESH_KEY='%s'\nAP_KEY='%s'\nROOT_PW='%s'\nAP_SSID='%s'\nSSH_PUBKEY='%s'\nTIMEZONE='%s'\n" \
    "$m" "$a" "$r" "$s" "$(cat ~/.ssh/id_ed25519.pub)" "$z" > ~/.haasmesh-secrets )
ls -l ~/.haasmesh-secrets
```
`ls` must show `-rw-------`. Back the file up to a USB stick kept with the rack notes, together with `~/.haasmesh-meshkey` (made by the first
build) and `firmware.sec`: with those three, any unit can be rebuilt and re-flashed; without them the whole mesh has to be redone.

## Building (runbook section 1, README "Building images")
- Needs Linux or WSL2, about 30 GB of disk and hours of CPU. If this laptop is too small, say so before starting: the build machine may be another one.
- Secrets live in `~/.haasmesh-secrets`, outside the repository. The owner writes that file. `ROOT_PW` is required; new Wi-Fi keys, never the old ones.
- Order: first build, then create the signing key with the `usign` that build produced, commit `etc/haasmesh/firmware.pub`
  (the public key only), then build the images that will be flashed. An image trusts only the key that was in the repository when it was built.
- `export HAASMESH_VERSION=$(date -u +%Y%m%d%H%M)` once; the same value for all seven builds.
- Build names: `rt3200`, `rt3200mesh`, `luma`, `lumamesh`, `ea8300`, `ew72`, `r4s`. Run `script/setupnodebuild.sh <name>` before each `make`.
- `rt3200`/`rt3200mesh` write the same file name, and so do `luma`/`lumamesh`: copy each image away under its build name before the next build.
- Images needed for this fleet: `rt3200mesh` x2 units, `rt3200` x1, `luma` x3, `lumamesh` x1, `ew72` x3, `ea8300` x2, `r4s` x1 (SD card).
- Local images are named `...local-keys-inside...`. Move them only by USB stick or `scp`. Never to GitHub, a cloud drive or chat.
- Check before any flashing: `sh tests/run.sh` passes in the repository (13 test files at hand-over).

## Flashing one unit: the fixed sequence
1. `cat /tmp/sysinfo/board_name` on the unit, and match it to the image's build name. No match, no flash.
2. Config backup of the old unit: `sysupgrade -b /tmp/old.tar.gz`, copy it to the laptop.
3. Copy the image to the unit's `/tmp`, then `sysupgrade -T -n /tmp/<image>`. Show the owner the answer.
4. Only with the owner's "go" for this unit: flash, with exactly the options the runbook gives for this device and this answer.
5. First-boot checks of runbook section 4, then tell the coordinator (STATUS.md line).

Old units need the legacy SSH options (`$OLD`, runbook 1a). The Lumas ask for their own root password: the owner types it.

## What to expect per device (all of it unverified until the first unit)
| Device | Expected dry-run answer | Then |
|---|---|---|
| RT3200 (r17341) | refusal: "flash layout changes require bootloader update" or similar | runbook 3a, installer step. **Never `-F`.** Do `.2` (living room, no mesh role) on the bench first and report exactly what it printed. |
| Luma (r14933, no compat version) | "Image version mismatch ... force required", or "not supported by this image" | runbook 3c: the three checks, then `-F -n`. First on Luma #11, which is not in service. |
| EA8300 (19.07, `.5` and `.6`) | two flashes and a bootloader setting | runbook 3b, step A then step B, on the bench only. Both are in service: no free bench unit. |
| CF-EW72 | accepted silently, or a version message | runbook 3d. Read the PoE label before connecting it to the EdgeSwitch's PoE port. |
| R4S | not a sysupgrade | runbook 3e: write the image to a NEW SD card; the old card stays untouched as the way back. |

## Bench first, in this order (none of it touches the live mesh)
1. Luma #11: does it boot, does a known password get in, what does the dry run say, does the flash work, do the section 4 checks pass.
2. A CF-EW72 that is not on the old mesh (two are absent), once the owner has found and powered one: PoE label first, then the flash.
   The EA8300s are both in service, so their two-stage migration is first done at cutover, on the bench, one outbuilding at a time.
3. One RT3200, the living-room one at `.2` (it has no mesh role): the bootloader installer path.
Report each result to the owner and in STATUS.md before the next.

## What you may not do
- Flash anything in service before the owner says the cutover has started, or two units at once.
- Use `-F` outside the two cases the runbook allows (Luma after its checks; EA8300 step B).
- Upload, commit or paste a local image, the secrets file, `~/.haasmesh-meshkey` or `firmware.sec`.
- Sign or upload a release, push to `master`, or merge a pull request, unless the owner asks for exactly that.
- Continue after an unexpected message. Stop, show it, wait.
