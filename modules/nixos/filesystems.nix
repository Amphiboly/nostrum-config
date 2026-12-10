# modules/nixos/filesystems.nix
_: {
  fileSystems = {
    # 5CD-RACK TAILSCALE SMB/CIFS NETWORK SHARES MATRIX
    "/mnt/5CDbackup" = {
      # Natively links to your static, secure Tailscale network rack share endpoint
      # The folder holds the rustic repository datum and nostrum
      # back up to; it was n/datum until 2026-11-24. Keep in step with
      # sharePath in backups.nix.
      device = "//100.76.108.83/n/riksNixBackups";
      fsType = "cifs";
      options = [
        # --- Core Automation & Network Startup Syncing Hooks ---
        "x-systemd.automount"
        "noauto"
        "nofail"
        "x-systemd.mount-timeout=30"
        "x-systemd.after=sops-nix.service"
        "x-systemd.idle-timeout=60" # Saves battery by dropping active connections when idle
        "_netdev"

        # --- Explicit Permissions Overrides (Matched from your Host) ---
        "uid=1000"
        "gid=100" # Uses the standard NixOS global users group ID
        "file_mode=0777" # Permissive file clearance matched from host string
        "dir_mode=0777" # Permissive directory clearance matched from host string

        # --- Cryptographic Security Keys Pipeline Link ---
        "credentials=/run/secrets/w11-cifs-credentials"

        # --- High-Performance Network Driver Options ---
        "vers=3.1.1" # Forces your host's crisp SMB 3.1.1 security protocol
        "cache=strict"
        "soft" # Prevents kernel panics if the network drops out mid-flight
        "nounix"
        "iocharset=utf8"
      ];
    };
    "/mnt/btrfs-root" = {
      # By label, not partition or mapping: the "main" pool moved from a
      # plain partition into the LUKS mapping at the 2026-10-12 reinstall,
      # and the label kept this mount working unchanged.
      device = "/dev/disk/by-label/main";
      fsType = "btrfs";
      options = ["subvolid=5" "noatime"];
    };
  };

  # IDIOMATIC SYSTEMD FILE ATTRIBUTE PROVISIONS (DROPBOX SAFETY)
  # Natively creates your path boundaries and locks down strict Btrfs properties
  systemd.tmpfiles.rules = [
    # Syntax: type path                  mode user group age argument
    # 'h' forces systemd to apply the strict +C (NOCOW/No-Compression) flag atomically [a]
    "d /home/rik/Dropbox 0700 rik users - -"
    "h /home/rik/Dropbox - - - - +C"
    # rclone's VFS cache for ~/DropboxCloud (rclone-dropbox.nix), up to 20 GB
    # of churn. As a nested subvolume it's left out of btrbk's hourly @home
    # snapshots, which would otherwise keep old cache files for weeks. 'v'
    # only creates it if the path doesn't exist yet.
    # ~/.cache first: on a fresh home tmpfiles would otherwise create the
    # missing parent as root, and Home Manager then fails on
    # ~/.cache/nix-index before making any links (first boot, 2026-12-10).
    "d /home/rik/.cache 0755 rik rik -"
    "v /home/rik/.cache/rclone 0700 rik rik -"
    # Automatically ensures /mnt/btrfs-root/.snapshots/home exists with
    # secure root-only permissions (0700) on every single boot sequence [a].
    "d /mnt/btrfs-root/.snapshots/home 0700 root root - -"
    # The same for @persist's snapshots (btrbk in backups.nix). Created
    # whether or not impermanence is on; empty and harmless without it.
    "d /mnt/btrfs-root/.snapshots/persist 0700 root root - -"
  ];
}
