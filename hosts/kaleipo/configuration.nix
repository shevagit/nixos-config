{ config, pkgs, pkgs-unstable, sops-install-secrets, ... }:

{
  imports = [
    # Hardware scan
    ./hardware-configuration.nix

    # Server modules
    # ../../modules/server/base.nix
    # ../../modules/server/nginx.nix
    # ../../modules/server/fail2ban.nix
    # ../../modules/server/acme.nix
    ../../modules/common/docker.nix
    ../../modules/common/tailscale.nix
    ../../modules/common/syncthing.nix
    ../../modules/services/hdmi-audio-check.nix
    ../../modules/services/monitoring.nix
    ../../modules/services/atuin.nix
  ];

  services.tailscale.package = pkgs-unstable.tailscale;

  sops.age.keyFile = "/var/lib/sops-nix/key.txt";

  # Build sops-install-secrets with the sops-nix flake's own (unstable, go 1.27)
  # package. Stable 25.05's default go (1.24.10) can't satisfy the go >= 1.26 in
  # sops-nix's go.mod, so the stock build fails. Both options default to the same
  # derivation, and validationPackage runs at build time — override both. See the
  # specialArg in flake.nix. Remove once stable ships go >= 1.26.
  sops.package = sops-install-secrets;
  sops.validationPackage = sops-install-secrets;

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Hostname
  networking.hostName = "kaleipo";

  # Network configuration
  # For a server, you might want to use static networking instead of NetworkManager
  # Uncomment and configure as needed:
  # networking.interfaces.eth0.ipv4.addresses = [{
  #   address = "192.168.1.100";
  #   prefixLength = 24;
  # }];
  # networking.defaultGateway = "192.168.1.1";
  # networking.nameservers = [ "1.1.1.1" "8.8.8.8" ];

  # Or use NetworkManager (simpler for homelab):
  networking.networkmanager.enable = true;

  # SSH stays open on the LAN on purpose (openFirewall defaults to true): it is
  # the way in when tailscale is down, and kaleipo has no easy console. Keys
  # only, so that open port cannot be used to guess passwords.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      # With UsePAM, keyboard-interactive still offers a password prompt even
      # when PasswordAuthentication is off.
      KbdInteractiveAuthentication = false;
      AuthenticationMethods = "publickey";
      PermitRootLogin = "no";
    };
  };

  # Ports that Docker publishes (e.g. hdmi-stream-web's 0.0.0.0:8080) are
  # DNAT'd in FORWARD and never reach the nixos-fw INPUT rules. Drop new
  # connections arriving from the physical NICs (en*/wl*) before Docker's own
  # rules see them; tailscale0 and container-initiated traffic are unaffected.
  # The delete-then-insert keeps it idempotent across firewall reloads; Docker
  # creates DOCKER-USER if missing and never flushes it.
  networking.firewall.extraCommands = ''
    for ifc in en+ wl+; do
      ip46tables -N DOCKER-USER 2>/dev/null || true
      ip46tables -D DOCKER-USER -i "$ifc" -m conntrack --ctstate NEW -j DROP 2>/dev/null || true
      ip46tables -I DOCKER-USER -i "$ifc" -m conntrack --ctstate NEW -j DROP
    done
  '';
  networking.firewall.extraStopCommands = ''
    for ifc in en+ wl+; do
      ip46tables -D DOCKER-USER -i "$ifc" -m conntrack --ctstate NEW -j DROP 2>/dev/null || true
    done
  '';

  # User account
  users.users.sheva = {
    isNormalUser = true;
    description = "andreas sheva";
    extraGroups = [ "networkmanager" "wheel" "docker" ];
    shell = pkgs.zsh;
  };

  # zsh is enabled in home manager, but is not recognized if I don't add it here
  programs.zsh.enable = true;

  # Allow unfree packages (needed for some proprietary software)
  nixpkgs.config.allowUnfree = true;

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    download-buffer-size = 524288000;
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data were taken.
  system.stateVersion = "24.11"; # Don't change this after initial install
}
