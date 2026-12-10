---
author:
- Claude
- Rik Kabel
title: Known issues
date: 2026-11-28
lang: en-US
whitespace: medium
layout: |
  width=middle,backspace=1.5in,cutspace=1.5in, |
  height=middle,topspace=0.75in,bottomspace=0.75in
mainfont: libertinus sans
linesize: 13.5pt
fontsize: 11pt
pagenumbering: location=margin
...

Every documented issue, workaround and deferred item in this config, gathered
from the comments that describe them. The comments are still where the full
reasoning lives; this file points at them (by file, not line: lines move) and
says whether each one is still live.

This file started as datum-config's (last reviewed there 2026-11-08) and was
cut down for nostrum on 2026-11-28: datum's hardware sections (battery
packs, MX150, Gaze and its camera) are gone; that history stays in
datum-config.

Last reviewed: 2026-11-28, before nostrum's first install.

## 1. Hardware: to check after the install

Nothing here has run on nostrum under NixOS yet. Each item is a check for the
first days (also in `~/Projects/manage/nostrum/conversion-plan.md`, phase 5).

### NVIDIA RTX A500: offload and runtime D3
- **Where:** `modules/nixos/dgpu.nix`
- **Check:** `nvidia-smi`; `nvidia-offload glxinfo -B` names the A500;
  with the GPU idle, `/proc/driver/nvidia/gpus/*/power` says runtime D3
  enabled and `/sys/bus/pci/devices/0000:01:00.0/power_state` reads
  `D3cold`; `sudo tlp-stat -e` shows `auto` on 00:06.0 and 01:00.0.
- **If it stays in D0:** TLP's `RUNTIME_PM_ENABLE` isn't taking (it is
  what beat udev on datum), or something holds the card open.
- **2026-12-10:** offload works; runtime D3 read `Not supported` with
  the A500 stuck in D0. Cause and fix in section 2, "NVIDIA open modules:
  runtime D3 broken on Linux 7.3". Patched; D3cold confirmed after a
  reboot the same day.

### Fingerprint reader in the greeter and lock screen
- **Where:** `modules/nixos/fingerprint.nix`,
  `modules/nixos/desktop/noctalia-greeter.nix`
