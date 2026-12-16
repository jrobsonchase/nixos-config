{ inputs, ... }:
{
  flake.homeModules.umbriel =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.programs.umbriel;
      system = pkgs.stdenv.hostPlatform.system;

      # The same file the package installs as share/umbriel/config.toml.
      # Read it from the flake source so evaluation needs no build.
      upstream = lib.importTOML "${inputs.umbriel}/examples/config.toml";

      # Upstream binds to drop. An override can only change a bind, so these
      # come out of the upstream data before the merge.
      removedKeybinds = [
        # The launcher moves from a lone Mod tap to Mod+D, as in sway.
        "Mod"
      ];
      defaults = upstream // {
        keybinds = removeAttrs upstream.keybinds removedKeybinds;
      };

      # Windows opened during a Sunshine stream go to the virtual output the
      # session script creates. When it does not exist, Umbriel ignores
      # default_output and opens the window as usual.
      windowRules = defaults.window_rule ++ [
        {
          match.app_id = "^steam$";
          match.title = "[Bb]ig [Pp]icture";
          default_output = "sunshine";
          default_fullscreen = true;
        }
        {
          match.app_id = "^steam_app_";
          default_output = "sunshine";
        }
      ];
    in
    {
      # The upstream module adds programs.umbriel.{enable,package,settings}.
      # The session itself (umbriel.desktop, systemd units) comes from the
      # upstream NixOS module in common-desktop.
      imports = [ inputs.umbriel.homeModules.default ];

      config = lib.mkIf cfg.enable {
        # Start from the upstream starting config as data, then change it.
        programs.umbriel.settings = lib.recursiveUpdate defaults {
          general.autostart = lib.optional config.noctalia.enable "noctalia";
          keybinds = {
            "Mod+Return" = {
              action = "spawn ${lib.getExe pkgs.alacritty}";
              repeat = false;
            };

            "Mod+E" = "layout-toggle-split";

            "Mod+Shift+P" = {
              action = "window-toggle-pinned";
              repeat = false;
            };

            "Mod+P" = {
              action = "spawn ${lib.getExe pkgs.noctalia} msg screenshot-region";
              repeat = false;
            };

            # Mod+Shift+HJKL in addition to the default Mod+Shift+arrows.
            "Mod+Shift+H" = "window-move-or-output-left";
            "Mod+Shift+J" = "window-move-down";
            "Mod+Shift+K" = "window-move-up";
            "Mod+Shift+L" = "window-move-or-output-right";

            "Mod+MouseMiddle" = "layout-scroll-drag";

            # Cycle through all windows, floating ones included. Directional
            # focus skips floating windows in the scrolling layout. This
            # replaces the default Mod+Tab (scratchpad-focus-next).
            "Mod+Tab" = "window-focus-next";
            "Mod+Shift+Tab" = "window-focus-previous";

            # Session keys as in sway: Mod+Escape locks and Mod+Shift+Escape
            # quits. The shortcut inhibitor toggle moves from Mod+Shift+Escape
            # to Mod+Ctrl+Escape, so apps that grab the keyboard can still be
            # escaped.
            "Mod+Escape" = "spawn ${pkgs.systemd}/bin/loginctl lock-session";
            "Mod+Shift+Escape" = "session-quit";
            "Mod+Ctrl+Escape" = {
              action = "shortcuts-inhibit-toggle";
              allow_when_inhibited = true;
              repeat = false;
            };
          }
          # The Noctalia launcher, control-center, and notification keys from sway.
          // lib.optionalAttrs config.noctalia.enable {
            "Mod+D" = "spawn noctalia msg panel-toggle launcher";
            "Mod+C" = "spawn noctalia msg panel-toggle control-center notifications";
            "Mod+Grave" = "spawn noctalia msg panel-toggle control-center";
            "Mod+Shift+Grave" = "spawn noctalia msg notification-clear-active";
          }
          // lib.pipe (lib.range 0 9) [
            (map (n: [
              {
                name = "Mod+${toString n}";
                value = "workspace-switch ${toString n} --create";
              }
              {
                name = "Mod+Shift+${toString n}";
                value = "window-move-to-workspace ${toString n} --create";
              }
            ]))
            lib.flatten
            builtins.listToAttrs
          ];
          window_rule = windowRules;

          # XWayland games pick their fullscreen size from the X11 primary
          # output. Point it at the stream's virtual output so games not using
          # Wine's Wayland driver do not size themselves for a physical monitor.
          general.xwayland_primary_output = "sunshine";

          # The Sunshine session script fills this in while a stream is active
          # so Steam's main window does not steal focus back to a physical
          # monitor when Big Picture closes.
          include.optional.files = [ "~/.config/umbriel/sunshine.toml" ];

          input.focus.follows_mouse = "sloppy";
          # The same scroll direction as the sway touchpad.
          input.touchpad.natural_scroll = true;
          # The same layout as the sway outputs. Positions are logical.
          output = {
            "DP-3" = {
              scale = 1.0;
              position = [
                0
                0
              ];
              workspaces = "global";
            };
            "eDP-1" = {
              scale = 1.25;
              position = [
                3840
                588
              ];
              workspaces = "global";
            };
          };
          workspaces = {
            back_and_forth = true;
            cross_output_switch = "pull";
          };
          layout = {
            mode = "dwindle";
            extent_presets = [
              0.382
              0.5
              0.618
              1.0
            ];
            scrolling = {
              default_extent_fraction = 0.5;
            };
          };
        };

        # Home Manager points xdg-desktop-portal at the user profile, so the
        # Umbriel portal and its per-desktop preferences must be listed here
        # too, or the "common" wlr;gtk default from the sway module wins.
        xdg.portal = {
          enable = true;
          extraPortals = [
            inputs.umbriel.packages.${system}.xdg-desktop-portal-umbriel
            pkgs.xdg-desktop-portal-gtk
          ];
          config.umbriel.default = [
            "umbriel"
            "gtk"
          ];
        };

        home.sessionVariables = {
          PROTON_USE_WAYLAND = "1";
          WAYLANDDRV_PRIMARY_MONITOR = "sunshine";
        };
      };
    };
}
