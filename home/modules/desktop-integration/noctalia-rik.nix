# home/modules/desktop-integration/noctalia-rik.nix
#
# rik's Noctalia settings, split out from the shared enable/package logic in
# noctalia.nix so guest can carry an independently-editable config instead of
# sharing rik's (see noctalia-guest.nix). Noctalia's own settings UI is still
# the right place for further tweaks; re-export from there and drop the
# result back into assets/rik/noctalia.toml to update this baseline.
#
# The rest wires up the app templates listed in that file's
# [theme.templates], for apps that have no module of their own here. Apps
# that do are wired in their own files: kitty-rik.nix, helix-rik.nix,
# starship.nix, zsh-rik.nix (fzf), zen-rik.nix, umbriel-rik.nix.
# btop, yazi, bat and Thunderbird need nothing: their configs are writable,
# so Noctalia's hooks select the theme themselves. Neither do KDE apps
# (kcolorscheme): Noctalia writes the colours into ~/.config/kdeglobals,
# itself writable, and signals running KDE apps to reload. Claude Code needs the
# theme picked once, by hand, with /theme.
{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: {
  # The asset is parsed and its font replaced by theme.font.gui
  # (theme/fonts.nix), so the GUI font is set in one place next to the
  # terminal font. The asset carries no font_family; if a re-export from
  # Noctalia's settings brings one back, this still wins. A font chosen in
  # Noctalia's own Settings at runtime lands in
  # ~/.local/state/noctalia/settings.toml, which overrides both.
  #
  # The values that name the machine (the nix-monitor update button, the
  # nix-status widget's flake) come from the hostname, not the asset, so the
  # asset is the same for datum and nostrum and a cherry-pick between
  # datum-config and nostrum-config can't carry one host's paths to the
  # other (it did on 2026-12-10, through a re-export on nostrum whose live
  # settings came from datum's home). A re-export brings them back into the
  # asset; delete them there again, though these win either way.
  #
  # pure_black_dark is per machine for a different reason: nostrum's panel
  # is OLED, where true black switches pixels off; datum's LCD gains
  # nothing. Also set here rather than in the asset, so the asset stays
  # identical in both repos. (Widget positions need no such treatment:
  # Noctalia rescales them to each output's logical size by itself.)
  programs.noctalia.settings = let
    host = osConfig.networking.hostName;
    flakeDir = "${config.home.homeDirectory}/Projects/${host}/${host}-config";
  in
    lib.recursiveUpdate
    (builtins.fromTOML (builtins.readFile ../../../assets/rik/noctalia.toml))
    {
      shell.font_family = config.theme.font.gui;
      theme.pure_black_dark = host == "nostrum";
      plugin_settings."avivbintangaringga/nix-monitor".update_command = "cd ${flakeDir}/ && ./deploy.sh";
      plugin_settings."mindnbytes/nix-status" = {
        flake_dir = flakeDir;
        nixos_configuration = host;
      };
    };

  # glow: the template renders ~/.config/glow/noctalia.json. Glow 3 doesn't
  # expand ~ or $VARS in a style path from its config file, so the README
  # has the absolute path set through the environment.
  home.sessionVariables.GLOW_STYLE = "${config.xdg.configHome}/glow/noctalia.json";

  # zathura: the template renders noctaliarc next to zathurarc and only
  # runs (requires_path) once ~/.config/zathura exists; its hook then
  # re-sources running instances over D-Bus. zathura loads it only if
  # zathurarc includes it.
  #
  # Qt Widgets apps: the template renders
  # colors/noctalia.conf under both ~/.config/qt5ct and qt6ct, but has no
  # hook to select it, and qt{5,6}ct only use a palette that
  # color_scheme_path names. So both confs are managed here. They're
  # read-only as a result, and the qt5ct/qt6ct GUIs can't save; nothing
  # was set through them anyway. qt.enable and QT_QPA_PLATFORMTHEME come
  # from modules/nixos/desktop/shared-services.nix. Qt apps read the
  # palette at startup, so restart them after a theme change. Kirigami
  # apps such as KDE Connect ignore this palette: their style
  # (qqc2-desktop-style) reads KColorScheme, i.e. kdeglobals, which the
  # kcolorscheme template covers.
  xdg.configFile = let
    qtct = dir: {
      text = ''
        [Appearance]
        color_scheme_path=${config.xdg.configHome}/${dir}/colors/noctalia.conf
        custom_palette=true
        standard_dialogs=xdgdesktopportal
      '';
    };
  in {
    "zathura/zathurarc".text = ''
      include noctaliarc
    '';
    "qt5ct/qt5ct.conf" = qtct "qt5ct";
    "qt6ct/qt6ct.conf" = qtct "qt6ct";
  };

  # LibreOffice: the template's hook packs the colours into an .oxt
  # extension and installs it with unopkg (skipped while LibreOffice runs;
  # close it and re-render the theme). The hook needs python3 and zip,
  # which aren't on the user PATH the service inherits, so the service
  # starts noctalia with them prepended. Hooks run as children of noctalia
  # and inherit its PATH.
  #
  # Plugin daemons are children too. The Global Menu community plugin
  # (amancode22/global-menu) runs a bare `python3 globalmenu_daemon.py`
  # that imports dbus, gi and treelib, so the python here carries them;
  # without them the daemon dies at import and noctalia respawns it every
  # ~24 s with no widget ever showing. wtype is its optional keystroke
  # backend for shortcut menus. Umbriel provides the
  # wlr-foreign-toplevel protocol it tracks windows with.
  systemd.user.services.noctalia.Service.ExecStart = lib.mkForce (
    toString (pkgs.writeShellScript "noctalia-with-hook-tools" ''
      export PATH=${lib.makeBinPath [
        (pkgs.python3.withPackages (ps: [ps.dbus-python ps.pygobject3 ps.treelib]))
        pkgs.zip
        pkgs.wtype
      ]}''${PATH:+:$PATH}
      exec ${lib.getExe config.programs.noctalia.package} "$@"
    '')
  );
}
