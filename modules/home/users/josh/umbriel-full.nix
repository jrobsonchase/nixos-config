{ ... }:
{
  # Umbriel desktop add-on. Import it next to a full desktop profile such as
  # josh-sway-full: the greeter then offers both sessions, and only one
  # compositor runs at a time.
  #
  # It does not import josh, desktop, or development-all itself. Those
  # flake modules have no key, so a second import would define options
  # (for example stylix.base16) two times.
  flake.homeModules.josh-umbriel-full = {
    programs.umbriel.enable = true;
    noctalia.enable = true;
  };
}
