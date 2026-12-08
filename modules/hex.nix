{ inputs, ... }:
{
  flake.homeModules.hex =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      sway = config.wayland.windowManager.sway.enable;
      hex = lib.getExe config.programs.hex.package;
    in
    {
      imports = [
        inputs.hex.homeManagerModules.hex
      ];

      programs.hex = {
        enable = true;
        autostart = true;
        # Home Manager's Sway integration imports the display environment and
        # starts this target, which is what the hex unit waits on.
        systemdTarget = lib.mkIf sway "sway-session.target";
        # Download the default model at login instead of on the first dictation.
        installModel = true;
      };

      # Sway has no GlobalShortcuts portal, so the shortcut recorded in Hex's
      # settings does nothing. Bind Hex's own commands in the compositor instead.
      wayland.windowManager.sway.extraConfig = lib.mkIf sway ''
        # Hold F9 to dictate; release to transcribe and paste.
        bindsym F9 exec ${hex} dictation start
        bindsym --release F9 exec ${hex} dictation stop
        # Tap to start and stop.
        bindsym Ctrl+Alt+d exec ${hex} dictation toggle
        # Paste the last dictation again.
        bindsym Ctrl+Alt+v exec ${hex} paste-last
      '';
    };
}