- **Check:** enroll (`fprintd-enroll`), then sudo, polkit, the lock screen
  and the greeter: Enter on an empty field, touch. The greeter must ask
  once (greetd's own fprintAuth is off; it comes through `substack login`).
  How noctalia-greeter and the lock screen show pam_fprintd's prompts is
  unknown until then.
- **Before the wipe:** `fprintd-delete rik` on Fedora, so the sensor holds no
  prints fprintd doesn't know about.

### TPM2 + PIN unlock
- **Where:** `hosts/nostrum/disko-config.nix`
- **Check:** enrolment against PCR 7 after Secure Boot is on with nostrum's
  keys; one reboot with the PIN; then the recovery key once.

### Hard freeze while idle at the greeter (2026-12-02)
- **What:** booted 09:09, left at the greeter on the HP brick (`ADP1`
  on-line). Found frozen at 11:20, the clock showing 10:31. SysRq did
  nothing, so it was a power-button reset. Kernel 7.3.7.
- **Evidence:** Prometheus (management) scraped node_exporter every 15 s
  until **10:31:29**; 10:31:44 failed. Up to then the machine was idle
  and healthy: load 1.0 flat since boot, CPU ~1% busy, 0 blocked
  processes, 15 GB available, dirty pages 0, coretemp 40–44 °C, NVMe
  30 °C. The journal's last entry is 10:17:51 (firewall drops of
  Syncthing from .58); nothing at all was logged after that, which fits
  an idle greeter. No timer was due near 10:31. No warning, oops or
  lockup message before it. The greeter's one `Atomic commit failed:
  Device or resource busy` at 10:13:14 is routine (Umbriel logs dozens
  a day).
- **Not the same as 11-25/11-26:** those hung in suspend/reboot on the
  stuck nouveau device lock (see the MX150 entry); this one froze while
  running, with no suspend.
- **Why no trace:** TLP's `NMI_WATCHDOG` default (0) had switched the
  hard-lockup detector off, and a detected lockup only logged a warning
  that dies with the RAM. `/var/lib/systemd/pstore` wasn't preserved
  either. Since 12-02, `lockup-detection.nix` turns the detector on and
  panics on hard/soft lockups, so EFI pstore keeps a record, and
  impermanence.nix keeps `/var/lib/systemd/pstore`.
- **Suspects** (none supported by evidence yet): the MX150 root port in
  D3cold via ACPI power resources (new on 11-26, the only recent
  power-path change; first freeze in the six days since); i915/PSR or
  package C-states at idle; a 7.3.x regression.
- **Next freeze:** `sudo ls -l /var/lib/systemd/pstore/`. A record →
  read the backtrace. No record → below the kernel (firmware/PCIe/SoC);
  then the first test is dropping `RUNTIME_PM_ENABLE` in `dgpu.nix`.
- **2026-12-02, second freeze (deliberate test):** booted 13:33, left at
  the greeter (no login), on the brick. Last scrape **18:13:59**; the
  journal's last entry 18:07:35, nothing unusual. **pstore empty** with
  the lockup detector on, so no single-CPU lockup: either below the
  kernel or every CPU at once.
- **Kernel correlation:** both freezes are on 7.3.7 (first booted
  12-02 09:09). On 11-29 under 7.3.6, datum sat at the greeter 7 h 25 min
  and was fine. Between the last 7.3.6 generation (252) and the first
  7.3.7 one (254), `nix store diff-closures` shows only the kernel,
  flatpak, nsncd and a few Python libraries changed; greeter, Umbriel,
  Mesa and firmware did not. The 7.3.7 changelog includes
  `drm/i915/psr: Flush on cursor update also when not using Selective
  Fetch` and dm-crypt write-path changes; nothing proves either.
  Three data points, a correlation only.
- **Decision (Rik, 12-02):** no kernel pin. Rik logs in right after
  every boot, and kernels change about weekly, so a greeter-only freeze
  doesn't matter in practice. The greeter was left up only by accident
  (morning) and as a test (afternoon). Next test: overnight 12-02/03,
  logged in, idle, still 7.3.7. If it freezes logged in too, revisit the
  pin (an extra nixpkgs input at the 11-29 release, `e713fda`, used only
  for `boot.kernelPackages`, as `nixpkgs-mcp` is pinned).

## 2. Waiting on upstream: temporary, with a removal condition

### Zotero disabled: its Firefox ESR 140 engine is end-of-life
- **Where:** `home/modules/productivity/office.nix`
- **What:** Zotero 10 runs on Firefox ESR 140. nixpkgs first dropped ESR
  140 (NixOS/nixpkgs#568692), then brought it back as a prebuilt binary
  for Zotero (NixOS/nixpkgs#572466, 2026-10-15). ESR 140 reached
  end-of-life on 2026-10-13, so nixpkgs marks
  `firefox-esr-140-bin-unwrapped` insecure and refuses to evaluate
  `pkgs.zotero`.
- **Decision (2026-11-01, on datum):** wait rather than allow it through
  `permittedInsecurePackages`. Zotero renders web content with that engine,
  and it would get no further security fixes.
- **Remove when:** a Zotero release on a supported ESR reaches
  nixos-unstable and `pkgs.zotero` evaluates without an insecure-package
  exception. Then uncomment it and drop the comment.

### Umbriel ignores `default_fullscreen` for sdl-freerdp
- **Where:** `home/modules/desktop-integration/umbriel-rik.nix` (window_rule for sdl-freerdp)
- **What:** the window rule uses `default_maximize_to_edges` instead, and
  Ctrl+Alt+Return switches to real fullscreen.
- **Upstream:** noctalia-dev/umbriel#422, open as of 2026-10-12.

### CUPS 2.4.20 patched locally: temporary queues broken
- **Where:** `modules/nixos/printing.nix` (`services.printing.package`)
- **What:** CUPS 2.4.20 (in nixos-unstable after 2026-11-22) passes the
  wrong pointer in `create_local_printer`, so every on-demand queue for a
  driverless printer gets the device URI `"://"`. cupsd logs
  `Bad device URI "://"` and the GTK print dialog hangs on getting
  printer information. Upstream OpenPrinting/cups#1751, fixed on 2.4.x
  in 67dcee9f6 and e11ff1a9e but not released. nixpkgs master had no
  patch on 2026-11-29.
- **Fix (2026-11-29):** those two commits applied to the cups that cupsd
  runs. Clients (GTK, Qt) keep the cached libcups; the bug is in the
  scheduler only. Costs a second cups copy (~14 MiB) in the closure.
- **Watched by:** `patchPins` in `modules/nixos/nightly-upgrade.nix`; the
  nightly report flags it when nixpkgs moves past 2.4.20. If nixpkgs
  instead patches 2.4.20 itself, the nightly build fails on the doubly
  applied patch.
- **Remove when:** nixpkgs has CUPS 2.4.21 (or later, or carries the
  fix). Drop the `package` override and the `patchPins` entry, rebuild,
  and check that `lpoptions -p Brother_MFC_L2740DW_series -l` lists
  options.

### NVIDIA open modules: runtime D3 broken on Linux 7.3
- **Where:** `modules/nixos/dgpu.nix` (`hardware.nvidia.package`),
  `patches/nvidia-open-rtd3-kthread-nullfs.patch`
- **What:** since Linux 7.3 ("fs,kthread: start all kthreads in nullfs")
  every kthread starts with an empty root. The driver probes the GPU in an
  `nv-probe-<bdf>` kthread, and there `nv_get_pci_sysfs_config()` fails
  to open `/sys/bus/pci/devices/0000:01:00.0/config`. Without that file
  `nv_dynamic_power_available()` returns false, and the driver silently
  sets runtime D3 to never: `/proc/driver/nvidia/gpus/*/power` says
  `Runtime D3 status: Not supported`, the device's `runtime_usage` stays
  at 1, and the A500 sits in D0 at about 4 W. Nothing is logged at the
  default level. The ACPI side (_PR3 on `\_SB_.PC00.PEG0`), the notebook
  chassis type, the `NVreg_DynamicPowerManagement=0x02` setting and TLP were
  all fine. Fedora on the same laptop worked because its kernel predated
  7.3. Upstream: NVIDIA/open-gpu-kernel-modules#1507, fixed in 620.85.02
  (2026-12-02), and NVIDIA plans backports to other branches. nixos-unstable
  still had 620.73.04 on 2026-12-10.
- **Fix (2026-12-10):** the community patch from
  NVIDIA/open-gpu-kernel-modules#1512 (commit c66b7b8; it applies unchanged
  to 620.73.04) is applied to `nvidiaPackages.stable.open`, for 620.73.04
  only. With the GPL-only `userspace_init_fs` export present, the patch opens
  the file under `scoped_with_init_fs()`. Only the kernel module is rebuilt;
  userspace and the GSP firmware stay as cached.
- **Verified (2026-12-10, after the reboot):** `Runtime D3 status: Enabled
  (fine-grained)`, `Video Memory: Off`, `power_state` `D3cold`.
- **Watched by:** `patchPins` in `modules/nixos/nightly-upgrade.nix`. When
  nixpkgs moves past 620.73.04, the version guard in `dgpu.nix` leaves the
  patch out by itself, and the nightly report flags the pin.
- **Remove when:** nixpkgs ships 620.85.02 or later, or a backport. Drop
  the `let` block in `dgpu.nix`, the patch file and the `patchPins` entry.
  Then check, with the GPU idle, that
  `/proc/driver/nvidia/gpus/*/power` reads `Enabled (fine-grained)` and
  `/sys/bus/pci/devices/0000:01:00.0/power_state` reads `D3cold`.
- **Not tried:** pinning the kernel to 7.2 (works per reports, but gives up
  7.3 for one driver bug); the `production`/`latest` branches (the same
  620.73.04 in nixpkgs); `nvidia-drm fbdev=1`, which plays no part: the
  failure happens at probe, before any DRM client opens the card.

## 3. Accepted risks with a guard in place

### noctalia / umbriel on their own pinned nixpkgs
- **Where:** `flake.nix`, `home/modules/desktop-integration/noctalia.nix`,
  `modules/nixos/desktop/umbriel.nix`
- **Risk:** if their glibc is older than ours, the system's Mesa fails to
  load ("eglGetDisplay failed"). This broke the shell on datum on
  2026-09-29 (noctalia-dev/noctalia#4668, closed).
- **Guard:** an eval-time assertion that their glibc is at least ours, so a
  stale pin fails the nightly build instead of the session.
- **Review:** only if the assertion starts firing often.

## 4. Deferred or not yet done

### Guest account remnants
- **Where:** `modules/nixos/users/guest.nix`, `home-guest.nix`,
  `home/modules/**/*-guest.nix`, `assets/guest/`, `homeConfigurations.guest`
  in `flake.nix`, and guest mentions in `backups.nix` (a guarded pass that
  skips when `/home/guest` is absent), `ssh.nix`, `onepassword.nix`,
  `system-environment.nix`, `noctalia-greeter.nix`, `users/rik.nix`,
  `users/default.nix` and a few HM modules.
- **What:** nostrum has no guest account (decided 2026-11-21): the
  host doesn't import `users/guest.nix` or `home-guest.nix`, so all of this
  is inert. Removing it is a cleanup of its own, not done yet.

### Thunderbird accounts are not declarative
- **Where:** `home/modules/productivity/thunderbird.nix`
- **What:** SMTP + NNTP + RSS could never all be declared at once, so the
  accounts are managed by hand (they arrive with the home copied from
  datum). The commented-out block is kept as a reference, and **its
  password entries were never tested**.

### Syncthing GUI has no credentials
- **Where:** `home/modules/productivity/syncthing.nix`
- **What:** deliberate, because it binds to loopback only. The comment says
  to wire `guiCredentials.passwordFile` to sops if that ever changes.

### Firmware updates are manual
- **Where:** `modules/nixos/firmware.nix`, `deploy.sh`
- **What:** fwupd only runs the daemon. Updates go through `deploy.sh`'s
  prompt or `fwupdmgr` by hand. Whether nostrum's BIOS is offered
  through LVFS is to be seen (`fwupdmgr get-updates`).

## 5. Workarounds for upstream behaviour (no removal condition)

These are stable fixes for upstream quirks, not tracked bugs. Listed so they
can be rechecked after big upstream changes.

| Workaround | Where | Recheck when |
|---|---|---|
| Noctalia's user unit forced onto `umbriel-session.target` (`mkForce`), otherwise it would start in any systemd session | `home/modules/desktop-integration/noctalia.nix` | the HM module gains a target option |
| btrbk lockfile in `/var/lib/btrbk`, plus `onFailure` added to the generated unit by name | `modules/nixos/backups.nix` | the btrbk module grows an onFailure hook |
| `.rdp` MIME type shipped as a package, because nothing runs update-mime-database on `~/.local/share/mime` | `home/modules/desktop-integration/sdl-freerdp.nix` | — |
| greetd's command set by hand with `XDG_DATA_DIRS` = session dirs, because the nixpkgs noctalia-greeter module doesn't pass them and the greeter finds no sessions | `modules/nixos/desktop/noctalia-greeter.nix` | NixOS/nixpkgs#582861 is fixed |
| `gcr-ssh-agent` disabled so 1Password owns `SSH_AUTH_SOCK` | `modules/nixos/onepassword.nix` | — |
| TLP `RUNTIME_PM_ENABLE` for the GPU and its root port, because TLP's profile writes override udev's runtime-PM rules | `modules/nixos/dgpu.nix` | TLP's default driver denylist covers nvidia |
| ConTeXt LMTX wrappers avoid `exec -a` (luametatex finds its root by its own path) | `pkgs/context-lmtx/default.nix` | — |

## 6. Known limitations and gotchas

Permanent, documented caveats; nothing to fix. Here so they're in one place.

- **No battery charge thresholds.** The HP's ACPI battery exposes no
  `charge_control_*` files (checked under Fedora, 2026-11-28), so it
  always charges to 100%. `modules/nixos/power-management.nix`
- **The login keyring has a blank password**, set by hand in Seahorse on
  datum (2026-10-14) and arriving with the copied home. A fingerprint login
  gives pam_gnome_keyring no password, so if the keyring ever gets one
  again, fingerprint logins leave it locked and Maestral stalls.
  `modules/nixos/users/default.nix`
- **The TPM2 PIN breaks after a BIOS or dbx update** (PCR 7 changes). Use the
  passphrase, then re-enroll with `--wipe-slot=tpm2`.
  `hosts/nostrum/disko-config.nix`
- **`/var/lib/sbctl` is preserved and backed up**, but losing it isn't
  fatal: turn Secure Boot off, create new keys, re-enroll.
  `modules/nixos/secure-boot.nix`
- **Passwords are immutable (`mutableUsers = false`).** `passwd` appears to
  work but is undone at the next switch or boot. Change rik's or root's
  password through sops and rebuild; the procedure is in
  `modules/nixos/users/default.nix`. If sops can't decrypt at activation,
  both accounts are locked until it can.
- **UIDs/GIDs are pinned** (rik 1000, group rik 986), matching datum, so the
  home copied from datum's backup keeps its ownership. Changing them
  renumbers the account but leaves its files with the old owner; that takes
  a manual chown. `modules/nixos/users/rik.nix`
- **The rustic repository is shared with datum.** Every restore and
  snapshot listing needs `--filter-host nostrum`, or it can pick up datum's
  data. The weekly prune runs on one host only (nostrum from the cutover).
  `modules/nixos/backups.nix`, `flake.nix` (reinstall recipe)
- **Shared secrets are encrypted twice.** `secrets/common.yaml` here and in
  datum-config hold the same plaintext under different keys; change both.
- **statix W20 in `backups.nix`** is accepted on purpose.
- **Hidden dependency:** the backup share's `5cd-rack.local` lookup needs
  avahi, which is enabled in `printing.nix`, not in `backups.nix`.
- **`olde-toplevel.sh` matches names heuristically**, so it can miss
  packages, and it subtracts hand-listed packages that are also platform
  defaults (curl, openssh).

### Manual pin bumps
- lanzaboote: release tag, bumped by hand. `flake.nix`
- context-lmtx: bump `version`, rebuild, paste the new hash.
  `pkgs/context-lmtx/default.nix`

## 7. Defects and stale comments

None of these were documented as issues; they turned up while reading.

- **`WLR_NO_HARDWARE_CURSORS = "1"`** in
  `modules/nixos/system-environment.nix`. The comment says it's for virtual
  machines; nostrum is bare metal. With an NVIDIA card in the machine it may
  matter for offloaded windows, so check before removing it.
- **Unfinished comment** in `home/modules/shell/zsh.nix`: "dummy address
  to satisfy" what?
- **Old header paths** (`~/Projects/datum-config/…`, from before the
  `modules/` layout) in `modules/nixos/bluetooth.nix`,
  `modules/nixos/backups.nix`, `home.nix`. Also
  `home/modules/unix-tools/claude-code-rik.nix` calls itself
  `claude-rik.nix`.
- **Noctalia options it no longer recognises** in `assets/guest/noctalia.toml`
  (`# unknown setting …`). Goes with the guest cleanup.
- **`hosts/nostrum/hardware-configuration.nix`** points at
  `/etc/nixos/configuration.nix`. That's the generator's boilerplate and
  harmless, but the path doesn't exist here.
