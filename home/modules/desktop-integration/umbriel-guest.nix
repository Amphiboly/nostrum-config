# home/modules/desktop-integration/umbriel-guest.nix
#
# guest's Umbriel config, declared in Nix since 2026-12-08 through the
# upstream flake's homeModules.default (programs.umbriel.settings ->
# ~/.config/umbriel/config.toml), like rik's in umbriel-rik.nix. It began
# as an older copy of rik's config and has its own changes (no
# multi-monitor binds, Mod+Equal/Minus resize, layout-scroll binds, lid
# events); edit it here. Until then it was assets/guest/umbriel.toml;
# upstream's examples/config.toml (./example-diff.sh umbriel --user
# guest) lists the other options.
#
# Kept separate from rik's on purpose: guest applies it with the
# standalone homeConfigurations.guest, without a system rebuild.
# `umbriel` itself comes from the system profile, hence package = null.
{
  lib,
  inputs,
  ...
}: let
  # Bind with key repeat off.
  once = action: {
    inherit action;
    repeat = false;
  };
  # Media, volume and brightness keys: through the Noctalia shell so its
  # OSDs show, and safe while the session is locked.
  shell = cmd: {
    action = "spawn noctalia msg ${cmd}";
    allow_when_locked = true;
  };
  # Workspace binds by position on the current output. Since Umbriel 1.0 a
  # bare number is a workspace *name*; positions need --index. Mod+N
  # switches, Mod+Shift+N moves the focused window there.
  workspaceBinds = lib.listToAttrs (lib.concatMap (n: [
    (lib.nameValuePair "Mod+${n}" "workspace-switch --index ${n}")
    (lib.nameValuePair "Mod+Shift+${n}" "window-move-to-workspace --index ${n}")
  ]) (map toString (lib.range 1 9)));
