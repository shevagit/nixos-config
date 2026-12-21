# inbox web UI (~/sync/bin/inbox serve) on http://127.0.0.1:8765, always on.
# The script itself is synced via ~/sync/bin (not nix-managed); this only runs it.
# Loopback only; the script checks the Host header and a per-run CSRF token.
# Open it: `inbox serve --open` (just opens the browser when it is already running).
{ pkgs, ... }:
{
  systemd.user.services.inbox-ui = {
    Unit = {
      Description = "inbox web UI (127.0.0.1:8765)";
      ConditionPathExists = "%h/sync/bin/inbox";
    };
    Service = {
      ExecStart = "${pkgs.python3}/bin/python3 %h/sync/bin/inbox serve --port 8765";
      # `date` (GNU) parses relative due dates like "monday".
      Environment = "PATH=${pkgs.coreutils}/bin";
      Restart = "on-failure";
      RestartSec = 10;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
