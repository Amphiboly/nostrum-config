# modules/nixos/monitoring.nix
#
# nostrum as a Prometheus scrape target. The server side (Prometheus +
# Grafana) runs on `management` (CT 103 on the Proxmox cluster; called
# `management-srv` in older notes, before the names were simplified),
# set up imperatively and out of scope for this repo; notes in
# ~/Projects/manage/homelab-log.md.
{config, ...}: let
  port = config.services.prometheus.exporters.node.port; # 9100

  # management: Prometheus scrapes `nostrum:9100` from here, over the home
  # LAN. It is not on the tailnet. Its address has changed before (.182
  # in the homelab log, .46 since at least 2026-11-24): if Grafana shows
  # nostrum down again, compare `getent hosts management` with this, and
  # look for "refused connection ... DPT=9100" in `journalctl -k`.
  scraper = "192.168.5.46";
in {
  services.prometheus.exporters.node = {
    enable = true;
    # Not open to whole networks: nostrum is a laptop on Wi-Fi, and an open
    # 9100 would be exposed on any network it joins. Over the tailnet it
    # is reachable anyway (tailscale0 is trusted in networking.nix).
    openFirewall = false;
  };

  # ...and from the scraper on the LAN, over Wi-Fi or wired Ethernet. The
  # firewall is the iptables one (networking.nftables is off); nixos-fw is
  # rebuilt from scratch on every firewall start, so appending here is safe.
  #
  # 2026-11-22 (6cacb9b) closed 9100 to the tailnet only, assuming the
  # scrape came over Tailscale. It didn't, and datum was down in
  # Prometheus from then until the Wi-Fi rule (2026-11-26).
  #
  # Wired (2026-12-01): Ethernet is a USB Realtek adapter, and its name
  # follows the port it's plugged into (enp0s20f0u2 on the USB-A port,
  # enp58s0u1 on USB-C), so the rule matches `enp+`, iptables' prefix
  # wildcard. On Ethernet, `datum` resolves to the wired address and the
  # scrape arrives there; with only the Wi-Fi rule it was refused.
  #
  # Wi-Fi (2026-12-11): `wlp+` too. The rule named datum's card, wlp59s0;
  # copied into nostrum-config, it never matched nostrum's wlp0s20f3, so
  # Prometheus never scraped nostrum (refused in `journalctl -k`) until
  # this change.
  #
  # Away from home a host at this address could reach node_exporter;
  # that's read-only metrics on a private range, accepted.
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -i wlp+ -p tcp -s ${scraper} --dport ${toString port} -j nixos-fw-accept
    iptables -A nixos-fw -i enp+ -p tcp -s ${scraper} --dport ${toString port} -j nixos-fw-accept
  '';
}
