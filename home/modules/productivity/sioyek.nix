# home/modules/productivity/sioyek.nix
#
# Enablement only. Sioyek: PDF viewer aimed at papers and technical books
# (smart jump to references, portals, marks, SyncTeX). On trial since
# 2026-12-07 as zathura's successor; zathura stays in office.nix until
# that's decided. See sioyek-rik.nix for the Noctalia theme hookup.
_: {
  programs.sioyek.enable = true;
}
