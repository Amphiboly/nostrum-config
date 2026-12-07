# home/modules/desktop-integration/xdg.nix
_: {
  xdg = {
    mimeApps = {
      enable = true;
      defaultApplications = {
        "text/plain" = ["vim.desktop"];
        "text/markdown" = ["vim.desktop"];
        "application/x-shellscript" = ["vim.desktop"];
        # Sioyek on trial since 2026-12-07 (productivity/sioyek.nix),
        # zathura kept second. For zathura, the plugin's entry, not
        # org.pwmt.zathura.desktop: that one declares no MimeType, the
        # mupdf plugin's does (hidden from menus, NoDisplay). Firefox
        # last, for "Open With". Without an entry PDFs fall through to
        # LibreOffice Draw.
        "application/pdf" = [
          "sioyek.desktop"
          "org.pwmt.zathura-pdf-mupdf.desktop"
          "firefox.desktop"
        ];
        # Luciole (modules/nixos/desktop/luciole.nix) since 2026-11-16;
        # Strata and thunar.desktop before. Without an entry, folders go
        # to kitty-open.desktop, which claims inode/directory itself.
        "inode/directory" = ["dev.noctalia.luciole.desktop"];
      };
    };
    terminal-exec = {
      enable = true;
      settings.default = ["kitty.desktop"]; # Swift transition to Kitty
    };
    desktopEntries.yazi = {
      name = "Yazi";
      exec = "kitty -- yazi %u";
      terminal = false;
      icon = "yazi";
      categories = ["System" "FileTransfer"];
    };
  };
}
