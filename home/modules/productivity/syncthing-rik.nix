# home/modules/productivity/syncthing-rik.nix
#
# This user's actual Syncthing wiring: ~/Projects and ~/Documents shared
# bidirectionally with datum.
#
_: {
  services.syncthing.settings = {
    devices.datum = {
      id = "6OG7NTW-KTKTQXR-2ANHOSO-AMQXKKI-5SOFVEL-UUGZ6MT-26CYGE2-DGFPPQ3";
    };

    folders.projects = {
      id = "projects";
      path = "~/Projects";
      devices = ["datum"];

      # Cheap insurance against a bad sync clobbering irreplaceable draft
      # content -- keeps a thinning history of changed/deleted files.
      versioning.type = "staggered";

      ignorePatterns = [
        # Version control -- never sync .git directly; each machine keeps
        # its own clone/checkout and syncs via git push/pull instead.
        "**/.git"

        # External git storage for document projects (Projects/git/<docname>
        # instead of an in-tree .git). Same reasoning as .git above.
        "/git"

        # Plaintext sops staging (datum/secrets.dec, nostrum/secrets.dec):
        # each machine edits only its own secrets, so the plaintext never
        # leaves the machine (decided 2026-11-28).
        "**/secrets.dec"

        # Nix build outputs and dev-shell caches
        "**/result"
        "**/result-*"
        "**/.direnv"

        # ConTeXt/TeX build byproducts
        "**/*.log"
        "**/*.tuc"
        "**/*.top"
        "**/*.synctex.gz"
        "**/*-tmp.pdf"

        # LibreOffice/ODT lock and backup files
        "**/.~lock.*#"
        "**/*.bak"

        # Editor swap/backup/tmp files
        "**/*.swp"
        "**/*.swo"
        "**/*~"
        "**/tmp"
        "**/.tmp"

        # Claude Code local, per-machine permission state -- deliberately
        # gitignored, shouldn't leak between machines any more than it
        # does between commits
        "**/.claude/settings.local.json"
      ];
    };

    # Working documents. Mostly the projects list, minus two patterns that
    # would hide real content here: "**/*.log" (Home Assistant, installer
    # and tax-software logs) and "**/*.bak" (may be a wanted backup).
    folders.documents = {
      id = "documents";
      path = "~/Documents";
      devices = ["datum"];

      # Same insurance as projects.
      versioning.type = "staggered";

      ignorePatterns = [
        # Version control, in case a project ever lands here
        "**/.git"
        "/git"

        # Nix build outputs and dev-shell caches
        "**/result"
        "**/result-*"
        "**/.direnv"

        # ConTeXt/TeX build byproducts (not *.log, see above)
        "**/*.tuc"
        "**/*.top"
        "**/*.synctex.gz"
        "**/*-tmp.pdf"

        # LibreOffice lock files
        "**/.~lock.*#"

        # Editor swap/backup/tmp files. The tmp dirs under Tax are scratch.
        "**/*.swp"
        "**/*.swo"
        "**/*~"
        "**/tmp"
        "**/.tmp"

        # Claude Code per-machine permission state
        "**/.claude/settings.local.json"
      ];
    };
  };
}
