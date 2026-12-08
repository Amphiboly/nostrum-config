# hosts/nostrum/default.nix
#
# The complete module composition for this one machine (HP ZBook Firefly
# 16 G10, i7-1355U, 64 GB, Iris Xe + RTX A500).
# Started 2026-11-28 as a copy of datum-config; independent since.
# Cross-machine-reusable capability lives in ../../modules/nixos/; this file
# only decides which of those + hardware modules apply to "nostrum".
{
  inputs,
  config,
  ...
}: {
  imports = [
    # Hardware & Platform
    inputs.nixos-hardware.nixosModules.common-cpu-intel
    inputs.nixos-hardware.nixosModules.common-pc-laptop
    inputs.nixos-hardware.nixosModules.common-pc-ssd
    ./hardware-configuration.nix
    ./laptop-configuration.nix

    # Disko
    inputs.disko.nixosModules.disko
    ./disko-config.nix

    # Sops Secrets (shared ones: modules/nixos/secrets.nix)
    inputs.sops-nix.nixosModules.sops
    ./secrets.nix

    # Secure Boot: lanzaboote replaces systemd-boot (see secure-boot.nix)
    inputs.lanzaboote.nixosModules.lanzaboote

    # Impermanence: state preserved from /persist (impermanence.nix,
    # IMPERMANENCE-PLAN.md)
    inputs.preservation.nixosModules.default
    ../../modules/nixos/impermanence.nix

    # Core system modules
    ../../modules/nixos/secrets.nix
    ../../modules/nixos/sudo.nix
    ../../modules/nixos/journald.nix
    ../../modules/nixos/sysrq.nix
    ../../modules/nixos/lockup-detection.nix
    ../../modules/nixos/boot.nix
    ../../modules/nixos/secure-boot.nix
    ../../modules/nixos/firmware.nix
    ../../modules/nixos/dgpu.nix
    ../../modules/nixos/networking.nix
    ../../modules/nixos/bluetooth.nix
    ../../modules/nixos/backups.nix
    ../../modules/nixos/ntfy-alerts.nix
    ../../modules/nixos/alert-sandbox.nix
    ../../modules/nixos/filesystems.nix
    ../../modules/nixos/printing.nix
    ../../modules/nixos/fonts.nix
    ../../modules/nixos/nix-settings.nix
    ../../modules/nixos/build-host.nix
    ../../modules/nixos/nightly-upgrade.nix
    ../../modules/nixos/power-management.nix
    ../../modules/nixos/pipewire.nix
    ../../modules/nixos/session-daemons.nix
    ../../modules/nixos/ssh.nix
    ../../modules/nixos/fingerprint.nix
    ../../modules/nixos/onepassword.nix
    ../../modules/nixos/kdeconnect.nix
    ../../modules/nixos/remote-desktop.nix
    ../../modules/nixos/dropbox-sync.nix
    ../../modules/nixos/system-environment.nix
    ../../modules/nixos/fastfetch.nix
    ../../modules/nixos/monitoring.nix
    # Loader shim for generic-Linux binaries (Claude Desktop's Code tab)
    ../../modules/nixos/nix-ld.nix

    # Users
    ../../modules/nixos/users/default.nix
    ../../modules/nixos/users/root.nix
    ../../modules/nixos/users/rik.nix

    # Desktop: Umbriel (compositor) + Noctalia (shell, per-user in Home
    # Manager) is the only session, behind noctalia-greeter. COSMIC and
    # cosmic-greeter were the desktop and login screen until 2026-11-03
    # (tag last-cosmic).
    ../../modules/nixos/desktop/noctalia-greeter.nix
    ../../modules/nixos/desktop/umbriel.nix
    ../../modules/nixos/desktop/shared-services.nix
    # File manager: Luciole (Noctalia's) since 2026-11-16. Strata was on
    # trial 2026-11-14..16 (git history); thunar.nix before that.
    ../../modules/nixos/desktop/luciole.nix

    # Home Manager: system-managed activation (requires a full rebuild).
    # For rebuild-free per-user switches, see flake.nix's homeConfigurations.
    inputs.home-manager.nixosModules.home-manager
  ];

  # IMPERMANENCE-PLAN.md: state preserved from /persist (stage 2, since
  # 2026-11-09), and / wiped at every boot (stage 3, since 2026-11-11).
  # Setting wipe to false stops the wiping and keeps the preservation.
  nostrum.impermanence = {
    enable = true;
    wipe = true;
  };

  nixpkgs.config.allowUnfree = true;
  nixpkgs.overlays = [
    inputs.nur.overlays.default
    # Noctalia's and Umbriel's overlays are deliberately NOT applied here --
    # they would build `pkgs.noctalia`/`pkgs.umbriel` against this overlay
    # stack (NUR etc.), which no binary cache matches. Both packages come
    # straight from the flakes instead (noctalia.nix, umbriel.nix).
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "hm-backup";
    extraSpecialArgs = {inherit inputs;};
    sharedModules = [
      inputs.sops-nix.homeManagerModules.sops
      {systemd.user.startServices = "sd-switch";}
    ];
    users = {
      rik = {
        imports = [../../home.nix];
        # Host-specific, so it lives here rather than in the HM modules
        # (which stay usable standalone). HM's syncthing unit copies both
        # files into ~/.local/state/syncthing at every start (ExecStartPre).
        services.syncthing = {
          cert = config.sops.secrets."syncthing-nostrum-cert".path;
          key = config.sops.secrets."syncthing-nostrum-key".path;
        };
      };
    };
  };
}
