# modules/nixos/desktop/noctalia-greeter.nix
#
# The login screen: noctalia-greeter (github:noctalia-dev/noctalia-greeter),
# a greetd greeter with its own small wlroots compositor, styled like
# Noctalia. It replaced cosmic-greeter on 2026-11-03 (cosmic-greeter.nix
# is in tag last-cosmic and the commit after). Package and module
# come from nixpkgs (services.displayManager.noctalia-greeter), not the
# upstream flake: same version, and cache.nixos.org has it.
#
# Fingerprint auth needs nothing here beyond fingerprint.nix. greetd runs
# the PAM conversation and its stack is `substack login`, where pam_fprintd
# sits ahead of pam_unix; the greeter only relays PAM's prompts. What it
# does need is allow_empty_password: by default it ignores Enter on an
# empty field, and it only starts PAM (greetd create_session) on a submit.
# With it on, Enter on an empty field starts PAM and a touch logs in; typing
# the password and pressing Enter works as usual. (Written for Gaze on
# datum; how pam_fprintd's prompts look in this greeter is to be checked
# after install, nostrum conversion-plan.md phase 5.)
# request_timeout (how long the greeter waits for each greetd reply) stays
# at its default of 60 s.
#
# Appearance comes from Noctalia: Settings -> Security -> Noctalia Greeter
# -> Sync copies the wallpaper, palette, font and monitor layout into
# /var/lib/noctalia-greeter/sync.toml (Auto-Sync redoes it on changes).
# The helper runs as root through polkit; passwordlessSyncUsers lets rik
# run that appearance-only operation without a password prompt. Values
# set in `settings` below (greeter.toml) win over synced ones, so keep
# appearance out of it.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.services.displayManager.noctalia-greeter;
in {
  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordlessSyncUsers = ["rik"];
    settings = {
      auth.allow_empty_password = true;
      # The greeter doesn't remember the last user; without a default it
      # opens the picker, alphabetical, so on guest. guest is still in the
      # list.
      user.default = "rik";
    };
  };

  # The greeter finds sessions in /run/current-system/sw/share/
  # wayland-sessions and $XDG_DATA_DIRS. On NixOS neither has them: the
  # session files (umbriel.desktop) are only in
  # services.displayManager.sessionData.desktops. The nixpkgs module
  # doesn't pass that (NixOS/nixpkgs#582861); upstream's flake module does,
  # the same way as here. A plain assignment beats the module's mkDefault.
  services.greetd.settings.default_session.command =
    "${lib.getExe' pkgs.coreutils "env"} "
    + "XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share "
    + "${lib.getExe' cfg.package "noctalia-greeter-session"}";
}
