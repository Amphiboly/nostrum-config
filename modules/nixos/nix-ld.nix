# modules/nixos/nix-ld.nix
#
# nix-ld, enabled 2026-12-08 for Claude Desktop's Code tab
# (home/modules/chat/claude-desktop.nix). The app downloads its own
# generic-Linux `claude` into ~/.config/Claude/claude-code/<version>/,
# checks its sha256, and offers no way to use the Nix one instead.
# Without nix-ld that binary hits stub-ld and exits 127.
#
# What it does: /lib64/ld-linux-x86-64.so.2 becomes a shim that execs
# glibc's real loader, with NIX_LD_LIBRARY_PATH pointing at
# /run/current-system/sw/share/nix-ld/lib (nixpkgs' default library set).
# Nix-built programs are unaffected; their interpreter is a store path.
#
# Trade-offs, accepted on this testbed: any downloaded generic binary now
# runs (stub-ld was a speed bump, not a barrier; ld.so ./x always worked),
# and such binaries run against the current generation's glibc and
# libraries rather than a pinned closure. A binary that needs more fails
# with "libfoo.so.N: cannot open shared object file": add the package to
# programs.nix-ld.libraries. `claude` (a Bun build) needs only glibc.
#
# Side effect: Spotify's Soloist player (declined 2026-12-07 for lack of
# nix-ld) might now run.
_: {
  programs.nix-ld.enable = true;
}
