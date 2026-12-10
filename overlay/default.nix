{ inputs, lib, ... }:
final: prev:
let
  inherit (lib) liftAttr;

  system = final.stdenv.hostPlatform.system;

  inputPackages = liftAttr system (liftAttr "packages" inputs);

  inherit (inputPackages) home-manager;
in
{
  discord = prev.discord.override {
    unwrappedDiscord = prev.discord.passthru.unwrappedDiscord.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ final.jq ];
      postInstall = (old.postInstall or "") + ''
        for app in $out/opt/*/; do
          jq --arg root "''${app}modules" '. + { disableUpdater: true, localModulesRoot: $root }' \
            "$app/resources/build_info.json" > build_info.json
          install -m444 build_info.json "$app/resources/build_info.json"
        done
      '';
    });
  };
  # The Noctalia lock screen drives fprintd itself over D-Bus and runs PAM
  # only for the password path. Upstream builds the PAM helper against the
  # "login" service, which greetd also substacks and which carries
  # pam_fprintd, so a typed password had to wait for a second scan. Give the
  # lock screen its own service instead; common-desktop defines it without
  # fprintAuth.
  noctalia = prev.noctalia.overrideAttrs (old: {
    mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dpam_service=noctalia" ];
  });

  brscan4 = prev.brscan4.overrideAttrs (attrs: {
    passthru = (attrs.passthru or { }) // {
      saneBackendNames = [ "brother4" ];
    };
  });
  chainctl = final.callPackage ./chainctl.nix { };
  crossRpi5 = import inputs.nixpkgs {
    system = "x86_64-linux";
    crossSystem = {
      config = "aarch64-linux";
    };
    overlays = [ inputs.nix-rpi5.overlays.default ];
  };

  citrix = final.citrix_workspace.overrideAttrs (attrs: {
    version = "23.7.0.17";
    src = final.stdenv.mkDerivation {
      name = "linuxx64-23.7.0.17.tar.gz";
      outputHash = "sha256-1AASJuebU1P8dNpMjtT2KVwYWf4YFCy13jRaPHrkgWg=";
      outputHashAlgo = "sha256";
      outputHashMode = "flat";
      allowSubstitutes = true;
    };
  });

  # Make it easier to include home-manager at the system level to bootstrap user
  # configuration.
  home-manager = home-manager.home-manager;

  determinate-nix = inputs.determinate.inputs.nix.packages.${system}.default;

  nixos-rebuild = prev.nixos-rebuild.override {
    nix = final.determinate-nix;
  };

  # Convenience wrapper for nixos-rebuild to point to where I keep my
  # configuration.
  nixos-flake = final.writeShellScriptBin "flake-rebuild" ''
    set -x
    sudo ${final.nixos-rebuild}/bin/nixos-rebuild "$@" --flake "''$HOME/.config/nixpkgs"
  '';

  # Convenience wrapper for home-manager to point to where I keep my
  # configuration.
  home-flake = final.writeShellScriptBin "flake-manager" ''
    set -x
    ${final.home-manager}/bin/home-manager "$@" --flake "''$HOME/.config/nixpkgs"
  '';

  nixos-diff = final.writeShellScriptBin "nixos-diff" ''
    set -e
    TMPDIR=$(mktemp -d)
    function cleanup() {
      rm -r $TMPDIR
    }
    trap cleanup EXIT

    cd $TMPDIR
    ${final.nixos-flake}/bin/flake-rebuild build
    nix store diff-closures /run/current-system ./result
  '';

  home-diff = final.writeShellScriptBin "home-diff" ''
    set -e
    TMPDIR=$(mktemp -d)
    function cleanup() {
      rm -r $TMPDIR
    }
    trap cleanup EXIT

    cd $TMPDIR
    ${final.home-flake}/bin/flake-manager build
    nix store diff-closures $HOME/.local/state/home-manager/gcroots/current-home ./result
  '';

  zed-editor = inputs.zed.packages.${system}.default;

  probe-rs-rules = final.callPackage ./probe-rs-rules.nix { };

  supernote-cli = final.callPackage ./supernote-cli.nix {
    inherit (inputs)
      uv2nix
      pyproject-nix
      pyproject-build-systems
      supernote-cli-src
      ;
  };

  pi = final.llm-agents.pi;
  claude-desktop = final.llm-agents.claude-desktop;
  claude-code = final.llm-agents.claude-code;
  llm-agents = inputs.llm-agents.packages.${system};
}
