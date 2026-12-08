# home/modules/chat/claude-desktop.nix
#
# Claude Desktop (Chat, Cowork, Claude Code Desktop), trial from
# 2026-12-08. Packaged by tomsch/claude-desktop-nix (flake input
# `claude-desktop`), which repackages Anthropic's Linux beta .deb and
# tracks the apt repo every 6 hours. The Linux beta has no Computer Use
# and no dictation.
#
# The wrapper forces native Wayland (--ozone-platform=wayland) and
# --no-sandbox (Chromium's SUID sandbox can't run from the store). The
# desktop entry registers the claude:// scheme, which carries the
# browser login back into the app; window app_id is com.anthropic.Claude.
#
# Login, settings and MCP config live in ~/.config/Claude, written by
# the app, so nothing declarative here. Generic, no identity: each user
# signs in with their own account.
{
  pkgs,
  inputs,
  ...
}: {
  home.packages = [
    inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}
