# System & Hardware Context

- Machine: **nostrum**, Rik's production laptop. Its sibling **datum** is the
  testing machine, with its own repo (`~/Projects/datum/datum-config`,
  GitHub `Amphiboly/datum-dotfiles`). This repo started on 2026-11-28 as a
  copy of datum-config, with its history, and is independent since: no
  shared flake, no per-host conditionals. Changes that prove themselves on
  datum come over by hand (`git fetch datum`, then `git cherry-pick` while
  the repos are still close, or copying once they've drifted). The
  conversion plan is `~/Projects/manage/nostrum/conversion-plan.md`.
- OS: NixOS, unstable channel. Fully flake-based.
- Config: this repo (`~/Projects/nostrum/nostrum-config`). There is no
  `/etc/nixos/` — the directory does not exist, so anything that falls back to
  channels or `<nixos-config>` will fail.
- Host attribute: `nostrum` (`nixosConfigurations.nostrum`, in `flake.nix`).
- Hardware: HP ZBook Firefly 16 G10, i7-1355U, 64 GB, 1 TB NVMe (WD SN810),
  Intel Iris Xe (00:02.0) plus NVIDIA RTX A500 Laptop GPU (Ampere, 01:00.0),
  Intel AX211 Wi-Fi/BT (interface `wlp0s20f3`), HP 5MP RGB+IR camera
  (`30c9:0096`), Synaptics fingerprint reader (`06cb:00f0`), discrete Nuvoton
  TPM 2.0. BIOS: HP V70 Ver. 01.31.01 (2026-07-08), with HP Sure Start.
- GPU: the Iris Xe drives the panel and the desktop; the A500 is
  render-offload only (`nvidia-offload <cmd>`), NVIDIA open kernel modules
  from `nvidiaPackages.stable`, fine-grained runtime D3 so it sits in D3cold
  when idle. TLP must leave the GPU and its root port (00:06.0) on
  `auto`; see `modules/nixos/dgpu.nix`.
- Disk: managed by disko: LUKS around btrfs, unlocked at boot by TPM2 + PIN
  (PCR 7, so it depends on Secure Boot), with the passphrase and a recovery
  key as fallbacks; all three are in 1Password. The initrd is systemd-based
  (nixpkgs' default; the repo doesn't set `boot.initrd.systemd.enable`), so
  systemd-cryptsetup does the unlock. Its crypttab options
  (`tpm2-device=auto`, `tries=0`) live in `hosts/nostrum/disko-config.nix`;
  `tries=0` matters, see the comment there. After a BIOS or dbx update the
  PIN may stop working: use the passphrase once, then re-enroll (command in
  the disko header).
- Impermanence (from the first boot): the root subvolume `@` is wiped at
  every boot. An initrd unit moves it to `/mnt/btrfs-root/old_roots/`
  (kept 14 days) and creates an empty one. What survives is in
  `/persist` (`@persist`), bind-mounted or symlinked back into place by
  nix-community/preservation, configured in `modules/nixos/impermanence.nix`
  (options under `nostrum.impermanence`); that is the only module that knows
  about `/persist`. `/nix`, `/home` and `~/Dropbox` are separate subvolumes
  and untouched. So: state written anywhere else on `/` (a key from
  `ssh-keygen`, a file under `/var/lib`, root's dotfiles) is gone after the
  next reboot. Make it declarative, put secrets in sops, or add the path to
  `impermanence.nix`. A switch that adds a mount whose device or subvolume
  doesn't exist yet drops the running system into emergency mode; for
  anything like that, use `nh os boot .` and a reboot. How it was built up
  (on datum): `IMPERMANENCE-PLAN.md`.
- Boot: Secure Boot ON, via lanzaboote (`modules/nixos/secure-boot.nix`)
  with nostrum's own sbctl keys in `/var/lib/sbctl` plus Microsoft's (the
  A500's option ROM needs Microsoft's UEFI CA). Lanzaboote replaces
  systemd-boot (`boot.loader.systemd-boot.enable` is mkForced off). The ESP
  holds signed stubs; the kernel itself shows as unsigned in `sbctl verify`,
  which is expected (the stubs check it by hash). The NVIDIA modules load
  with Secure Boot on: lanzaboote doesn't enforce module signatures. Never
  "Clear All Secure Boot Keys" casually; it wipes dbx too. If it won't
  boot, turning Secure Boot off in the BIOS is the safe fallback.
- Desktop: Umbriel + Noctalia, the only session, behind noctalia-greeter
  (greetd; `modules/nixos/desktop/noctalia-greeter.nix`). Two PAM services
  front the screens:
  - The login screen is `greetd`. greetd runs the PAM conversation for
    noctalia-greeter, and its stack is just `substack login`.
  - Noctalia's lock screen is `login`, hardcoded in noctalia. Console
    logins use it too.
- Authentication: fingerprint (fprintd, `modules/nixos/fingerprint.nix`),
  `sufficient` ahead of the password in every stack except greetd's own,
  which gets it through the substack so it asks only once. On the greeter
  and lock screen: Enter on an empty field, then touch. No face auth on
  nostrum (datum's Gaze was dropped 2026-11-28).
- Secrets: sops-nix, age. `.sops.yaml` encrypts to nostrum's own key only
  (1Password "SOPS Age Key - nostrum"); there is no shared admin key.
  `secrets/common.yaml` holds the same plaintext as datum's copy, encrypted
  separately, so changing a shared secret means updating both repos.
  Plaintext staging is `../secrets.dec/` (never synced); `mksecrets`
  encrypts it into `secrets/`.
- Single user: rik. No guest account (its modules are still in the tree,
  unused; see KNOWN-ISSUES.md).
- Builds: nostrum builds locally and offloads to nobody. It is datum's
  remote builder, through the restricted `nixremote` user
  (`modules/nixos/build-host.nix`).

## Rebuilding

Use `nh` (what `deploy.sh` drives), from the repo root:

    nh os switch .

or plain nixos-rebuild with an explicit flake ref:

    sudo nixos-rebuild switch --flake .#nostrum

A bare `nixos-rebuild switch` does NOT work here — it drops to legacy channel
mode and dies looking for `<nixos-config>`.

# Technical Constraints & Guidelines

- PAM: keep the password a working fallback in every stack. Biometric rules
  go in as `sufficient` ahead of `pam_unix`. Do not assign literal `order`
  numbers — offset from a neighbouring rule, since nixpkgs renumbers between
  releases.
- Fingerprints live on the sensor (match-on-chip); fprintd keeps only its
  index in `/var/lib/fprint`. Enroll with `fprintd-enroll`, check with
  `fprintd-verify`.
- NVIDIA: don't add nouveau back or set udev runtime-PM rules for the GPU;
  TLP overrides udev. Runtime PM for the card goes through TLP's
  `RUNTIME_PM_ENABLE` in `dgpu.nix`.
- 1Password: installed via `programs._1password{,-gui}`, not `home.packages` —
  the GUI needs a setuid browser-support helper and a polkit policy. It also
  owns the SSH agent; `services.gnome.gcr-ssh-agent` is deliberately disabled.
  The agent only listens while the app is running, hence the autostart entry.
  Its keys are in the "1Password" vault, which `agent.toml` names.

# Architecture

- Target: modular dendritic structure, one app/tool per file. System modules in
  `modules/nixos/`, Home Manager modules in `home/modules/`, per-host
  composition in `hosts/nostrum/`.
- Keep system-level privileges separate from user-level Home Manager ones.
  Users must be able to change their own config without full system rebuild
  access — see the standalone `homeConfigurations` in `flake.nix`, which
  apply without sudo. Passwords are the exception: `users.mutableUsers =
  false`, so they are admin-managed sops hashes; see
  `modules/nixos/users/default.nix`.
- Decoupling: Home Manager modules should remain extractable and usable
  independently of `nixosConfigurations`.

# Architectural Rules

- Avoid multi-file global rewrites in a single command.
- Validate incrementally with `nix eval` or `nix flake check` before rebuilding.
- Statix and deadnix are installed and should be used. For shell scripts
  (`deploy.sh` and the like), so is shellcheck.
  - Known, accepted statix warning: W20 (repeated `systemd` key) in
    `modules/nixos/backups.nix`. Ignore it. The separate `systemd.*`
    assignments are intentional (each unit sits with its section), and the
    reason is commented at the first one. Don't merge them to silence statix.
- Use the `mcp-nixos` tool to query accurate package names, options, and Home Manager attributes before suggesting changes.
