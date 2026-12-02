# home/modules/chat/zoom.nix
#
# Zoom (zoom-us, unfree; allowUnfree is set for both the NixOS and the
# standalone Home Manager pkgs). Tried in a nix-shell on 2026-12-01 with
# no issues before it was added here.
#
# Settings live in ~/.config/zoomus.conf, ~/.config/zoom.conf,
# ~/.config/zoom/ and ~/.zoom, written by the app itself (the nix-shell
# run already created them), so there's nothing declarative to put here.
{pkgs, ...}: {
  home.packages = [pkgs.zoom-us];
}
