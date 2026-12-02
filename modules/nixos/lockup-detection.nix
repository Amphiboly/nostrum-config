# modules/nixos/lockup-detection.nix
#
# Make a kernel lockup leave evidence behind.
#
# On 2026-12-02 datum froze solid while idle at the greeter: node_exporter
# answered Prometheus at 10:31:29 and not at 10:31:44, SysRq did nothing,
# and the journal holds nothing unusual (its last entry, 10:17:51, is just
# the last message anyone logged). A lockup that wedges the kernel never
# reaches the disk, so the journal can't show one. EFI pstore can: on a
# panic the kernel writes the tail of its log (10 KiB, compressed) into
# EFI variables, and systemd-pstore copies it to /var/lib/systemd/pstore
# at the next boot (kept across boots by impermanence.nix).
#
# Two things stood in the way:
#   - TLP turns the hard-lockup detector off. Its NMI_WATCHDOG defaults to
#     0, a power saving, so /proc/sys/kernel/nmi_watchdog read 0 even
#     though the kernel logs "NMI watchdog: Enabled" early in boot, before
#     TLP runs. Without it a CPU stuck with interrupts off goes unnoticed.
#   - a detected lockup only logs a warning, which dies with the RAM.
#     Panicking turns it into a pstore record.
#
# After the next freeze:
#   sudo ls -l /var/lib/systemd/pstore/
#   sudo journalctl -b -1 -u systemd-pstore
# A record there names the stuck CPU and its backtrace. No record means
# the detector never fired: either the freeze is below the kernel
# (firmware, a PCIe/ACPI deadlock, the SoC itself), or every CPU stopped
# at once, which no in-kernel watchdog can catch.
#
# kernel.panic stays 0: the machine stays frozen after the panic rather
# than rebooting itself. The record is written before that, so holding
# the power button loses nothing.
#
# Check after a switch: `cat /proc/sys/kernel/nmi_watchdog` reads 1.
_: {
  # TLP owns this sysctl (power-management.nix); setting it via
  # boot.kernel.sysctl would lose to TLP whenever it applies a profile.
  services.tlp.settings.NMI_WATCHDOG = 1;

  boot.kernel.sysctl = {
    "kernel.hardlockup_panic" = 1; # a CPU stuck with interrupts off (10 s)
    "kernel.softlockup_panic" = 1; # a CPU stuck in the kernel, not scheduling (20 s)
  };
}
