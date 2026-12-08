# home/modules/productivity/okular.nix
#
# Okular, KDE's document viewer, alongside zathura (office.nix), which
# stays the default PDF viewer (desktop-integration/xdg.nix). Okular is
# here for what zathura lacks, such as facing-page book spreads (View
# Mode -> Facing Pages (Center First Page)), which sioyek couldn't do.
# Its okularApplication_pdf.desktop entry declares the PDF MIME type, so
# it shows under "Open With" without being listed in xdg.nix.
#
# Okular's own settings (view mode, etc.) stay out of the repo: it writes
# okularpartrc itself, and a Home Manager copy would be read-only.
# Colours come from ~/.config/kdeglobals, which Noctalia's kcolorscheme
# template writes (see noctalia-rik.nix), so it needs no template here.
{pkgs, ...}: {
  home.packages = [pkgs.kdePackages.okular];
}
