{ self, inputs, ... }:
{
  flake.nixosModules.innernet =
    {
      pkgs,
      ...
    }:
    {
      systemd = {
        packages = [ pkgs.innernet ];
        targets = {
          innernet-interfaces = {
            description = "All innernet servers";
            wantedBy = [ "multi-user.target" ];
            wants = (map (i: "innernet@${i}.service") [ "rcnet" ]);
          };
        };
      };

      environment.systemPackages = [ pkgs.innernet ];
    };
}
