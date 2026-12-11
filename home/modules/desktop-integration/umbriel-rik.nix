# home/modules/desktop-integration/umbriel-rik.nix
#
# rik's Umbriel config, declared in Nix since 2026-12-08 through the
# upstream flake's homeModules.default: programs.umbriel.settings is
# turned into ~/.config/umbriel/config.toml (a read-only store link).
# Until then it was assets/rik/umbriel.toml, a copy of upstream's
# examples/config.toml with rik's changes; that file's commented-out
# examples were not carried over. Upstream's examples/config.toml (see
# ./example-diff.sh umbriel) is the catalogue of options. Shader effects
# are in umbriel-effects-rik.nix, which adds to the same settings.
# guest's config is separate (umbriel-guest.nix).
#
# The generated file sorts keys within a table; lists (window_rule,
# layer_rule, include files) keep the order written here, which is the
# order Umbriel applies them in. To check the result:
#   umbriel config validate
# (on the live file; the noctalia.toml include is the real one there).
#
# umbriel-outputs-reset backs the Mod+Shift+O bind. After the idle blank
# (both screens off, then on) Umbriel wakes eDP-1 but fails to bring an
# external monitor back ("Swapchain for output 'DP-2' failed test"); the
# same happens on hotplug while eDP-1 is lit. A plain dpms-on keeps
# failing, while disabling and re-enabling the output relights it (tested
# 2026-10-27 on the LG ultrawide, HDMI). Upstream: noctalia-dev/umbriel#218.
# The connector name moves between DP-1 and DP-2, so every output except
# the panel is cycled. `umbriel` itself comes from the system profile
# (modules/nixos/desktop/umbriel.nix), hence package = null below.
{
  lib,
  pkgs,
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
  # bare number is a workspace *name* ("workspace-switch 3" fails with
  # "unknown workspace: 3" unless one is named 3); positions need --index.
  # Mod+N switches, Mod+Shift+N moves the focused window there.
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
      # noctalia.toml is rendered by Noctalia's built-in umbriel template
      # (borders, insert hint, overview, tab bar) from the shell palette.
      # Its hook would add this include itself, but config.toml is a
      # read-only store link. Relative to ~/.config/umbriel.
      include.optional.files = ["noctalia.toml"];

      output = {
        # nostrum's 2880x1800 panel is as wide as datum's 3840x2160 (34 cm),
        # with three quarters of its pixels across: 4/3 here matches datum's
        # 1.75 in physical size (1.75 * 2880 / 3840 = 1.31) and gives a whole
        # 2160x1350 logical. 1.75 came over from datum-config (2026-12-10).
        eDP-1 = {
          scale = 4.0 / 3;
          position = [0 0];
        };
        # The LG ultrawide, by its config name (`umbriel outputs`), since
        # its connector moves between DP-1 and DP-2. Pinned to the right of
        # the panel (2880 / (4/3) = 2160 logical px): a disable/enable cycle
        # (umbriel-outputs-reset, Mod+Shift+O) otherwise re-places it at
        # 0,0 on top of eDP-1.
        "LG Electronics LG ULTRAWIDE 0x00022572".position = [2160 0];
      };

      # Smaller blur radius than the built-in default.
      appearance.blur.radius = 3;

      input = {
        keyboard = {
          # NumLock on for the first physical keyboard; later devices
          # inherit the current locks.
          numlock_toggle = true;
          options = "compose:ralt"; # RAlt as compose
        };
        touchpad = {
          natural_scroll = true;
          disable_while_typing = true;
        };
        # Focus follows the pointer across tiled, floating, and pinned
        # windows. "off", "sloppy", or "always" (always also refocuses
        # after layout and workspace changes).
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
          # allow_when_inhibited keeps Mod+Q and Mod+1 working while
          # shortcuts are passed through to the focused window. sdl-freerdp
          # runs as a native Wayland client (SDL_VIDEO_DRIVER, set in its
          # wrapper in sdl-freerdp.nix) and asks for passthrough itself, so
          # Ctrl+Shift+Space reaches 1Password in an RDP session without a
          # toggle. Mod+Shift+Escape switches passthrough off there, or
          # forces it on for windows that can't ask (Xwayland clients).
          "Mod+Q" = once "window-close" // {allow_when_inhibited = true;};
          "Mod+Escape" = "session-quit";
          "Mod+Shift+Escape" = once "shortcuts-inhibit-toggle" // {allow_when_inhibited = true;};
          # 1Password Quick Access. As a native Wayland client
          # (NIXOS_OZONE_WL) 1Password can't grab its own global shortcut,
          # so the compositor owns the key and asks the running app to open
          # the panel.
          "Ctrl+Shift+Space" = once "spawn 1password --quick-access";

          # https://docs.noctalia.dev/noctalia/compositor-settings/umbriel
          "XF86AudioRaiseVolume" = shell "volume-up";
          "XF86AudioLowerVolume" = shell "volume-down";
          "XF86AudioMute" = shell "volume-mute" // {repeat = false;};
          "XF86AudioPlay" = shell "media toggle" // {repeat = false;};
          "XF86AudioNext" = shell "media next";
          "XF86AudioPrev" = shell "media previous";
          "XF86MonBrightnessUp" = shell "brightness-up";
          "XF86MonBrightnessDown" = shell "brightness-down";

          # Focus and movement. The -or-output variants carry focus onto the
          # neighbouring monitor at the layout's edge; with one output they
          # act as plain window-focus-*.
          "Mod+Left" = "window-focus-or-output-left";
          "Mod+Down" = "window-focus-or-output-down";
          "Mod+Up" = "window-focus-or-output-up";
          "Mod+Right" = "window-focus-or-output-right";
          "Mod+H" = "window-focus-or-output-left";
          "Mod+J" = "window-focus-or-output-down";
          "Mod+K" = "window-focus-or-output-up";
          "Mod+L" = "window-focus-or-output-right";
          "Mod+F1" = "window-focus-next";
          "Mod+Shift+Left" = "column-move-left";
          "Mod+Shift+Down" = "window-move-down";
          "Mod+Shift+Up" = "window-move-up";
          "Mod+Shift+Right" = "column-move-right";

          # Multi-monitor. Mod+Grave cycles focus through outputs and wraps,
          # so it reaches the laptop panel even when focus is stranded on an
          # external monitor that has been switched off.
          "Mod+Grave" = "output-focus-next";
          "Mod+Shift+Grave" = "window-move-to-output-next";
          "Mod+Ctrl+Shift+Left" = "column-move-to-output-left";
          "Mod+Ctrl+Shift+Right" = "column-move-to-output-right";
          # Relight an external monitor that stayed dark after the idle blank
          # or a hotplug (script and reason in the header).
          "Mod+Shift+O" = once "spawn umbriel-outputs-reset";

          "Mod+C" = "column-center";
          "Mod+Shift+C" = "window-center";

          # Window state and layout
          "Mod+T" = once "window-toggle-floating";
          "Mod+Shift+T" = once "window-focus-switch-floating";
          "Mod+P" = once "window-toggle-pinned";
          "Mod+M" = once "window-toggle-maximize-to-edges";
          "Mod+F" = once "window-toggle-fullscreen";
          "Mod+Ctrl+F" = once "window-toggle-maximize";
          "Mod+Alt+F" = once "window-toggle-windowed-fullscreen";
          "Mod+R" = "window-cycle-primary-extent";
          "Mod+Shift+R" = "window-cycle-primary-extent-back";
          "Mod+Minus" = "window-modify-primary-extent -0.02";
          "Mod+Equal" = "window-modify-primary-extent +0.02";
          "Mod+Ctrl+Minus" = "window-modify-secondary-extent -0.02";
          "Mod+Ctrl+Equal" = "window-modify-secondary-extent +0.02";
          "Mod+Comma" = "window-consume-left";
          "Mod+Period" = "window-consume-right";
          "Mod+Ctrl+Comma" = "window-consume-from-left";
          "Mod+Ctrl+Period" = "window-consume-from-right";
          "Mod+W" = once "column-toggle-tabbed";
          "Mod+Alt+Right" = "column-focus-tab-next";
          "Mod+Alt+Left" = "column-focus-tab-previous";
          "Mod+WheelUp" = "window-focus-left";
          "Mod+WheelDown" = "window-focus-right";
          # Magnify the output under the pointer, following it.
          "Mod+Ctrl+WheelUp" = "zoom-in";
          "Mod+Ctrl+WheelDown" = "zoom-out";
          "Mod+O" = once "overview-toggle";
          # Noctalia's window switcher. `hold` makes a quick tap flip to the
          # previous window; holding Alt keeps the overlay open, with Tab and
          # Shift+Tab cycling. Style (carousel/compact) is
          # [shell.window_switcher] in assets/rik/noctalia.toml.
          "Alt+Tab" = once "spawn noctalia msg window-switcher hold";

          # Workspaces. Move the whole workspace, keeping its name, layout,
          # and windows.
          "Mod+Ctrl+Page_Down" = "workspace-move-to-output-next";
          "Mod+Ctrl+Page_Up" = "workspace-move-to-output-previous";
          # Swap the active workspace's windows with workspace 3, keeping
          # their layout. Names stay in place.
          "Mod+Ctrl+3" = "workspace-swap --index 3";
          # Mod+1 also while shortcuts are inhibited (RDP), so there is
          # always a way back; the rest of Mod+N / Mod+Shift+N come from
          # workspaceBinds, merged in below.
          "Mod+1" = {
            action = "workspace-switch --index 1";
            allow_when_inhibited = true;
          };
          "Mod+Page_Up" = "workspace-previous";
          "Mod+Page_Down" = "workspace-next";
          "Mod+Shift+Page_Up" = "window-move-to-workspace-previous";
          "Mod+Shift+Page_Down" = "window-move-to-workspace-next";
          "Mod+F2" = "workspace-set-layout toggle";

          # Scratchpad
          "Mod+Shift+Space" = once "window-move-to-scratchpad";
          "Mod+Space" = "scratchpad-toggle";
          "Mod+Ctrl+Space" = once "window-restore-from-scratchpad";
          "Mod+Tab" = "scratchpad-focus-next";
        }
        # The explicit binds above win (Mod+1's allow_when_inhibited).
        // lib.removeAttrs workspaceBinds ["Mod+1"];

      layout = {
        # 1.0 and 2.0 for wide scrolling columns (Umbriel #569, from rik's
        # request). Up to 4.0 is allowed; 2.0 spans two viewports plus the
        # gap. Other layouts skip presets above 1.0.
        extent_presets = [0.333 0.5 0.667 1.0 2.0];
        # An empty table in the old file, kept so nothing changes.
        stacking = {};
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
          match.app_id = "^dev.noctalia.UmbrielShortcuts$";
          default_floating = true;
          default_floating_size_px = {
            width = 940;
            height = 640;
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
        # 1Password's SSH-agent approval panel (git push, ssh) can open
        # behind other windows, and an unanswered prompt fails the push
        # with "Permission denied (publickey)". Pin it above everything,
        # focused and centred. The title is matched exactly: the main
        # window is "<vault> — All Items — 1Password", or "Lock Screen —
        # 1Password" when locked; only the panel is a bare "1Password"
        # (2026-11-08).
        # Known leak (2026-11-21): the main window also opens as a bare
        # "1Password" (Electron sets the vault title once the page loads),
        # so it matches at open and gets pinned and centred too. umbriel
        # applies default_* once and never takes them back, and pinning has
        # no setting that updates while the window is open, so the later
        # title change doesn't undo it. The panel names no parent, so
        # match.is_dialog can't tell the two apart either. Accepted: Mod+P
        # unpins the main window (Mod+T to tile it).
        {
          match = {
            app_id = "^com[.]onepassword[.]OnePassword$";
            title = "^1Password$";
          };
          default_pinned = true;
          default_focused = true;
          default_position = {
            x = 0;
            y = 0;
            anchor = "center";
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
          default_workspace = 2;
        }
        # Title bars only when the window's workspace uses the stacking
        # layout.
        {
          match.layout = "stacking";
          title_bar = "on";
        }
        # Size new kitty windows when in a stacking layout. No
        # match.layout here: opening rules (default_*) are evaluated before
        # the window has a workspace, and a window without one never
        # matches a layout selector (docs/user/window-rules.md). Stacking
        # opens windows floating, so the size takes effect there; in tiled
        # layouts kitty still tiles, and the size is only remembered for
        # the first time it is floated.
        {
          match.app_id = "^kitty$";
          default_floating_size_px = {
            width = 860;
            height = 840;
          };
        }
        # Zen opens as a 2/3-width scrolling column.
        {
          match.app_id = "^zen-beta$";
          default_scrolling_extent = 0.667;
        }
        # Claude Desktop (home/modules/chat/claude-desktop.nix, on trial
        # from 2026-12-08) opens as a 2/3-width scrolling column.
        {
          match.app_id = "^com[.]anthropic[.]Claude$";
          default_scrolling_extent = 0.667;
        }
        # Scratchpad windows get their own border colors.
        {
          match.is_scratchpad = true;
          border_color_focused = "#E5C07BFF";
          border_color_unfocused = "#5C4A2AFF";
          border_width = 4;
        }
      ];

      # https://docs.noctalia.dev/umbriel/layer-rules/
      layer_rule = [
        {
          match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^\"]*)$";
          blur = true;
          blur_ignore_alpha = 0.4;
          blur_popups = true;
          blur_optimized = true;
        }
        # Panels, the dock, notifications and OSDs open over windows, so
        # they blur the live content behind them. The bar and desktop
        # widgets sit on the wallpaper and keep the cached wallpaper blur.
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
        bottom_left = {
          enabled = true;
          delay_ms = 500;
          action = "cheatsheet-toggle";
        };
      };
    };
  };

  home.packages = [
    (pkgs.writeShellApplication {
      name = "umbriel-outputs-reset";
      runtimeInputs = [pkgs.gawk pkgs.coreutils];
      text = ''
        for out in $(umbriel outputs | awk '/^[^ \t]/ && $1 !~ /^eDP-/ {print $1}'); do
          umbriel msg output-disable "$out"
          sleep 1
          umbriel msg output-enable "$out"
        done
      '';
    })
  ];
}
