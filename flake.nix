# flake.nix
{
  description = "NixOS flake for nostrum, HP ZBook Firefly 16 G10";

  inputs = {
    #   nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";
    # TEMPORARY: mcp-nixos only (home/modules/unix-tools/claude-code.nix).
    # nixos-unstable 3ec636362e18 (2026-10-25) carries python `mcp` 2.x, and
    # fastmcp-slim 3.4.7 marks itself broken against mcp >= 2, which takes
    # mcp-nixos down with it. This is the last channel release that built it;
    # being a releases.nixos.org URL it's fixed, so `nix flake update` won't
    # move it. Drop this input (and the reference in claude-code.nix) once
    # NixOS/nixpkgs#563493 (fastmcp -> 4.x) reaches nixos-unstable.
    nixpkgs-mcp.url = "https://releases.nixos.org/nixos/unstable/nixos-26.11pre1097682.02c087f3fe67/nixexprs.tar.zst";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Secure Boot (modules/nixos/secure-boot.nix). Pinned to a release tag,
    # as upstream recommends; bump the tag by hand.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Prebuilt nix-index database, regenerated weekly upstream, for comma
    # and the shell's command-not-found hint (home/modules/unix-tools/
    # nix-index.nix). The database is plain data, so following our
    # nixpkgs costs nothing: only the small nix-index/comma wrappers build.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Luciole, Noctalia's own file manager, the GUI file manager since
    # 2026-11-16 (modules/nixos/desktop/luciole.nix). Not in nixpkgs and no
    # binary cache, so it builds here whatever it follows; following ours
    # spares a second nixpkgs.
    luciole = {
      url = "github:noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Claude Desktop (home/modules/chat/claude-desktop.nix), repackaged
    # from Anthropic's apt .deb; not in nixpkgs, no binary cache. Its
    # package set allows unfree itself, so following ours needs no
    # allowUnfree change and spares a second nixpkgs.
    #
    # TEMPORARY (2026-12-08): our fork's bump-18.35363.2 branch. Upstream's
    # auto-update has failed since 12-02 (the apt repo dropped InRelease)
    # and is stuck on 6.28899.6; fix in tomsch/claude-desktop-nix#2. Once
    # that is merged and upstream has bumped past 18.35363.2, go back to
    # "github:tomsch/claude-desktop-nix" -- this branch never moves.
    # The nightly report watches the PR (forkPins, nightly-upgrade.nix).
    claude-desktop = {
      url = "github:Amphiboly/claude-desktop-nix/bump-18.35363.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Impermanence (IMPERMANENCE-PLAN.md, modules/nixos/impermanence.nix):
    # bind mounts and symlinks from /persist. It has no inputs to follow.
    preservation.url = "github:nix-community/preservation";
    # Noctalia desktop shell + its Umbriel compositor: the desktop since
    # COSMIC went on 2026-11-03 (modules/nixos/desktop/umbriel.nix; tag
    # last-cosmic has the COSMIC config).
    #
    # Neither follows our nixpkgs, as docs.noctalia.dev/noctalia/getting-
    # started/nixos asks: with their own pinned nixpkgs the derivations match
    # what upstream CI pushes to noctalia.cachix.org and umbriel.cachix.org
    # (both in nix-settings.nix), so updates download instead of compiling.
    # Following ours made every nixpkgs bump -- i.e. most nights -- rebuild
    # both on nostrum.
    #
    # The risk this accepts, and the guard on it: the GPU driver is never
    # bundled -- libglvnd dlopens it from /run/opengl-driver, i.e. the
    # *system's* Mesa -- so a build on an older glibc than ours dies with
    # "eglGetDisplay failed" once Mesa needs newer glibc symbols. That broke
    # the shell on 2026-09-29 (noctalia on glibc 2.42, us on 2.44), and we
    # followed nixpkgs from then until 2026-10-15. Reported upstream as
    # github.com/noctalia-dev/noctalia/issues/4668; their fix (e639a87e,
    # 2026-10-03) checks hourly whether nixos-unstable's glibc differs from
    # their lock and bumps nixpkgs if so, which shrinks the window from a
    # week to about an hour plus CI time. The remaining race (a glibc bump
    # just before our 03:00 nightly) is caught at evaluation: noctalia.nix
    # and umbriel.nix assert that each one's glibc is at least ours, so a
    # stale pin fails the nightly build (flake.lock restored, mail sent)
    # instead of booting into a broken shell.
    #
    # noctalia tracks the `cachix` branch, which only advances to commits
    # upstream CI has built and tested.
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    umbriel.url = "github:noctalia-dev/umbriel";
    # Community GLSL effects for Umbriel (home/modules/desktop-integration/
    # umbriel-effects-rik.nix). Not a flake: just files, used from the store.
    community-umbriel-shaders = {
      url = "github:noctalia-dev/community-umbriel-shaders";
      flake = false;
    };
  };

  outputs = {
    nixpkgs,
    home-manager,
    nur,
    ...
  } @ inputs: let
    system = "x86_64-linux";
    # Instantiated once, correctly (with the NUR overlay applied), and reused
    # by every standalone home-manager output below.
    pkgs = import nixpkgs {
      inherit system;
      config.allowUnfree = true;
      overlays = [nur.overlays.default];
    };
  in {
    # Reinstalling nostrum from scratch, on the same laptop (disk lost or
    # wiped). The first install (from Fedora, 2026) followed
    # nostrum/conversion-plan.md in ~/Projects/manage instead. The firmware keeps its enrolled Secure Boot keys through all
    # of this; turning Secure Boot off doesn't clear them. So with the
    # signing keys restored, nothing needs enrolling again.
    #
    # Needed from 1Password: the sops age key, the LUKS passphrase (disko
    # asks for it) and the TPM PIN. Everything else comes from the age key:
    # it decrypts secrets/common.yaml and secrets/nostrum.yaml, which hold
    # the CIFS credentials, the rustic password and the rest.
    #
    #  1. Firmware: Secure Boot off (the NixOS installer isn't signed with
    #     anything this machine trusts). Leave the keys alone; never "Clear
    #     All Secure Boot Keys", which wipes dbx too.
    #  2. Boot the installer, get online, clone this repo, and partition:
    #       nix run github:nix-community/disko -- --mode disko \
    #         hosts/nostrum/disko-config.nix
    #     That mounts the new system at /mnt.
    #  3. Age key: paste it from 1Password into
    #     /mnt/persist/var/lib/sops/age/keys.txt (root, 0600). Without it
    #     no boot can decrypt rik-password-hash or root-password-hash, and
    #     both accounts are locked (users/rik.nix, users/root.nix).
    #  4. System state from the nightly backup (backups.nix, tag "system")
    #     into /mnt/persist (impermanence.nix): everything that survives
    #     the root wipe. Decrypt what's needed with
    #       SOPS_AGE_KEY_FILE=/mnt/persist/var/lib/sops/age/keys.txt \
    #         nix shell nixpkgs#sops -c sops -d secrets/common.yaml
    #     mount //5cd-rack.local/n/riksNixBackups with the CIFS credentials, then
    #       nix shell nixpkgs#rustic -c rustic -r <share>/restic-repo \
    #         snapshots --filter-host nostrum --filter-tags system
    #       ... restore <id>:/persist /mnt/persist
    #     The repo is shared with datum: always filter by host, or a
    #     restore can pick up datum's state. Then, BEFORE installing,
    #     copy three of them to their live paths as well:
    #       for d in sops sbctl nixos; do
    #         mkdir -p /mnt/var/lib && cp -a /mnt/persist/var/lib/$d /mnt/var/lib/
    #       done
    #     nixos-install runs activation in a chroot without preservation's
    #     mounts: sops reads the age key, the users script the uid/gid map,
    #     and lanzaboote signs the boot files with the sbctl keys, failing
    #     without them. These copies are on @, so the first boot's wipe
    #     moves them to old_roots/; from then on /persist serves them.
    #     No backup? `sbctl create-keys` into /mnt/persist/var/lib/sbctl
    #     (and the copy above), and enroll them after step 6
    #     (secure-boot.nix, steps 1-3). Also create a machine-id, or every
    #     boot gets a new one:
    #       systemd-machine-id-setup --root=/mnt/persist
    #  5. nixos-install --flake .#nostrum --no-root-passwd. root's password
    #     comes from sops (users/root.nix); a password typed at the prompt
    #     would be replaced at the next activation anyway.
    #  6. Reboot, then Secure Boot on in the firmware. It boots, because the
    #     restored keys signed everything. `sudo sbctl verify` to check.
    #  7. TPM2 + PIN: the LUKS header is new, so enroll again, with Secure
    #     Boot already on (the slot is bound to PCR 7). Command in the
    #     header of hosts/nostrum/disko-config.nix.
    #  8. /home from rustic (--filter-host nostrum, tag user:rik), then
    #     `nh os switch .` so Home Manager takes over.
    #
    # A different board, or firmware reset to factory keys, means
    # enrolling again in step 6 whatever the backup holds.
    #
    # Changing a login password: users/default.nix.
    nixosConfigurations.nostrum = nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = {inherit inputs;};
      modules = [
        ./hosts/nostrum
        # The commit this generation was built from, for
        # `nixos-version --configuration-revision`: the full hash from a
        # clean tree, "<hash>-dirty" from one with uncommitted changes
        # (that hash is the last commit, not what was built), null when
        # there's no git (e.g. a path: build of a Syncthing copy).
        {system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;}
      ];
    };

    # Standalone per-user configs: `home-manager switch --flake .#<user>`
    # applies without sudo or a system rebuild, for users (like guest) who
    # shouldn't need wheel access just to tweak their own home config.
    homeConfigurations = let
      mkHome = homeModule:
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = {
            inherit inputs;
            osConfig = null; # only set when integrated via nixosModules.home-manager
          };
          modules = [
            inputs.sops-nix.homeManagerModules.sops
            {systemd.user.startServices = "sd-switch";}
            homeModule
          ];
        };
    in {
      rik = mkHome ./home.nix;
      guest = mkHome ./home-guest.nix;
    };

    packages.${system} = {
      # `nix build .#context-lmtx` -- see pkgs/context-lmtx for what this is
      # and how to update its pin when upstream ships a new ConTeXt.
      context-lmtx = pkgs.callPackage ./pkgs/context-lmtx {};
      # `nix build .#pandoc-bin` -- upstream's static pandoc release, newer
      # than nixpkgs'; see pkgs/pandoc-bin.
      pandoc-bin = pkgs.callPackage ./pkgs/pandoc-bin {};
      # `nix build .#ziggity` -- git TUI built from source; see pkgs/ziggity.
      ziggity = pkgs.callPackage ./pkgs/ziggity {};
      # `nix build .#tera` -- internet radio TUI (mpv); see pkgs/tera.
      tera = pkgs.callPackage ./pkgs/tera {};
      # `nix build .#luciole-scripts` -- Luciole's extra right-click
      # actions; see pkgs/luciole-scripts.
      luciole-scripts = pkgs.callPackage ./pkgs/luciole-scripts {};
    };

    # `nix fmt` / `nix fmt -- --check .` -- reformats the whole tree with
    # alejandra (also nixd's formatter in vim, home/modules/editors/vim.nix).
    formatter.${system} = pkgs.alejandra;
  };
}
