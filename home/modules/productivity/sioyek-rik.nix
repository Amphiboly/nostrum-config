# home/modules/productivity/sioyek-rik.nix
#
# Preferences. Enablement lives in sioyek.nix; making it the PDF default is
# in desktop-integration/xdg.nix.
#
# Theme: Noctalia's community "sioyek" template (assets/rik/noctalia.toml)
# renders ~/.config/sioyek/themes/noctalia.config, once ~/.config/sioyek
# exists (its requires_path). Its hook then converts the hex colours to
# sioyek's 0-1 RGB and, unless prefs_user.config already sources that
# file, appends a `source` line to it. Home Manager makes prefs_user.config
# a read-only store link, so the append would fail; the line is written
# here instead, and the hook's grep finds it and leaves the file alone.
# The hook doesn't signal running instances; if a theme change doesn't
# show, restart sioyek.
{config, ...}: {
  programs.sioyek.config = {
    source = "${config.xdg.configHome}/sioyek/themes/noctalia.config";
  };
}
