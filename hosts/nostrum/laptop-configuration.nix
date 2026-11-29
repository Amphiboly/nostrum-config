# hosts/nostrum/laptop-configuration.nix
{pkgs, ...}: {
  # 1. HARDWARE ACCELERATION PIPELINES (PHYSICAL LAPTOP TARGET ONLY)
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
    extraPackages = with pkgs; [
      intel-media-driver
      libva-vdpau-driver
      libvdpau-va-gl
    ];
  };

  # 2. INTEL SYSTEM ENVIRONMENT TUNING VARIABLES
  environment.variables = {
    VDPAU_DRIVER = "va_gl";
    LIBVA_DRIVER_NAME = "iHD";
  };

  # Compressed swap in RAM, capped at 8 GiB as on Fedora. A ceiling, not a
  # reservation: it takes RAM only for pages actually swapped out, which
  # with 64 GB is rare. (datum, with 16 GB, uses 38%.)
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryMax = 8 * 1024 * 1024 * 1024;
  };

  # Auto-nice configurations
  services.ananicy = {
    enable = true;
    package = pkgs.ananicy-cpp;
    rulesProvider = pkgs.ananicy-rules-cachyos;
  };

  # This machine's state version
  system.stateVersion = "26.05";
}
