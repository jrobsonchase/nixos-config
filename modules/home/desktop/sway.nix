{ self, ... }:
{
  flake.homeModules.sway =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      mod = "Mod4";
      ifSway = lib.mkIf config.wayland.windowManager.sway.enable;
      noctalia = "${pkgs.noctalia}/bin/noctalia";
      noctaliaKeys = lib.optionalAttrs config.noctalia.enable {
        "${mod}+d" = "exec ${noctalia} msg panel-toggle launcher";
        "${mod}+c" = "exec ${noctalia} msg panel-toggle control-center notifications";
        "${mod}+comma" = "exec ${noctalia} msg settings-toggle";

        "XF86AudioRaiseVolume" = "exec ${noctalia} msg volume-up";
        "XF86AudioLowerVolume" = "exec ${noctalia} msg volume-down";
        "XF86AudioMute" = "exec ${noctalia} msg volume-mute";
        "XF86MonBrightnessUp" = "exec ${noctalia} msg brightness-up";
        "XF86MonBrightnessDown" = "exec ${noctalia} msg brightness-down";

        "${mod}+grave" = "exec ${noctalia} msg panel-toggle control-center";
        "${mod}+Shift+grave" = "exec ${noctalia} msg notification-clear-active";
        "${mod}+Control+space" = "exec ${noctalia} msg notification-dnd-toggle";
        "${mod}+period" = "exec ${noctalia} msg notification-invoke-latest";
      };
      dunstKeys = lib.optionalAttrs (!config.noctalia.enable) {
        "${mod}+grave" = "exec ${pkgs.dunst}/bin/dunstctl history-pop";
        "${mod}+Shift+grave" = "exec ${pkgs.dunst}/bin/dunstctl close-all";
        "${mod}+Control+space" = "exec ${pkgs.dunst}/bin/dunstctl close";
        "${mod}+period" = "exec ${pkgs.dunst}/bin/dunstctl action";
      };
      rofi-nix = pkgs.writeShellScript "nix_run.sh" ''
        #!${pkgs.bash}/bin/bash

        if [ x"$@" != x"" ]; then
            coproc ( nix run pkgs#$@ >/dev/null 2>&1 )
        fi

        exit 0
      '';
    in
    {
      imports = [
        self.homeModules.waybar
      ];
      config = ifSway {
        home.packages = with pkgs; [
          wl-clipboard
          swaylock
        ];
        programs.waybar.enable = !config.noctalia.enable;
        programs.waybar.systemd.enable = !config.noctalia.enable;
        programs = {
          rofi = {
            enable = true;
            theme = "${pkgs.rofi}/share/rofi/themes/Monokai.rasi";
          };
        };
        services.flameshot.enable = false;
        services.dunst.enable = !config.noctalia.enable;
        services.screen-locker = {
          enable = false;
        };
        services.swayidle =
          let
            swayLock =
              if config.noctalia.enable then
                "${noctalia} msg session lock"
              else
                "${pkgs.swaylock}/bin/swaylock -f -c 000000";
            lockCmd = "${pkgs.systemd}/bin/loginctl lock-session";
            dpmsCmd = "${pkgs.swayfx}/bin/swaymsg output '*' dpms";
          in
          {
            enable = true;
            # Run only in Sway. graphical-session.target (the default) also
            # starts in other sessions, such as Umbriel, where swaymsg fails.
            systemdTargets = [ "sway-session.target" ];
            timeouts = [
              {
                timeout = 300;
                command = lockCmd;
              }
              {
                timeout = 330;
                command = "${dpmsCmd} off";
                resumeCommand = "${dpmsCmd} on";
              }
            ];
            events = {
              before-sleep = lockCmd;
              lock = swayLock;
            };
          };
        xdg.portal = {
          enable = true;
          extraPortals = with pkgs; [
            xdg-desktop-portal-wlr
            xdg-desktop-portal-gtk
          ];
          config.common.default = [
            "wlr"
            "gtk"
          ];
        };

        wayland.windowManager.sway = {
          package = pkgs.swayfx;
          checkConfig = false;
          wrapperFeatures.gtk = true; # Fixes common issues with GTK 3 apps
          config = rec {
            modifier = "${mod}";
            terminal = "${pkgs.alacritty}/bin/alacritty";
            fonts = {
              names = [ "DejaVu Sans Mono" ];
              size = 10.0;
            };
            window = {
              titlebar = false;
              border = 2;
            };
            floating = {
              border = 2;
            };
            startup = [
              { command = "systemctl --user import-environment PATH XDG_SESSION_ID"; }
            ]
            ++ lib.optional config.noctalia.enable { command = "${noctalia} --daemon"; };
            output = {
              "DP-3" = {
                scale = "1.0";
                bg = "${./wallpaper.jpg} fill";
                pos = "0 0";
              };
              "eDP-1" = {
                scale = "1.25";
                bg = "${./wallpaper.jpg} fill";
                pos = "3840 588";
              };
            };
            menu = "--no-startup-id ${pkgs.j4-dmenu-desktop}/bin/j4-dmenu-desktop --dmenu='${pkgs.rofi}/bin/rofi -i -dmenu'";
            workspaceAutoBackAndForth = true;
            input = {
              "type:touchpad" = {
                dwt = "enabled";
                dwtp = "enabled";
                tap = "enabled";
                tap_button_map = "lrm";
                natural_scroll = "enabled";
              };
            };

            keybindings = lib.mkOptionDefault (
              {
                "${mod}+Tab" = "workspace Tab";
                "${mod}+Shift+Tab" = "move container to workspace Tab";
                "${mod}+s" = "exec --no-startup-id ${pkgs.rofi}/bin/rofi -show window ";
                "${mod}+n" = "exec --no-startup-id ${pkgs.rofi}/bin/rofi -modes \"nix:${rofi-nix}\" -show nix";
                "${mod}+h" = "focus left";
                "${mod}+j" = "focus down";
                "${mod}+k" = "focus up";
                "${mod}+l" = "focus right";
                "${mod}+Shift+h" = "move left";
                "${mod}+Shift+j" = "move down";
                "${mod}+Shift+k" = "move up";
                "${mod}+Shift+l" = "move right";
                "${mod}+Shift+Left" = "move workspace to output left";
                "${mod}+Shift+Down" = "move workspace to output down";
                "${mod}+Shift+Up" = "move workspace to output up";
                "${mod}+Shift+Right" = "move workspace to output right";
                "${mod}+g" = "split h";
                "${mod}+v" = "split v";
                "${mod}+F11" = "fullscreen";
                "${mod}+z" = "focus child";
                "${mod}+Shift+r" = "restart";
                "${mod}+Shift+Escape" = "exec swaymsg exit";
                "${mod}+Shift+p" = "sticky toggle";
                "${mod}+p" = "exec ${pkgs.sway-contrib.grimshot}/bin/grimshot savecopy anything";

                "${mod}+Shift+c" = "kill";

                "${mod}+Escape" = "exec ${pkgs.systemd}/bin/loginctl lock-session";

                "${mod}+t" = "exec ${pkgs.alacritty}/bin/alacritty -t htop -e ${pkgs.htop}/bin/htop";

                # Clear these defaults
                "${mod}+Shift+e" = null;
                "${mod}+Shift+q" = null;

              }
              // noctaliaKeys
              // dunstKeys
            );
            modes.resize = {
              "h" = "resize shrink width 5 px or 5 ppt";
              "j" = "resize grow height 5 px or 5 ppt";
              "k" = "resize shrink height 5 px or 5 ppt";
              "l" = "resize grow width 5 px or 5 ppt";
              "Escape" = "mode default";
              "Return" = "mode default";
            };
            bars = [ ];
          };
          extraConfig = ''
            layer_effects "notifications" {
              shadows enable;
              blur enable;
            }
            blur enable
            blur_radius 2
            shadows enable
            default_dim_inactive 0.15
            titlebar_padding 5 1
            for_window [title="htop"] floating enable
            for_window [class="zoom"] floating enable
            for_window [class="steam"] floating enable
            for_window [tiling] border pixel 2
          '';
        };
      };
    };
}
