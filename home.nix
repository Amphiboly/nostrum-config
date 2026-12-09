# ~/Projects/datum-config/home.nix
{pkgs, ...}: {
  imports = [
    ./home/modules/theme/fonts.nix
    ./home/modules/unix-tools/git.nix
    ./home/modules/unix-tools/git-identity-rik.nix
    ./home/modules/unix-tools/ziggity.nix
    ./home/modules/unix-tools/direnv.nix
    ./home/modules/unix-tools/cli-utils.nix
    ./home/modules/unix-tools/fastfetch-rik.nix
    ./home/modules/unix-tools/nix-index.nix
    ./home/modules/unix-tools/gen-diff.nix
    ./home/modules/unix-tools/python.nix
    ./home/modules/unix-tools/claude-code.nix
    ./home/modules/unix-tools/claude-code-rik.nix
    ./home/modules/shell/zsh.nix
    ./home/modules/shell/zsh-rik.nix
    ./home/modules/shell/starship.nix
    ./home/modules/shell/fzf-zoxide.nix
    ./home/modules/terminal/kitty.nix
    ./home/modules/terminal/kitty-rik.nix
    ./home/modules/terminal/kitty-dev-session.nix
    ./home/modules/editors/vim.nix
    ./home/modules/editors/vim-rik.nix
    ./home/modules/editors/helix.nix
    ./home/modules/editors/helix-rik.nix
    ./home/modules/browsers/firefox.nix
    ./home/modules/browsers/firefox-rik.nix
    ./home/modules/browsers/zen.nix
    ./home/modules/browsers/zen-rik.nix
    ./home/modules/media/mpv.nix
    ./home/modules/media/tera.nix
    ./home/modules/productivity/office.nix
    ./home/modules/productivity/okular.nix
    ./home/modules/productivity/document-fonts.nix
    ./home/modules/productivity/thunderbird.nix
    ./home/modules/chat/iamb.nix
    ./home/modules/chat/zoom.nix
    ./home/modules/chat/claude-desktop.nix
    ./home/modules/productivity/maestral-service.nix
    ./home/modules/productivity/maestral-service-rik.nix
    ./home/modules/productivity/rclone-dropbox.nix
    ./home/modules/productivity/syncthing.nix
    ./home/modules/productivity/syncthing-rik.nix
    ./home/modules/desktop-integration/xdg.nix
    ./home/modules/desktop-integration/luciole-scripts.nix
    ./home/modules/desktop-integration/onepassword.nix
    ./home/modules/desktop-integration/compose-key.nix
    ./home/modules/desktop-integration/wallpapers.nix
    ./home/modules/desktop-integration/noctalia.nix
    ./home/modules/desktop-integration/noctalia-rik.nix
    ./home/modules/desktop-integration/umbriel-rik.nix
    ./home/modules/desktop-integration/umbriel-effects-rik.nix
    ./home/modules/desktop-integration/sdl-freerdp.nix
    ./home/modules/desktop-integration/sdl-freerdp-rik.nix
  ];

  home = {
    username = "rik";
    homeDirectory = "/home/rik";
    stateVersion = "26.05";
  };

  # =========================================================================
  # Rik-specific one-off scripts (not a shared category, so it stays here)
  # =========================================================================
  home.packages = with pkgs; [
    # No runtimeInputs: mksecrets fetches sops itself when it's missing.
    (writeShellApplication {
      name = "mksecrets";
      runtimeInputs = [];
      text = builtins.readFile ./mksecrets.sh;
    })
  ];
}
