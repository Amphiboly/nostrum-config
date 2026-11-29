# ~/Projects/datum-config/backups.nix
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Where the backup service mounts the share for its own use. Deliberately
  # NOT /mnt/5CDbackup: that path carries an x-systemd.automount direct mount
  # (filesystems.nix), and mounting over a live autofs mountpoint is a mess.
  # Keeping them separate leaves /mnt/5CDbackup untouched for interactive
  # browsing while the service manages its own mount lifecycle.
  shareMnt = "/run/backup-share";
  # Named for what's in it: the rustic repository of Rik's NixOS hosts
  # (n/datum until 2026-11-24). Same folder as /mnt/5CDbackup's device in
  # filesystems.nix; keep the two in step.
  sharePath = "n/riksNixBackups";

  # Two paths, ONE repository. The service mounts the share itself and
  # unmounts it on the way out, so shareMnt does not exist between runs --
  # interactive use has to reach the repo through the x-systemd.automount at
  # /mnt/5CDbackup, which filesystems.nix still declares for exactly this.
  # Derive both from one name so they cannot drift apart.
  repoSubdir = "restic-repo";
  serviceRepo = "${shareMnt}/${repoSubdir}";
  interactiveRepo = "/mnt/5CDbackup/${repoSubdir}";

  # Whether this host runs the weekly prune of the shared repo (section
  # 3b). false until nostrum's cutover; datum prunes until then.
  pruneHere = false;

  # Tried in order; first one answering on 445 wins.
  #
  # 5cd-rack.local is mDNS (avahi + nsswitch mdns4_minimal), so it survives
  # the server's DHCP lease changing -- no hard-coded LAN address to rot.
  # Note the implicit dependency: avahi is enabled in printing.nix, not here.
  #
  # The Tailscale entry is the literal address, NOT the MagicDNS name
  # 5cd-rack.taildad098.ts.net -- MagicDNS resolves via 100.100.100.100,
  # which needs tailscaled up, and tailscaled being down is exactly the case
  # this fallback exists to survive.
  shareHosts = ["5cd-rack.local" "100.76.108.83"];

  # How long to keep retrying before giving up and alerting.
  mountDeadlineSecs = 300;

  # NTFS volume label of the offsite backup SSD, kept the same across a
  # physical drive swap (the original 1TB was replaced by a 2TB, label
  # carried over on purpose) so this matches either one by design -- do not
  # switch this to a UUID, that would only match whichever physical disk
  # happens to be plugged in right now.
  offsiteSsdLabel = "+19177016463-2";

  # Single source of truth for the CIFS options: reuse the ones declared on
  # /mnt/5CDbackup, minus the pseudo-options that are directives to systemd's
  # fstab generator rather than arguments mount(8) understands.
  cifsOpts = lib.concatStringsSep "," (
    lib.filter (
      o:
        !(lib.hasPrefix "x-systemd." o)
        && !(builtins.elem o ["noauto" "nofail" "_netdev"])
    )
    config.fileSystems."/mnt/5CDbackup".options
  );

  # The "system" backup: machine state a reinstall from this flake can't
  # recreate. Generations cover /nix, and the user backups cover @home.
  #
  # With impermanence (datum since 2026-11-11), that state is exactly what
  # /persist holds, so the backup takes the newest btrbk snapshot of
  # @persist: atomic, like /home's, and it can't drift from the preserve
  # list in impermanence.nix. Logs and caches are left out (see the
  # pipeline below). Snapshots before 2026-11-11 hold the same files at
  # their live paths (/var/lib/...); from then on, under /persist/.
  #
  # Without impermanence, this list is backed up instead, read live (no
  # subvolume to snapshot). What each entry is and why it matters applies
  # to the /persist copies too. The restore order matters for two of
  # them; see the reinstall sequence in flake.nix.
  #   sbctl:        Secure Boot signing keys. Restored, they spare a new
  #                 firmware enrollment (secure-boot.nix).
  #   sops:         the age key. Also in 1Password, which is the copy a
  #                 restore depends on: this repo's password is a sops
  #                 secret, so the backed-up copy can't unlock its own repo.
  #   nixos:        uid/gid map, so system users (btrbk is 998) keep their
  #                 numbers across a reinstall.
  #   ssh host keys: so nostrum and others don't see a key mismatch.
  #                 Taken from services.openssh.hostKeys (private key plus
  #                 .pub), so a key type nixpkgs adds is backed up without
  #                 an edit here. That's how 26.11's mldsa44-ed25519 key
  #                 (generated 2026-11-04) went unbacked-up until
  #                 2026-11-09, while a stale ecdsa key sshd no longer
  #                 loads was still listed.
  #   tailscale:    node identity; without it nostrum rejoins as a new node.
  #   bluetooth, NetworkManager: pairings and saved Wi-Fi.
  #   fprint:       fprintd's index of the prints stored on the sensor
  #                 (fingerprint.nix); only meaningful on this same reader.
  systemStatePaths =
    [
      "/var/lib/sbctl"
      "/var/lib/sops"
      "/var/lib/nixos"
    ]
    ++ lib.concatMap (k: [k.path "${k.path}.pub"]) config.services.openssh.hostKeys
    ++ [
      "/var/lib/tailscale"
      "/var/lib/bluetooth"
      "/var/lib/NetworkManager"
      "/etc/NetworkManager/system-connections"
      "/var/lib/fprint"
    ];

  # rustic's local cache of the repository's index, snapshot list and pack
  # headers (encrypted, like the repo). Its default is $HOME/.cache/rustic,
  # i.e. /root/.cache for everything here. Kept under /var/cache instead
  # (since 2026-11-09) so that /root holds nothing worth keeping: with
  # impermanence (IMPERMANENCE-PLAN.md) /root is wiped at every boot, and
  # this cache is persisted. Losing it is harmless, only slow: the next run
  # rebuilds it from the repo over CIFS. All three entry points below (the
  # service, backup-rustic, backup-ssd-sync) set it; the cache is keyed by
  # repository id, so the SSD copy shares it.
  rusticCacheDir = "/var/cache/rustic";

  # Retention (since 2026-11-24; before that nothing was ever forgotten).
  # Applied per group, and rustic groups snapshots by host, label and
  # paths, so rik, guest and system each keep their own set. btrbk's
  # hourly local snapshots cover the short term. The first dry run on
  # datum would have dropped 227 snapshots; Rik checked the keeps.
  retentionArgs = "--keep-daily 14 --keep-weekly 8 --keep-monthly 24 --keep-yearly 5";

  # rustic with the repository and password pre-wired.
  #
  # Plain `rustic` cannot work here and never will: the repo path lives only
  # in the service's Environment=, and the password only in a 0400 root sops
  # secret consumed as an EnvironmentFile= (so it is KEY=VALUE, which rules
  # out pointing RUSTIC_PASSWORD_FILE at it -- it has to be sourced).
  #
  # Sourcing rather than passing the password as an argument keeps it out of
  # ps(1). Root is required to read the secret at all, so say so plainly
  # instead of failing with a confusing permission error.
  backupRustic = pkgs.writeShellApplication {
    name = "backup-rustic";
    runtimeInputs = [pkgs.rustic];
    text = ''
      if [ "$(id -u)" -ne 0 ]; then
        echo "backup-rustic: the repository password is root-only." >&2
        echo "Try: sudo backup-rustic $*" >&2
        exit 1
      fi

      set -a
      # shellcheck disable=SC1091  # sops secret; only exists at runtime
      . ${config.sops.secrets."restic-vault-password".path}
      set +a

      export RUSTIC_REPOSITORY=${interactiveRepo}
      export RUSTIC_NON_INTERACTIVE=true
      export RUSTIC_CACHE_DIR=${rusticCacheDir}
      exec rustic "$@"
    '';
  };

  # Occasional manual copy of the repository onto the offsite SSD, for
  # whenever it's physically brought home or visited.
  #
  # Mounts the drive itself by label rather than relying on desktop
  # auto-mount (nothing here actually triggers one -- gvfs-udisks2-volume-
  # monitor sits dead and /run/media never gets created on insert), same
  # "acquire your own dependency" approach the CIFS mount above takes rather
  # than assuming pre-mounted state. rclone does the copy since rustic, unlike
  # kopia, has no repository-to-repository sync of its own; `rustic check`
  # afterwards is what actually confirms the copy is usable, not just present.
  backupSsdSync = pkgs.writeShellApplication {
    name = "backup-ssd-sync";
    runtimeInputs = [pkgs.rclone pkgs.rustic pkgs.udisks];
    text = ''
      if [ "$(id -u)" -ne 0 ]; then
        echo "backup-ssd-sync: the repository password is root-only." >&2
        echo "Try: sudo backup-ssd-sync" >&2
        exit 1
      fi

      SRC=${interactiveRepo}
      LABEL_DEV=/dev/disk/by-label/${offsiteSsdLabel}

      if [ ! -d "$SRC" ]; then
        echo "Error: no repository at $SRC -- is the share reachable?" >&2
        exit 1
      fi

      if [ ! -e "$LABEL_DEV" ]; then
        echo "Error: no drive labelled '${offsiteSsdLabel}' is attached." >&2
        exit 1
      fi

      DST_MOUNT=$(lsblk -no MOUNTPOINT "$LABEL_DEV" | head -n1)
      if [ -z "$DST_MOUNT" ]; then
        echo "Mounting $LABEL_DEV..."
        udisksctl mount -b "$LABEL_DEV"
        DST_MOUNT=$(lsblk -no MOUNTPOINT "$LABEL_DEV" | head -n1)
      fi

      if [ -z "$DST_MOUNT" ]; then
        echo "Error: could not determine a mountpoint for $LABEL_DEV." >&2
        exit 1
      fi

      DST="$DST_MOUNT/${repoSubdir}-copy"
      mkdir -p "$DST"

      echo "Syncing $SRC -> $DST"
      rclone sync --transfers 4 --progress "$SRC/" "$DST/"

      echo "Sync complete. Verifying repository integrity on the SSD copy..."

      set -a
      # shellcheck disable=SC1091  # sops secret; only exists at runtime
      . ${config.sops.secrets."restic-vault-password".path}
      set +a

      export RUSTIC_REPOSITORY="$DST"
      export RUSTIC_NON_INTERACTIVE=true
      export RUSTIC_CACHE_DIR=${rusticCacheDir}

      if rustic check --read-data; then
        echo "Verified: SSD repository copy is healthy."
      else
        echo "Validation failed on the SSD copy." >&2
        exit 1
      fi

      echo "Unmounting $DST_MOUNT -- safe to disconnect the drive now."
      udisksctl unmount -b "$LABEL_DEV"
    '';
  };

  # One-shot health summary: is it scheduled, did it run, what is in the repo.
  backupStatus = pkgs.writeShellApplication {
    name = "backup-status";
    runtimeInputs = with pkgs; [systemd coreutils gnugrep];
    text = ''
      echo "== Schedule =="
      systemctl list-timers --all --no-pager \
        btrbk-local.timer rustic-atomic-backup.timer

      echo
      echo "== Rustic runs, last 7 days =="
      # Deliberately the journal, not `systemctl status`. A Requires= failure
      # aborts the systemd job before the unit activates, so nothing sets a
      # failure result and status reports Result=success for a backup that
      # never happened. That is how 08-26 and 08-27 were missed.
      #
      # Summarise then tail. A week of history is hundreds of lines when a
      # unit is failing hourly, and an unbounded dump buries the one line
      # that matters.
      rustic_log=$(journalctl -u rustic-atomic-backup.service --since -7d \
        -o short-iso --no-pager || true)
      rustic_ok=$(printf '%s\n' "$rustic_log" | grep -c 'Finished Atomic' || true)
      rustic_bad=$(printf '%s\n' "$rustic_log" |
        grep -cE 'Dependency failed|Failed with result' || true)
      echo "  $rustic_ok completed, $rustic_bad failed"
      printf '%s\n' "$rustic_log" |
        grep -E 'Starting|Share answering|No answer from|Mount via|Finished|Dependency failed|successfully saved|Error:' |
        tail -12 || true

      echo
      echo "== btrbk snapshots, last 7 days =="
      # Anchor on "+++ /" -- the path form is a real creation. btrbk also
      # prints a legend every single run that contains the bare string
      # "+++  created subvolume", and matching that counts 168 phantom
      # snapshots a week.
      btrbk_log=$(journalctl -u btrbk-local.service --since -7d \
        -o short-iso --no-pager || true)
      btrbk_new=$(printf '%s\n' "$btrbk_log" | grep -cE '\+\+\+ /' || true)
      btrbk_bad=$(printf '%s\n' "$btrbk_log" | grep -c 'Failed with result' || true)
      echo "  $btrbk_new created, $btrbk_bad failed run(s)"
      printf '%s\n' "$btrbk_log" | grep -E '\+\+\+ /' | tail -3 || true
      if [ "$btrbk_bad" -gt 0 ]; then
        echo "  most recent error:"
        printf '%s\n' "$btrbk_log" | grep 'ERROR' | tail -2 || true
      fi

      echo
      echo "== Repository =="
      if [ "$(id -u)" -ne 0 ]; then
        echo "  Skipped: the repository password is root-only."
        echo "  Run 'sudo backup-status' to see the latest snapshot per profile."
        exit 0
      fi
      # NOT `snapshots latest` -- "latest" there is a positional snapshot ID
      # and resolves to a single snapshot repo-wide (the most recently
      # *created* one), not one per group. Guest always backs up a few
      # seconds after rik in the same run, so that silently hid the rik
      # snapshot every single time: guest's slightly newer timestamp always
      # "won" and rik's never appeared.
      #
      # --filter-last 1 is the actual "newest per group" query; grouping
      # defaults to host,label,paths, so with --as-path=/home/rik and
      # /home/guest that is one row per profile.
      if ! ${lib.getExe backupRustic} snapshots --filter-last 1; then
        echo "  (could not list latest snapshots; showing everything)"
        ${lib.getExe backupRustic} snapshots
      fi
    '';
  };
