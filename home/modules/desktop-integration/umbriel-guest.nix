# home/modules/desktop-integration/umbriel-guest.nix
#
# guest's Umbriel config.toml, placed via home.file. It began as a copy of
# rik's config, which has been Nix (programs.umbriel.settings in
# umbriel-rik.nix) since 2026-12-08; this one is still TOML. Edit
# assets/guest/umbriel.toml directly, then check it with
# `umbriel config validate -c assets/guest/umbriel.toml`.
_: {
  home.file.".config/umbriel/config.toml".source = ../../../assets/guest/umbriel.toml;
}
