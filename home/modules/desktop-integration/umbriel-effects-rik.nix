# home/modules/desktop-integration/umbriel-effects-rik.nix
#
# rik's Umbriel shader effects, added 2026-12-08: a few to play with, one
# active per slot. Adds to programs.umbriel.settings (umbriel-rik.nix);
# the module system merges the two, and include.files ends up in the
# generated config.toml.
#
# Each effect.toml names its shader relative to itself, so it is included
# straight from the store and nothing is copied into ~/.config. Bundled
# effects come from the umbriel package's share/umbriel/effects, the
# community ones from the community-umbriel-shaders input (flake = false).
#
# Loaded presets cost nothing until selected. Umbriel allows one preset
# per animation slot (pools only work for border/window/screen/cursor),
# so open/close has three candidates and one is active. To try another
# without a rebuild (in memory only, gone at the next login):
#   umbriel config set animation.windows_in.effect "'reveal'"
#   umbriel config set animation.windows_out.effect "'reveal'"
# To change the default, edit openClose below and switch.
{
  pkgs,
  inputs,
  ...
}: let
  bundled = "${inputs.umbriel.packages.${pkgs.stdenv.hostPlatform.system}.default}/share/umbriel/effects";
  community = inputs.community-umbriel-shaders;

  # "reveal" (bundled), "wobbly-lifecycle" or "sky-manipulation"
  # (community; the latter is publish = false upstream, i.e. not in their
  # catalogue yet).
  openClose = "wobbly-lifecycle";

  # Durations and curves from each community effect's config.toml; the
  # bundled reveal has none, so it gets Umbriel's defaults.
  timings = {
    wobbly-lifecycle = {
      "in" = {
        duration_ms = 620;
        curve = "linear";
      };
      out = {
        duration_ms = 460;
        curve = "linear";
      };
    };
    sky-manipulation = {
      "in" = {
        duration_ms = 550;
        curve = "easeout";
      };
      out = {
        duration_ms = 450;
        curve = "ease";
      };
    };
    reveal = {
      "in" = {};
      out = {};
    };
  };
  timing = timings.${openClose};
in {
  programs.umbriel.settings = {
    include.files = [
      "${bundled}/animation/reveal/effect.toml" # open/close: wipe from the left
      "${bundled}/animation/squash/effect.toml" # move/resize: squash and settle
      "${bundled}/animation/workspace_wipe/effect.toml" # workspace switch: hard wipe
      "${community}/cursor/shake-locator/effect.toml" # rings when the mouse is shaken
      "${community}/animation/sky-manipulation/effect.toml" # open/close: space fold
      "${community}/animation/wobbly-lifecycle/effect.toml" # open/close: elastic sheet
    ];

    effects.cursor = "cursor.shake-locator";

    animation = {
      windows_in = {effect = openClose;} // timing."in";
      windows_out = {effect = openClose;} // timing.out;
      windows_move.effect = "squash";
      workspaces = {
        style = "reveal";
        effect = "workspace_wipe";
      };
    };
  };
}
