# modules/nixos/fingerprint.nix
#
# The ZBook's fingerprint reader: Synaptics, USB 06cb:00f0 (libfprint's
# `synaptics` driver; listed in nixpkgs' libfprint 1.94.100). Preferred over
# face auth because it takes a deliberate touch rather than just being in
# front of the camera (Rik, 2026-11-28).
#
# A match-on-sensor reader: the prints live on the sensor itself, and
# fprintd keeps only its index of them in /var/lib/fprint (preserved in
# impermanence.nix). Prints enrolled under Fedora stay on the chip but
# nothing here knows them, so clear them before the wipe
# (`fprintd-delete rik` on Fedora) or expect to re-enroll over them:
#   fprintd-enroll -f right-index-finger
#   fprintd-verify
#
# Enabling fprintd turns on pam_fprintd in every PAM service by default
# (security.pam.services.<name>.fprintAuth), as `sufficient` ahead of the
# password, so sudo, polkit and Noctalia's lock screen ("login") accept a
# finger. It waits for a touch before falling through to the password; how
# that looks in noctalia-greeter and the lock screen is to be checked after
# install.
#
# The only biometric on nostrum: Gaze (face) was dropped 2026-11-28, so no
# stack waits on a camera first.
_: {
  services.fprintd.enable = true;

  # greetd's own stack includes `login` (substack), which already asks for
  # the finger. Asking in greetd too would mean waiting for a touch twice
  # before the password prompt (datum learned this with Gaze, 2026-10-17).
  security.pam.services.greetd.fprintAuth = false;
}
