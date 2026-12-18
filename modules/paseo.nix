{ self, ... }:
{
  flake.homeModules.paseo =
    {
      lib,
      config,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.paseo;
    in
    {
      imports = [
        self.homeModules.agents
      ];

      options = {
        programs.paseo = {
          enable = lib.mkEnableOption "paseo";
          desktop = lib.mkEnableOption "paseo desktop";

        };

      };

      config = lib.mkIf cfg.enable {
        home.packages = with pkgs; [
          (if cfg.desktop then pkgs.llm-agents.paseo-desktop else pkgs.llm-agents.paseo)
        ];
      };
    };
}
