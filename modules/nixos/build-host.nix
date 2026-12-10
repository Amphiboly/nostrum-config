# modules/nixos/build-host.nix
#
# nostrum as datum's remote builder (the client side is datum-config's
# remote-builder.nix). datum's nix-daemon connects over ssh-ng with a
# dedicated passphrase-less key (secrets/datum.yaml in datum-config,
# `nostrum-builder-ssh-key`).
#
# It logs in as its own user, nixremote, not as rik: ssh-ng needs the remote
# user in trusted-users (to import datum's unsigned paths), and rik stays
# untrusted, as on datum (nix-settings.nix, 2026-11-22). nixremote can do
# nothing but speak the Nix daemon protocol: the only key it accepts is
# restricted to `nix-daemon --stdio`, with no shell, forwarding or pty.
#
# datum-config's remote-builder.nix must use sshUser = "nixremote" once this
# nostrum is live (it used rik on Fedora nostrum).
{
  config,
  pkgs,
  ...
}: {
  users.users.nixremote = {
    isSystemUser = true;
    group = "nixremote";
    description = "Nix remote builds for datum";
    # A login shell, or sshd refuses the session before the forced command.
    shell = pkgs.bashInteractive;
    openssh.authorizedKeys.keys = [
      ''restrict,command="${config.nix.package}/bin/nix-daemon --stdio" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGR/QPh3WkMtv1OA1tTuXGJ0mdU0N3cyOf8kGX+uL7ZE datum-nix-builder''
    ];
  };
  users.groups.nixremote = {};

  # ssh.nix allows only rik; without this sshd refuses nixremote before it
  # looks at the key ("Permission denied (publickey)", 2026-12-10). The
  # module merges this list with ssh.nix's.
  services.openssh.settings.AllowUsers = ["nixremote"];

  nix.settings.trusted-users = ["root" "nixremote"];
}
