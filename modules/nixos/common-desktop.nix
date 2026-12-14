{ inputs, ... }:
{
  flake.nixosModules.common-desktop =
    # Edit this configuration file to define what should be installed on
    # your system.  Help is available in the configuration.nix(5) man page
    # and in the NixOS manual (accessible by running ‘nixos-help’).

    {
      config,
      pkgs,
      lib,
      ...
    }:
    {
      imports = [
        inputs.determinate.nixosModules.default
        inputs.umbriel.nixosModules.default
      ];

      nix = {
        settings = {
          auto-optimise-store = true;
        };
        extraOptions = ''
          experimental-features = nix-command flakes recursive-nix ca-derivations
          keep-outputs = true
          keep-derivations = true
        '';
        gc.automatic = true;
      };

      i18n.inputMethod.type = "ibus";
      i18n.inputMethod.enable = true;
      i18n.inputMethod.ibus.engines = with pkgs.ibus-engines; [
        uniemoji
      ];

      # Set your time zone.
      time.timeZone = "America/Kentucky/Louisville";
      # time.timeZone = "US/Central";

      networking.useDHCP = lib.mkDefault false;
      networking.networkmanager.enable = lib.mkDefault true;

      # Select internationalisation properties.
      i18n.defaultLocale = "en_US.UTF-8";
      i18n.extraLocaleSettings = {
        LC_ADDRESS = "en_US.UTF-8";
        LC_IDENTIFICATION = "en_US.UTF-8";
        LC_MEASUREMENT = "en_US.UTF-8";
        LC_MONETARY = "en_US.UTF-8";
        LC_NAME = "en_US.UTF-8";
        LC_NUMERIC = "en_US.UTF-8";
        LC_PAPER = "en_US.UTF-8";
        LC_TELEPHONE = "en_US.UTF-8";
        LC_TIME = "en_US.UTF-8";
      };

      console = {
        font = "Lat2-Terminus16";
        keyMap = "us";
      };

      # common X11 settings
      services.xserver = {
        # Configure keymap in X11
        xkb = {
          layout = "us";
          variant = "";
        };

        displayManager.lightdm.enable = lib.mkDefault false;
      };

      # PAM service for the Noctalia lock screen; the noctalia overlay builds
      # the PAM helper against it. Fingerprint unlock comes from Noctalia
      # talking to fprintd directly, so this stack stays password-only and a
      # typed password is checked at once instead of after a fingerprint
      # prompt.
      security.pam.services.noctalia.fprintAuth = false;

      # Noctalia Greeter replaces the previous gtkgreet-in-sway login setup.
      services.displayManager.noctalia-greeter = {
        enable = true;
        passwordlessSyncUsers = [ "josh" ];
        cursorTheme = {
          package = pkgs.phinger-cursors;
          name = "phinger-cursors-light";
        };
        settings = {
          session.default = "Sway";
          user.default = "josh";
          # The greeter only starts PAM when the password field is submitted,
          # and greetd exposes a single serialized PAM conversation, so the
          # greeter cannot offer fingerprint and password at the same time.
          # Allowing an empty submit lets Enter start pam_fprintd right away;
          # a typed password is still checked by pam_unix once the fingerprint
          # attempt succeeds, fails, or times out.
          auth.allow_empty_password = true;
          cursor.size = 32;
          keyboard = {
            layout = "us";
            variant = "";
          };
          clock = {
            time_format = "{:%H:%M}";
            date_format = "%A, %B %-d";
          };
        };
      };

      services.libinput = {
        enable = true;
        touchpad = {
          naturalScrolling = true;
        };
        mouse = {
          middleEmulation = false;
        };
      };

      # Enable sound.
      services.pulseaudio.enable = false;
      security.rtkit.enable = true;

      # Distrust compromised intermediate CAs.
      # "emSign ECC Root CA - G3" (https://emudhra.we-have-a-problem.com/) is no
      # longer in the Mozilla store as of NSS 3.131.1, and buildcatrust now fails
      # if a blacklist entry is missing, so it must not be listed here anymore.
      security.pki.caCertificateBlacklist = [
        "Comodo AAA Services root"
      ];

      security.polkit.enable = true;

      services.pipewire = {
        extraConfig.pipewire = {
          "10-zeroconf" = {
            "context.modules" = [
              {
                name = "libpipewire-module-zeroconf-discover";
                args = { };
              }
            ];
          };
        };
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
      };

      # List packages installed in system profile. To search, run:
      # $ nix search wget
      # Let the greeter discover Wayland session files from the system profile.
      environment.pathsToLink = [ "/share/wayland-sessions" ];

      environment.systemPackages = with pkgs; [
        # Provides the Sway session file the greeter lists. The user's actual
        # Sway config still comes from Home Manager at login.
        swayfx
        home-manager
        git
        lm_sensors
        acpi
        vim
        lsof
        keepassxc
        waypipe
      ];

      # Umbriel compositor (from the Noctalia project). The upstream flake
      # module replaces the nixpkgs one and adds the session file the greeter
      # lists, its systemd user units, and its portal. The user config comes
      # from the Home Manager umbriel module.
      programs.umbriel.enable = true;

      programs.dconf.enable = true;
      services.acpid.enable = false;
      services.pcscd.enable = lib.mkDefault true;
      services.gvfs.enable = true;
      services.udisks2.enable = true;
      services.fwupd.enable = true;

      boot.kernelParams = [
        "zswap.enabled=1" # enables zswap
        "zswap.compressor=lz4" # compression algorithm
        "zswap.max_pool_percent=20" # maximum percentage of RAM that zswap is allowed to use
        "zswap.shrinker_enabled=1" # whether to shrink the pool proactively on high memory pressure
      ];

      # boot.plymouth.enable = true;
      # boot.loader.systemd-boot.configurationLimit = 4;
    };
}
