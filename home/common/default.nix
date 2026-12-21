{
    imports = [
        ./git.nix
        ./ssh.nix
        ./fzf.nix
        ./zsh.nix
        ./atuin.nix
        ./starship.nix
        ./terminal.nix
        ./kitty-kittens.nix  # AI-powered terminal kittens
        ./go.nix
        ./kube.nix
        ./docker.nix
        ./hyprland.nix
        ./hyprland-theme.nix
        # ./swww.nix  # Disabled - DMS handles wallpapers
        # ./wlogout.nix  # Disabled - DMS handles power menu
        ./vscode-plugins.nix
        ./neovim.nix
        ./ai.nix
        ./inbox-ui.nix  # inbox web UI on 127.0.0.1:8765
        ./ansible.nix
        # ./hyprpanel.nix  # Disabled - replaced by DMS (Dank Material Shell)
        ./dms  # DMS (Dank Material Shell) configuration
        ./nixos-wallpapers.nix
    ];
}