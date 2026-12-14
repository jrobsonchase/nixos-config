{
  inputs = {
    flake-schemas.url = "github:DeterminateSystems/flake-schemas";
    # Upstream package flakes
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts.url = "github:hercules-ci/flake-parts";

    import-tree.url = "github:vic/import-tree";

    # Bonus modules for hardware setup
    nixos-hardware.url = "github:NixOS/nixos-hardware";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Keep system-manager's own nixpkgs so its engine and packages can come
    # from cache.numtide.com instead of being rebuilt for the Pi.
    system-manager = {
      url = "github:numtide/system-manager";
    };

    # Rust overlay
    fenix = {
      url = "github:nix-community/fenix";
    };

    determinate = {
      url = "https://flakehub.com/f/DeterminateSystems/determinate/*";
    };

    # Individual applications
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-rpi5 = {
      url = "gitlab:jrobsonchase/nix-rpi5/flake-improvements";
    };

    zed = {
      url = "github:zed-industries/zed/nightly";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    supernote-cli-src = {
      url = "github:borismus/supernote-cli";
      flake = false;
    };

    # Local voice dictation. Its docs say to follow the system nixpkgs so the
    # Vulkan driver and glibc match, or Settings finds no adapter.
    hex = {
      url = "github:anomalyco/hex";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Umbriel compositor (Noctalia project). Its docs say not to follow
    # nixpkgs, or the store paths miss the noctalia Cachix cache. The
    # cachix branch tracks the last commit that CI cached.
    umbriel = {
      url = "github:noctalia-dev/umbriel/cachix";
    };
  };

  outputs =
    { private, ... }@inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);

  nixConfig = {
    extra-substituters = [
      "https://jrobsonchase.cachix.org"
      "https://nix-community.cachix.org"
      "https://zed.cachix.org"
      "https://cache.numtide.com"
      "https://noctalia.cachix.org"
    ];
    extra-trusted-public-keys = [
      "jrobsonchase.cachix.org-1:YOmfoK1M7kCwfC/RirSXLck9bplLNFh6U/syn1q/H84="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "zed.cachix.org-1:/pHQ6dpMsAZk2DiP4WCL0p9YDNKWj2Q5FL20bNmw1cU="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };
}
