{ config, pkgs, lib, ... }:

let
  # Cursor is Electron/Chromium; under Hyprland (an unrecognized desktop env)
  # Chromium can't auto-detect the keyring backend and errors with "An OS keyring
  # couldn't be identified". gnome-keyring IS running and owns org.freedesktop.secrets,
  # so we just have to tell Chromium to use it — same fix as mongodb-compass in
  # home/default.nix. The .desktop files call bare `cursor` (PATH-resolved), so
  # wrapping the package binary fixes both the launcher and the CLI.
  code-cursor = pkgs.symlinkJoin {
    name = "code-cursor-keyring";
    paths = [ pkgs.code-cursor ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      rm "$out/bin/cursor"
      makeWrapper ${pkgs.code-cursor}/bin/cursor "$out/bin/cursor" \
        --add-flags "--password-store=gnome-libsecret"
    '';
  };
in
{
  home.packages = with pkgs; [
    code-cursor
    # claude-code — installed via native installer (~/.local/bin/claude), auto-updates on boot
    opencode
  ];

  # Second Claude Code account (work/Team) lives in ~/.claude-work, selected by
  # CLAUDE_CONFIG_DIR via the `claudew` wrapper in zsh.nix. That dir gets its own
  # login, session history and memory; only the hand-written extensions below are
  # shared, so a skill written once shows up in both accounts.
  #
  # These are out-of-store symlinks because skills are edited by hand (and by
  # Claude) at runtime — a nix store path would be read-only. Dangling until the
  # personal dirs exist, which the activation script below takes care of.
  home.file.".claude-work/skills".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.claude/skills";
  home.file.".claude-work/commands".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.claude/commands";
  home.file.".claude-work/agents".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.claude/agents";

  # User-level instructions, loaded by Claude Code in every project on every
  # host. This is the half that makes the synced scratch folder actually get
  # used — without it we keep writing debug output into /tmp, which is tmpfs
  # and gone on reboot. Both accounts get it.
  #
  # Managed by nix, so it lands read-only; switch to mkOutOfStoreSymlink if you
  # want to hand-edit it.
  home.file.".claude/CLAUDE.md".text = ''
    # Working notes

    Start an investigation in its own directory under the synced tree, so the
    working files and the session travel together to my other machines:

    - personal account -> `~/sync/<topic>/`
    - work account (`claudew`) -> `~/sync-work/<topic>/`

    Both live at the same absolute path on every machine, which is what lets
    `claude --resume` find the session there — the project is keyed to its full
    path. Scratch that has no project of its own goes in `~/sync/scratch/`.

    Use `/tmp` only for genuinely throwaway files within a single session; it is
    tmpfs and gone on reboot.

    Keep the synced tree light: it is for scripts, notes and the output worth
    keeping, not for copies of code or bulk data. Work on code in its real clone
    or worktree outside `~/sync*` and refer to it by path. When a session needs a
    local copy anyway — `git archive` / worktree snapshots, `helm template` or
    other rendered output, downloaded media, datasets — put it in a directory
    named `*.nosync` inside the topic (e.g. `<topic>/src.nosync/`,
    `<topic>/render.nosync/`). Those stay on the machine that made them; anything
    else in the topic is copied to every machine.

    Session transcripts sync the same way, so `claude --resume` on another
    machine picks the conversation back up.

    Anything under `~/sync-work` and the work account's transcripts passes
    through an encrypted sync hub; the personal equivalents do not. Keep work
    material on the work side.

    # Red flag: unexplained changes in a shared git repo — STOP and report

    Some repos I work in are shared, long-lived, and travel by git rather than
    the synced scratch tree above. In any such repo, before you act on it or
    build/deploy from it, check its state. If you find changes that neither of
    us made and that I have not accounted for, STOP and report them before doing
    anything else — do not restore, revert, commit, discard, overwrite, or
    build/deploy on top of them, and do not "fix" them silently. This covers
    uncommitted edits we didn't make (including files truncated to empty),
    commits or a branch / worktree state I don't recognize, and any drift from
    what we expect. Treat deploy and config directories as the highest stakes: a
    surprise change there can silently break a production deploy.

    Reporting means: show me exactly what changed and where, then wait.
    Restoring from HEAD, committing, or re-applying may be the right fix — but
    it's my call, made with the change in front of me, not a silent cleanup. A
    change I can account for (I tell you I just pulled, switched branches, or
    made an edit) is fine — proceed; the rule is for changes with no explanation.

    # Session handoffs (inbox)

    When I say we'll continue later, or on another machine, record it before the
    session ends with `~/sync/bin/inbox` (details: ~/sync/claude-multimachine-setup):
      inbox add "<next step>" --to <host> --session <id> --dir "$PWD"
    Omit --to for any machine, `--to all-others` for every other box; keep work
    handoffs in the work tree (via `claudew`). It then surfaces on the target
    machine at login, on `cd` into the tree, and at session start.

    Every handoff also gets a Google Calendar event on my primary calendar (no
    need to ask; skip only if no Calendar connector is available, and say so):
    on the handoff's due date, else the next working day; 10:00 Europe/Athens,
    30 min, default reminders, no attendees. Title `<ticket>: <next step>`;
    description = the inbox id, where the notes are, and the ticket link. Give
    the inbox item the same date with `--due`, and tell me the event time so I
    can move it.
  '';
  home.file.".claude-work/CLAUDE.md".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.claude/CLAUDE.md";

  home.activation.claude-work = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for d in skills commands agents; do
      mkdir -p "$HOME/.claude/$d"
    done
    mkdir -p "$HOME/sync/scratch"
    mkdir -p "$HOME/.claude-work/projects"
    # settings.json is rewritten in place by /config, and an atomic rewrite would
    # replace a symlink with a real file — so seed a copy once and let the two
    # accounts diverge from there.
    if [ ! -e "$HOME/.claude-work/settings.json" ] && [ -f "$HOME/.claude/settings.json" ]; then
      mkdir -p "$HOME/.claude-work"
      cp "$HOME/.claude/settings.json" "$HOME/.claude-work/settings.json"
    fi
  '';

  home.activation.claude-code = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    STAMP="$HOME/.cache/claude-code-last-update"
    if [ -x "$HOME/.local/bin/claude" ]; then
      NOW=$(date +%s)
      LAST=0
      [ -f "$STAMP" ] && LAST=$(cat "$STAMP" 2>/dev/null || echo 0)
      if [ $(( NOW - LAST )) -gt 86400 ]; then
        mkdir -p "$(dirname "$STAMP")"
        echo "$NOW" > "$STAMP"
        ( "$HOME/.local/bin/claude" update >/dev/null 2>&1 || true ) &
        disown || true
      fi
    fi
  '';
}
