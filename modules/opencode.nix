{ self, ... }:
{
  flake.homeModules.opencode =
    {
      config,
      pkgs,
      ...
    }:
    {
      imports = [
        self.homeModules.agents
      ];

      home.packages =
        with pkgs;
        with llm-agents;
        [
          opencode2-desktop
          (writeShellScriptBin "opencode" "exec -a $0 ${opencode2}/bin/opencode2 $@")
        ];

      programs.opencode = {
        package = pkgs.llm-agents.opencode2;
        enable = true;
      };

      home.file.".config/opencode/AGENTS.md".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/AGENTS.md";

      home.file.".config/opencode/skills".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/skills";

      home.file.".config/opencode/plugins/jj-worktree".source =
        config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nixpkgs/modules/opencode/jj-worktree";
    };
}