in {
  # ======================================================================
  # 0. OPERATOR TOOLING
  # These live here rather than in their own file so they can share the
  # repository paths above; splitting them out would mean repeating
  # /mnt/5CDbackup/restic-repo in a second place, which is precisely the
  # drift that produced two separate repositories once already.
  # ======================================================================
  environment.systemPackages = [backupStatus backupRustic backupSsdSync];

  # ======================================================================
  # 1. LOCAL BTRFS AUTOMATED SNAPSHOT MATRIX (BTRBK)
  # ======================================================================
  services.btrbk = {
    instances.local = {
      onCalendar = "hourly";
      settings = {
        # Active retention logic boundaries
        snapshot_preserve_min = "2d";
        snapshot_preserve = "24h 7d 4w";

        # --- INFRASTRUCTURE AUTOMATION CONTROLS ---
        # Only snapshot when @home's btrfs generation actually moved. NOT
        # "ondemand" -- that means "snapshot only if a target subvolume is
        # reachable", and this instance declares no target at all, so it
        # would never snapshot. Pruning per snapshot_preserve* happens
        # either way.
        snapshot_create = "onchange";
        archive_preserve_min = "latest";
        archive_preserve = "7d 4w";

        # btrbk opens this itself, as User=btrbk (uid 998) -- not via the
        # btrfs-progs-sudo backend. It must therefore live somewhere that
        # user can write; /run is root-owned 0755, so /run/btrbk.lock is
        # EACCES and btrbk exits 3 before doing any work. StateDirectory=
        # gives us /var/lib/btrbk, owned btrbk:btrbk.
        lockfile = "/var/lib/btrbk/btrbk.lock";

        # @persist (since 2026-11-11) is the system state that survives
        # the root wipe (impermanence.nix). Its snapshots are what the
        # rustic "system" backup reads, so that backup is atomic like
        # /home's. Same schedule and retention; it changes every hour
        # (the journal), so it gets a snapshot every hour.
        volume."/mnt/btrfs-root".subvolume =
          {
            "@home".snapshot_dir = ".snapshots/home";
          }
          // lib.optionalAttrs config.nostrum.impermanence.enable {
            "@persist".snapshot_dir = ".snapshots/persist";
          };
      };
    };
  };

  # The btrbk module builds the unit itself and exposes no onFailure hook, so
  # wire the notifier onto the generated unit by name. Without this a broken
  # btrbk fails silently every hour -- which is exactly how the lockfile
  # EACCES above went unnoticed for 15 days.
  #
  # statix W20 ("The key `systemd` is first assigned here ... repeated
  # here") is deliberately ignored for this file: the separate systemd.*
  # assignments keep each unit next to the section it belongs to, which
  # reads better than one merged `systemd = { ... }` block. Reviewed by Rik.
  systemd.services.btrbk-local.onFailure = ["status-email-alert@%n.service" "status-ntfy-alert@%n.service"];

  # =========================================================================
  # 2. DECLARATIVE ATOMIC BACKUPS (NATIVE SYSTEMD RUSTIC CALL ENGINE)
  # =========================================================================
  systemd.services.rustic-atomic-backup = {
    description = "Atomic Daily Rustic Backup via Btrbk Snapshots";

    # Deliberately NO Requires=mnt-5CDbackup.mount.
    #
    # That hard dependency is what silently skipped the 08-26 and 08-27 runs.
    # The timer is Persistent=true, so a run missed while asleep fires the
    # instant the machine resumes -- in the same second tailscaled logs
    # "time jump detected ... probably wake from sleep" and "all links down;
    # pausing". CIFS then tried the Tailscale address over a dead network,
    # the mount unit failed, and the dependency failure aborted the systemd
    # *job* before the service ever activated. Because the unit never
    # activated, nothing set a failure result: `systemctl show` still reports
    # Result=success and ExecMainStatus=0 for a backup that did not happen.
    # Only the journal and the OnFailure= mail reveal it.
    #
    # The mount is now acquired inside the runner, with a candidate list and
    # a bounded retry, so a transient post-resume network state costs a few
    # seconds instead of a whole day's backup.
    after = ["multi-user.target" "tailscaled.service"];
    onFailure = ["status-email-alert@%n.service" "status-ntfy-alert@%n.service"];

    # cifs-utils: mount(8) execs mount.cifs out of PATH for -t cifs, and
    # without it the mount fails with "unknown filesystem type 'cifs'" even
    # though the kernel module is fine. Nothing else here needed adding --
    # the probe re-invokes this script's own interpreter via $BASH rather
    # than depending on a bash package being on PATH.
    path = with pkgs; [coreutils util-linux rustic gnutar gzip cifs-utils];

    serviceConfig = {
      Type = "oneshot";
      User = "root";

      # ENVIRONMENT INJECTION: Maps repository variables directly into the process layout
      Environment = [
        "RUSTIC_REPOSITORY=${serviceRepo}"
        "RUSTIC_NON_INTERACTIVE=true"
        "RUSTIC_CACHE_DIR=${rusticCacheDir}"
      ];

      # SECURE ROADMAP: Feeds rustic your secret file path strictly at runtime execution,
      # keeping the plain string out of the world-readable /nix/store directory.
      EnvironmentFile = config.sops.secrets."restic-vault-password".path;

      ExecStart = pkgs.writeShellScript "rustic-atomic-runner" ''
        set -euo pipefail

        # 0. Acquire the backup share ourselves, LAN first, Tailscale second.
        #
        # Each candidate is probed on 445 before mounting, so an unreachable
        # or unresolvable one costs 3 seconds instead of a mount timeout.
        # /dev/tcp is a bash builtin, not a real device, so it needs a bash
        # to run in -- $BASH is this script's own interpreter, which beats
        # putting a bash package on PATH: it cannot drift and adds nothing
        # to the closure.
        #
        # Worth knowing before tuning this: Tailscale already carries this
        # traffic over the local link when both ends are on the same LAN
        # (`tailscale ping 5cd-rack` reports a direct 4ms path, no DERP), so
        # trying the .local name first buys no throughput whatsoever. What it
        # buys is a working mount during the window after resume when
        # tailscaled has not finished reconnecting -- which is the only
        # window in which this service has ever failed.
        mkdir -p ${shareMnt}

        deadline=$(( $(date +%s) + ${toString mountDeadlineSecs} ))

        while ! mountpoint -q ${shareMnt}; do
          for host in ${lib.concatStringsSep " " shareHosts}; do
            if timeout 3 "$BASH" -c "</dev/tcp/$host/445" 2>/dev/null; then
              echo "Share answering at $host; mounting //$host/${sharePath}"
              if mount -t cifs "//$host/${sharePath}" ${shareMnt} -o '${cifsOpts}'; then
                break
              fi
              echo "Mount via $host failed; trying next candidate."
            else
              echo "No answer from $host:445."
            fi
          done

          if mountpoint -q ${shareMnt}; then
            break
          fi

          if [ "$(date +%s)" -ge "$deadline" ]; then
            echo "Error: backup share unreachable via ${lib.concatStringsSep ", " shareHosts} after ${toString mountDeadlineSecs}s."
            exit 1
          fi

          echo "No candidate reachable yet; retrying in 15s."
          sleep 15
        done

        echo "Backup share mounted at ${shareMnt}."

        # 1. Discover the most recent timestamped subvolume folder generated by btrbk
        # Use find + sort to handle unexpected blank states or space chars robustly
        #
        # `|| true` is deliberate: btrbk-local (hourly) and this service
        # (daily) both fire at :00:00, so at midnight they race. If btrbk is
        # mid-prune when find stats a subvolume it's in the middle of
        # deleting, find reports that one entry as gone and exits 1 -- even
        # though it already listed every other entry fine, including
        # whatever btrbk just created. Under pipefail that nonzero status
        # would otherwise trip `set -e` right here and abort before the
        # empty-result check below ever runs, discarding a perfectly good
        # $LATEST_SNAP. (Diagnosed from the 2026-09-01T00:00 failure: find
        # choked on a vanishing @home.20260829T1000 while btrbk was pruning
        # 23 stale hourly snapshots, one second after creating
        # @home.20260901T0000 -- the very snapshot this should have used.)
        LATEST_SNAP=$(find /mnt/btrfs-root/.snapshots/home/ -maxdepth 1 -type d -name "@home.*" | sort -r | head -n 1) || true

        if [ -z "$LATEST_SNAP" ]; then
          echo "Error: No btrbk snapshots discovered in pool. Aborting atomic pass."
          exit 1
        fi

        echo "Atomic lock achieved. Binding rustic to static snapshot: $LATEST_SNAP"
        mkdir -p /run/restic-atomic-home
        mount --bind "$LATEST_SNAP" /run/restic-atomic-home

        # 2. Refuse to run unless the repository already exists.
        #
        # This deliberately does NOT auto-init. `rustic init` here is a
        # footgun: if the share mounts but is empty, or points somewhere
        # unexpected, init silently creates a brand-new empty repository,
        # backs up into it, and exits 0 -- reporting success while the real
        # history sits unreachable and nothing fails to alert on. That is
        # exactly how a second repository appeared: the path moved from
        # /mnt/5CDbackup (restic, services.restic.backups) to
        # /mnt/5CDbackup/restic-repo (rustic), and this guard created a fresh
        # repo at the new location rather than complaining.
        #
        # Derive the path from RUSTIC_REPOSITORY instead of repeating the
        # literal, so the check cannot drift away from the repo it guards.
        if [ ! -f "$RUSTIC_REPOSITORY/config" ]; then
          echo "Error: no rustic repository at $RUSTIC_REPOSITORY (no 'config' file)."
          echo "Refusing to auto-initialise -- that would mask a missing, empty or wrong mount."
          echo "If a new repository really is intended, create it deliberately:"
          echo "    sudo rustic -r $RUSTIC_REPOSITORY init"
          exit 1
        fi

        # Administrator profile backup pipeline (rik)
        #
        # --exclude-if-present skips any directory holding a CACHEDIR.TAG
        # (bford.info/cachedir), e.g. Cargo's target/ dirs, which tag
        # themselves. Unlike Kopia, rustic only honours the tag when asked.
        # The explicit .cache globs stay: ~/.cache itself isn't tagged here.
        #
        # Maestral's config and sync index go with Dropbox: restored
        # without the (excluded) files, the index makes Maestral read the
        # empty folder as local deletions and upload them, wiping the
        # account. Without them, a restored home simply needs a fresh
        # `maestral start` link and full download.
        if [ -d "/run/restic-atomic-home/rik" ]; then
          echo "Syncing profile dataset: rik..."
          rustic backup \
            --as-path=/home/rik \
            --tag="user:rik" \
            --exclude-if-present=CACHEDIR.TAG \
            --glob="!/run/restic-atomic-home/rik/Downloads" \
            --glob="!/run/restic-atomic-home/rik/.cache" \
            --glob="!/run/restic-atomic-home/rik/Dropbox" \
            --glob="!/run/restic-atomic-home/rik/.config/maestral" \
            --glob="!/run/restic-atomic-home/rik/.local/share/maestral" \
            /run/restic-atomic-home/rik
        fi

        # Guest profile backup pipeline (guest)
        if [ -d "/run/restic-atomic-home/guest" ]; then
          echo "Syncing profile dataset: guest..."
          rustic backup \
            --as-path=/home/guest \
            --tag="user:guest" \
            --exclude-if-present=CACHEDIR.TAG \
            --glob="!/run/restic-atomic-home/guest/.cache" \
            /run/restic-atomic-home/guest
        fi

        # System state pipeline (see systemStatePaths above).
        ${
          if config.nostrum.impermanence.enable
          then ''
            # The newest @persist snapshot, found and bound the same way
            # as @home's (including the `|| true` against btrbk's prune
            # race). btrbk runs hourly at :00, so it's at most ~15 minutes
            # old. Stored as /persist. Left out: /var/log (the journal,
            # ~2 GB and churning; it's for debugging, not for restoring),
            # /var/cache (rustic's cache is this repo's own) and coredumps.
            LATEST_PERSIST=$(find /mnt/btrfs-root/.snapshots/persist/ -maxdepth 1 -type d -name "@persist.*" | sort -r | head -n 1) || true
            if [ -z "$LATEST_PERSIST" ]; then
              echo "Error: No @persist snapshots discovered. Aborting system state pass."
              exit 1
            fi
            echo "Syncing system state from $LATEST_PERSIST..."
            mkdir -p /run/restic-atomic-persist
            mount --bind "$LATEST_PERSIST" /run/restic-atomic-persist
            rustic backup \
              --as-path=/persist \
              --tag="system" \
              --glob="!/run/restic-atomic-persist/var/log" \
              --glob="!/run/restic-atomic-persist/var/cache" \
              --glob="!/run/restic-atomic-persist/var/lib/systemd/coredump" \
              /run/restic-atomic-persist
          ''
          else ''
            # Only paths that exist are passed, so a host without, say, an
            # RSA host key doesn't fail the whole run.
            echo "Syncing system state..."
            state_paths=()
            for p in ${lib.escapeShellArgs systemStatePaths}; do
              if [ -e "$p" ]; then
                state_paths+=("$p")
              else
                echo "  (skipping missing $p)"
              fi
            done
            rustic backup --tag="system" "''${state_paths[@]}"
          ''
        }

        echo "Backup stream transmission completed successfully."

        # 3. Retention, for this host's snapshots only. The repository is
        # meant to be shared with nostrum, and each host should thin only
        # what it wrote. Cheap: forget removes snapshot entries, not data.
        # The weekly rustic-prune frees the space.
        echo "Applying retention to ${config.networking.hostName}'s snapshots..."
        rustic forget --filter-host ${config.networking.hostName} ${retentionArgs}
      '';

      # Post-execution hook, in case rustic fails
      # Runs on every exit path, success or failure, including the deadline
      # abort above (where neither mount exists yet -- hence the guards).
      ExecStopPost = pkgs.writeShellScript "rustic-atomic-cleanup" ''
        echo "Tearing down atomic runtime namespaces..."
        if mountpoint -q /run/restic-atomic-home; then
          umount /run/restic-atomic-home
        fi
        rmdir /run/restic-atomic-home || true
        if mountpoint -q /run/restic-atomic-persist; then
          umount /run/restic-atomic-persist
        fi
        rmdir /run/restic-atomic-persist 2>/dev/null || true

        # Drop the share too, so a stale or half-open CIFS mount cannot be
        # inherited by the next run and mistaken for a healthy one.
        if mountpoint -q ${shareMnt}; then
          umount ${shareMnt}
        fi
        rmdir ${shareMnt} || true
      '';
    };
  };

  # =========================================================================
  # 3. AUTOMATED SYSTEMD BACKUP SCHEDULER TIMER
  # =========================================================================
  systemd.timers.rustic-atomic-backup = {
    description = "Timer for Atomic Daily Rustic Backups";
    wantedBy = ["timers.target"];
    timerConfig = {
      # NOT "daily" (= *-*-* 00:00:00) -- btrbk-local is "hourly" (=
      # *:00:00), so midnight is also one of its firings, and the two used
      # to land in the same second. When btrbk's prune deleted an aged-out
      # snapshot while this service's `find` was mid-stat on it, find's
      # transient nonzero exit (see LATEST_SNAP above) killed the whole
      # backup -- see the 2026-09-01T00:00 failure. Offsetting 15 minutes
      # past the hour keeps this "nightly, around midnight" while clearing
      # every hourly boundary btrbk can fire on, not just this one.
      OnCalendar = "*-*-* 00:15:00";
      Persistent = true;
    };
  };

  # =========================================================================
  # 3b. WEEKLY PRUNE
  # Frees the data that no remaining snapshot uses (forget, above, only
  # drops the snapshot entries). Heavy on a large repository, so weekly,
  # and from ONE host only: datum and nostrum share the repo, and only the
  # host whose timer is on prunes. That's datum until nostrum's cutover
  # (nostrum/conversion-plan.md, phase 5), then nostrum: set pruneHere to
  # true here and to false in datum-config on the same day, deploy both,
  # and check the next Sunday that only nostrum ran it. With it false the
  # service still exists, for a manual `systemctl start rustic-prune`.
  # rustic's default --keep-delete (23h) leaves packs marked for deletion
  # in place until a later prune, so a backup another host runs at the
  # same moment can't lose data it's still referencing.
  #
  # The repo is reached through the /mnt/5CDbackup automount, like
  # backup-rustic: no Requires= on a mount unit (see the 08-26 lesson in
  # section 2). If the share isn't there, rustic fails and the alerts
  # below fire.
  # =========================================================================
  systemd.services.rustic-prune = {
    description = "Weekly rustic prune of the backup repository";
    after = ["network-online.target" "tailscaled.service" "rustic-atomic-backup.service"];
    wants = ["network-online.target"];
    onFailure = ["status-email-alert@%n.service" "status-ntfy-alert@%n.service"];
    path = [pkgs.rustic];
    serviceConfig = {
      Type = "oneshot";
      User = "root";
      Environment = [
        "RUSTIC_REPOSITORY=${interactiveRepo}"
        "RUSTIC_NON_INTERACTIVE=true"
        "RUSTIC_CACHE_DIR=${rusticCacheDir}"
      ];
      EnvironmentFile = config.sops.secrets."restic-vault-password".path;
      ExecStart = "${lib.getExe pkgs.rustic} prune";
      Nice = 10;
      IOSchedulingClass = "idle";
    };
  };

  systemd.timers.rustic-prune = {
    wantedBy = lib.optional pruneHere "timers.target";
    timerConfig = {
      # Sunday, between the 00:15 backup and the 03:00 nightly update.
      # Persistent: a missed week runs on the next wake.
      OnCalendar = "Sun *-*-* 01:30:00";
      Persistent = true;
    };
  };

  # ======================================================================
  # 4. PANIX OUTBOUND EMAIL TRANSIT PIPELINE (MSMTP)
  # ======================================================================
  programs.msmtp = {
    enable = true;
    accounts = {
      default = {
        host = "mail.panix.com";
        port = 587;
        tls = true;
        tls_starttls = true;
        auth = true;
        user = "rik";
        # Without this msmtp exits 78 with "envelope-from address is missing"
        # and no mail is ever sent. Must be the authenticated user's real
        # address -- panix rejects an envelope sender that doesn't match.
        from = "rik@panix.com";
        passwordeval = "cat ${config.sops.secrets."panix-smtp-password".path}";
      };
    };
  };
  # =========================================================================
  # 5. GLOBAL SYSTEMD FAILURE EMAIL NOTIFIER
  # Automatically triggers on service drops and dispatches status via msmtp
  # =========================================================================
  systemd.services."status-email-alert@" = {
    description = "Status Email Alert Handler for %i";
    path = with pkgs; [coreutils systemd msmtp];
    serviceConfig = {
      Type = "oneshot";
      # Not root (2026-11-22; sandboxing in alert-sandbox.nix): a throwaway
      # user, in systemd-journal to read the failed unit's log, handed the
      # SMTP password by systemd (which reads the root-only sops file for
      # it). /etc/msmtprc's passwordeval points at that sops file, which
      # this user can't read, so the msmtp call below overrides it.
      DynamicUser = true;
      SupplementaryGroups = ["systemd-journal"];
      LoadCredential = ["smtp-password:${config.sops.secrets."panix-smtp-password".path}"];
      # %i is passed as argv[1], NOT interpolated into the script body.
      # systemd expands specifiers only in the unit file's ExecStart= line;
      # inside the script writeShellScript points at, "%i" stays literal
      # (journalctl rejected it: Invalid unit name "%i" escaped as "\x25i").
      # Use %i and never %I here -- %I would unescape the dashes in a name
      # like rustic-atomic-backup.service into slashes.
      ExecStart = "${pkgs.writeShellScript "systemd-email-alert" ''
        set -euo pipefail

        UNIT="$1"

        # Recipient per unit, for procmail on panix: <tag>@rik.users.panix.com
        # is delivered as rik+<tag>@panix.com and sorted on the tag. Only the
        # recipient varies -- the sender must stay rik@panix.com (see the
        # msmtp account below). Both tags are filed into one procmail mailbox,
        # 5CDsystems, shared with datum, pve, pve2 and the qdevice. Untagged units fall back to the plain address so a
        # new onFailure user still gets through before it's given a tag.
        case "$UNIT" in
          btrbk-local.service | rustic-atomic-backup.service | rustic-prune.service)
            TO=nostrum-backup@rik.users.panix.com ;;
          nixos-nightly-upgrade.service)
            TO=nostrum-build@rik.users.panix.com ;;
          *) TO=rik@panix.com ;;
        esac

        # Get the logs for the service that failed
        SERVICE_LOGS=$(journalctl -u "$UNIT" -n 50 --no-pager)

        # Construct a clean email payload
        # Note: msmtp looks for a blank line after headers to identify the message body
        cat <<EOF | msmtp --account=default \
          --passwordeval="cat $CREDENTIALS_DIRECTORY/smtp-password" "$TO"
        From: nostrum systemd <rik@panix.com>
        To: $TO
        Subject: [SYSTEMD ALERT] $UNIT has FAILED on nostrum

        The systemd service unit "$UNIT" has entered a failed state.

        -----------------------------------------------------------------
        LAST 50 LOG ENTRIES FROM JOURNAL:
        -----------------------------------------------------------------
        $SERVICE_LOGS
        EOF
        echo "Alert dispatch completed for failure event instance: $UNIT"
      ''} %i";
    };
  };
}
