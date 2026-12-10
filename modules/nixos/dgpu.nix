# modules/nixos/dgpu.nix
#
# The NVIDIA RTX A500 Laptop GPU (GA107GLM, Ampere, 4 GB, 0000:01:00.0,
# behind PCIe root port 00:06.0). The Intel Iris Xe (00:02.0, i915) drives
# the panel and renders the desktop; the A500 is a render-offload device
# only: `nvidia-offload <cmd>` runs one program on it, and otherwise it
# sleeps in D3cold.
#
# Mirrors what Fedora nostrum ran until the 2026-11 rebuild: NVIDIA's open
# kernel modules (580.x there), nouveau and nova_core blacklisted, runtime
# D3 "Enabled (fine-grained)" in /proc/driver/nvidia/gpus/*/power.
#
# Secure Boot (secure-boot.nix): lanzaboote signs the boot chain, not
# kernel modules, and NixOS kernels don't enforce module signatures, so the
# out-of-tree nvidia modules load with Secure Boot on. The A500's option
# ROM is signed by Microsoft's UEFI CA, hence `enroll-keys --microsoft`.
{config, ...}: let
  # Linux 7.3 starts every kthread in an empty nullfs root. The driver
  # probes the GPU in such a kthread and opens the GPU's sysfs PCI config
  # file there to enable runtime PM; that now fails with ENOENT, and the
  # driver quietly reports "Runtime D3 status: Not supported" and keeps
  # the A500 in D0 (~4 W) for good. Fixed in 620.85.02
  # (NVIDIA/open-gpu-kernel-modules#1507); nixpkgs has 620.73.04, so the
  # community fix (#1512) is applied to the open modules for that version
  # only. A newer driver leaves the patch out by itself, and the nightly
  # report flags it (patchPins in nightly-upgrade.nix). KNOWN-ISSUES.md
  # section 2.
  stable = config.boot.kernelPackages.nvidiaPackages.stable;
  nvidiaPackage =
    if stable.version == "620.73.04"
    then
      stable
      // {
        open = stable.open.overrideAttrs (old: {
          patches = (old.patches or []) ++ [../../patches/nvidia-open-rtd3-kthread-nullfs.patch];
        });
      }
    else stable;
in {
  # Selects the nvidia driver (the NixOS module keys off this list even on
  # a Wayland-only system); modesetting stays first for the Intel side.
  services.xserver.videoDrivers = ["modesetting" "nvidia"];

  hardware.nvidia = {
    # Open kernel modules: NVIDIA's recommended choice for Turing and newer.
    open = true;
    package = nvidiaPackage;

    modesetting.enable = true;

    # Runtime D3 (RTD3): the driver powers the GPU off when idle.
    # finegrained needs PRIME offload and Turing or newer.
    powerManagement = {
      enable = true;
      finegrained = true;
    };

    prime = {
      offload = {
        enable = true;
        enableOffloadCmd = true; # nvidia-offload
      };
      # From `lspci`: 00:02.0 and 01:00.0, in Xorg's bus@domain:dev:fn form.
      intelBusId = "PCI:0@0:2:0";
      nvidiaBusId = "PCI:1@0:0:0";
    };

    # nvidia-settings is an X11 tool; nothing to configure here on Wayland.
    nvidiaSettings = false;
  };

  # The NixOS module already blacklists nouveau when nvidia is selected;
  # nova_core (the new Rust NVIDIA driver) as Fedora did, so it never
  # claims the card first.
  boot.blacklistedKernelModules = ["nouveau" "nova_core"];

  # Let the GPU and its root port runtime-suspend. TLP
  # (power-management.nix) owns runtime PM: every time it applies a profile
  # it writes RUNTIME_PM_ON_AC (default `on`) to each PCI device, and nostrum
  # is pinned to the performance (_AC) profile, so without this the root
  # port stays `on` and the GPU never reaches D3cold. RUNTIME_PM_ENABLE
  # overrides that in every profile. Learned on datum's MX150 (2026-11-26),
  # where udev rules setting `auto` lost to TLP at boot -- and the NixOS
  # finegrained option's own udev rule would lose the same way.
  #
  # Check after boot, with the GPU idle:
  #   cat /proc/driver/nvidia/gpus/*/power        # Runtime D3: Enabled
  #   cat /sys/bus/pci/devices/0000:01:00.0/power_state   # D3cold
  #   sudo tlp-stat -e
  services.tlp.settings.RUNTIME_PM_ENABLE = "00:06.0 01:00.0";
}
