# modules/nixos/printing.nix
{pkgs, ...}: {
  services.printing = {
    enable = true;

    # CUPS 2.4.20 regression (OpenPrinting/cups#1751): create_local_printer
    # parses the wrong pointer, so every on-demand queue for a driverless
    # printer gets the device URI "://". cupsd logs `Bad device URI "://"`
    # and the GTK print dialog hangs on "Getting printer information".
    # Upstream fixed it in two commits on 2.4.x, not yet released. Patching
    # only the package cupsd runs keeps the rest of the system (GTK, Qt, ...)
    # on the cached libcups; the bug is server-side only. Drop this once
    # nixpkgs has 2.4.21 or carries the patches; the nightly report flags
    # that (patchPins in nightly-upgrade.nix). KNOWN-ISSUES.md section 2.
    package = pkgs.cups.overrideAttrs (old: {
      patches =
        (old.patches or [])
        ++ map (c:
          pkgs.fetchpatch2 {
            name = "cups-issue-1751-${c.rev}.patch";
            url = "https://github.com/OpenPrinting/cups/commit/${c.rev}.patch";
            includes = ["scheduler/ipp.c"]; # skip the CHANGES.md hunk
            inherit (c) hash;
          }) [
          {
            rev = "67dcee9f60a2a1410993510ab00c7203af5c5804";
            hash = "sha256-bI4itJmBbCHFdcxMypGT+lzzR10vHm2LRxIJ9ZeC6oQ=";
          }
          {
            rev = "e11ff1a9e8c6ec71edbaac5d5e5590d11aff64ef";
            hash = "sha256-LISrIMguOW0+Ah21jGGtBzGEKdGXmleKCdprxQtu+Vk=";
          }
        ];
    });

    # Injects the target compilation driver modules straight into the local CUPS backend loop
    drivers = with pkgs; [
      brlaser # Supports Brother MFC and HL layout frameworks natively
      hplipWithPlugin # Supports HP Color LaserJet print pipelines via proprietary hooks
    ];

    # No cups-browsed (2026-11-22). It runs as root, parses printer
    # advertisements from the network, and was the way in for the 2024
    # CUPS remote-code-execution chain (CVE-2024-47176 and friends). Both
    # printers here are driverless (IPP Everywhere / AirPrint, seen via
    # Avahi), and cupsd alone turns those into temporary queues when an
    # application prints. The queues cups-browsed made (implicitclass://)
    # go with it.
    browsed.enable = false;
  };

  # LOCAL NETWORK DISCOVERY AGENTS (AVAHI / MDNS CONFIGURATIONS)
  services.avahi = {
    enable = true;
    nssmdns4 = true; # Enables local resolution of '.local' network paths
    openFirewall = true; # Opens ports natively to prevent firewall block drops
  };

  # DOCUMENT SCANNING SUPPORT PLATFORM (SANE ENGINE)
  hardware.sane = {
    enable = true;
    extraBackends = [pkgs.sane-airscan]; # Enables driverless network scanning profiles
  };
}