in {
  imports = [inputs.umbriel.homeModules.default];

  programs.umbriel = {
    enable = true;
    package = null;

    settings = {
      # Take the laptop panel off the desktop while the lid is closed.
      # Space-separated arguments since umbriel 55655e4 (2026-10-29); the
      # old output-disable:eDP-1 form no longer runs.
      events = {
        lid_close = "umbriel msg output-disable eDP-1";
        lid_open = "umbriel msg output-enable eDP-1";
      };

      # Smaller blur radius than the built-in default.
      appearance.blur.radius = 3;

      # Background shown if the lock screen takes too long to appear.
      colors.backdrop = "#000000FF";

      input = {
        keyboard = {
          numlock_toggle = true; # NumLock on when a keyboard connects
          options = "compose:ralt"; # RAlt as compose
        };
        touchpad = {
          natural_scroll = true;
          disable_while_typing = true;
        };
        # Focus follows the pointer across tiled, floating, and pinned
        # windows. "off", "sloppy", or "always" (always also refocuses
        # after layout and workspace changes); was `true` before Umbriel
        # made it an enum, which "sloppy" matches (as in rik's config).
        focus.follows_mouse = "sloppy";
      };

      # Defining this table replaces the built-in bind set, so every bind
      # that should stay available is listed here.
      # https://docs.noctalia.dev/umbriel/keybinds/ and .../actions/
      keybinds =
        {
          # Applications and session
          "Mod+Return" = once "spawn kitty";
          "Mod" = "spawn noctalia msg panel-toggle launcher";
          "Mod+Q" = once "window-close";
          "Mod+Escape" = "session-quit";
          "Mod+Shift+Escape" = once "shortcuts-inhibit-toggle" // {allow_when_inhibited = true;};

          # https://docs.noctalia.dev/noctalia/compositor-settings/umbriel
          "XF86AudioRaiseVolume" = shell "volume-up";
          "XF86AudioLowerVolume" = shell "volume-down";
          "XF86AudioMute" = shell "volume-mute" // {repeat = false;};
          "XF86AudioPlay" = shell "media toggle" // {repeat = false;};
          "XF86AudioNext" = shell "media next";
          "XF86AudioPrev" = shell "media previous";
          "XF86MonBrightnessUp" = shell "brightness-up";
          "XF86MonBrightnessDown" = shell "brightness-down";

          # Focus and movement
          "Mod+Left" = "window-focus-left";
          "Mod+Down" = "window-focus-down";
          "Mod+Up" = "window-focus-up";
          "Mod+Right" = "window-focus-right";
          "Mod+H" = "window-focus-left";
          "Mod+J" = "window-focus-down";
          "Mod+K" = "window-focus-up";
          "Mod+L" = "window-focus-right";
          "Mod+F1" = "window-focus-next";
          "Mod+Shift+Left" = "column-move-left";
          "Mod+Shift+Down" = "window-move-down";
          "Mod+Shift+Up" = "window-move-up";
          "Mod+Shift+Right" = "column-move-right";
          "Mod+C" = "column-center";
          "Mod+Shift+C" = "window-center";

          # Window state and layout
          "Mod+T" = once "window-toggle-floating";
          "Mod+Shift+T" = once "window-focus-switch-floating";
          "Mod+P" = once "window-toggle-pinned";
          "Mod+M" = once "window-toggle-maximize-to-edges";
          "Mod+F" = once "window-toggle-fullscreen";
          "Mod+Ctrl+F" = once "window-toggle-maximize";
          "Mod+R" = "window-cycle-primary-extent";
          "Mod+Shift+R" = "window-cycle-secondary-extent";
          "Mod+Comma" = "window-consume-left";
          "Mod+Period" = "window-consume-right";
          "Mod+Ctrl+Comma" = "window-consume-from-left";
          "Mod+Ctrl+Period" = "window-consume-from-right";
          "Mod+W" = once "column-toggle-tabbed";
          "Mod+Alt+Right" = "column-focus-tab-next";
          "Mod+Alt+Left" = "column-focus-tab-previous";
          "Mod+WheelUp" = "window-focus-left";
          "Mod+WheelDown" = "window-focus-right";
          "Mod+O" = once "overview-toggle";
          # Equal, not Plus: on a US layout + needs Shift, so Mod+Plus can
          # never fire. Mod+Shift+Plus works because Shift is already held.
          "Mod+Equal" = "window-modify-width-left 0.1";
          "Mod+Minus" = "window-modify-width-left -0.1";
          "Mod+Shift+Plus" = "window-modify-height-up 0.1";
          "Mod+Shift+Minus" = "window-modify-height-up -0.1";
          # Pan the strip, the only way to see the middle of a column wider
          # than the output (focus from a neighbour shows only its near edge).
          "Mod+Ctrl+Left" = "layout-scroll-left";
          "Mod+Ctrl+Right" = "layout-scroll-right";

          # Workspaces. Mod+1 also while shortcuts are inhibited (an RDP
          # session in sdl-freerdp), so there is always a way back; the rest
          # of Mod+N / Mod+Shift+N come from workspaceBinds, merged in below.
          "Mod+1" = {
            action = "workspace-switch --index 1";
            allow_when_inhibited = true;
          };
          "Mod+Page_Up" = "workspace-previous";
          "Mod+Page_Down" = "workspace-next";
          "Mod+Shift+Page_Up" = "window-move-to-workspace-previous";
          "Mod+Shift+Page_Down" = "window-move-to-workspace-next";

          # Scratchpad
          "Mod+Shift+Space" = once "window-move-to-scratchpad";
          "Mod+Space" = "scratchpad-toggle";
          "Mod+Ctrl+Space" = once "window-restore-from-scratchpad";
          "Mod+Tab" = "scratchpad-focus-next";
        }
        # The explicit binds above win (Mod+1).
        // lib.removeAttrs workspaceBinds ["Mod+1"];

      layout = {
        # 1.0 and 2.0 for wide scrolling columns (Umbriel #569). Up to 4.0
        # is allowed; 2.0 spans two viewports plus the gap. Other layouts
        # skip presets above 1.0.
        extent_presets = [0.333 0.5 0.667 1.0 2.0];
        # New scrolling windows start at half the output width; without
        # this, each application chooses its starting width.
        scrolling.default_extent_fraction = 0.5;
      };

      # Rules combine in order, later values overriding earlier ones.
      # https://docs.noctalia.dev/umbriel/window-rules/
      window_rule = [
        # Blur windows over the cached wallpaper blur. Kept optimized, here
        # and in both layer rules: the non-optimized path re-blurs
        # everything behind each window on every frame, and on the 15-ch's
        # 4K panel (UHD 620, scale 1.75) that made the cursor lag badly,
        # since the cursor moves with frame commits (2026-10-15).
        {
          blur = true;
          blur_optimized = true;
        }
        {
          match.app_id = "^dev.noctalia.Noctalia$";
          default_floating = true;
          default_floating_size_px = {
            width = 1020;
            height = 900;
          };
        }
        {
          match.app_id = "^dev.noctalia.UmbrielSharePicker$";
          default_floating = true;
          default_floating_size_px = {
            width = 800;
            height = 600;
          };
        }
        {
          match.title = "^(Picture-in-Picture|Picture in picture)$";
          default_floating = true;
          default_maximize = false;
          default_position = {
            x = 20;
            y = 20;
            anchor = "bottom_right";
          };
        }
        {
          match.title = "^notificationtoasts_.+_desktop";
          default_position = {
            x = 0;
            y = 0;
            anchor = "bottom_right";
          };
          default_focused = false;
          default_pinned = true;
        }
        # RDP sessions (sdl-freerdp) open maximized to the edges, with no
        # gaps or borders, below the bar; dynamic resolution resizes the
        # remote desktop to fit. FreeRDP's Ctrl+Alt+Return then toggles
        # real fullscreen over the bar. default_fullscreen has no effect on
        # this window: https://github.com/noctalia-dev/umbriel/issues/422
        {
          match.app_id = "^com[.]freerdp[.]client[.]sdl3$";
          default_maximize_to_edges = true;
        }
        # Scratchpad windows get their own border colors.
        {
          match.is_scratchpad = true;
          border_color_focused = "#E5C07BFF";
          border_color_unfocused = "#5C4A2AFF";
        }
        # Leave an application that draws its own corners and shadow
        # undecorated.
        {
          match.app_id = "^org[.]gnome[.]TextEditor$";
          border_width = 0;
          corner_radius = 0;
          shadow = false;
        }
      ];

      # https://docs.noctalia.dev/umbriel/layer-rules/
      layer_rule = [
        {
          match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^\"]*)$";
          blur = true;
          blur_ignore_alpha = 0.5;
          blur_popups = true;
          blur_optimized = true;
        }
        # Upstream's sample sets blur_optimized = false here so panels, the
        # dock, notifications and OSDs blur the live windows behind them.
        # Kept optimized for the cursor-lag reason under window_rule. This
        # repeats the rule above; it stays so a merge from upstream's
        # sample doesn't quietly bring back false.
        {
          match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd)$";
          blur_optimized = true;
        }
      ];

      hot_corners = {
        # Overview after a short delay.
        top_left = {
          enabled = true;
          delay_ms = 500;
          action = "overview-open";
        };
        # Keybind cheatsheet.
        top_right = {
          enabled = true;
          delay_ms = 500;
          action = "cheatsheet-toggle";
        };
      };
    };
  };
}
