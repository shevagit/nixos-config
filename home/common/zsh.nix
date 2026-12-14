{ pkgs, ... }:{
 programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    shellAliases = {
      ll = "ls -lash";
      l = "ls -lh";
      k  = "kubectl";
      kns = "kubens";
      kgi = "kubectl get ingress";
      kgir = "kubectl get ingressroute";
      kctx = "kubectx";
      kkctx = "kubie ctx";  # kubie context switcher (isolated per terminal)
      kkns = "kubie ns";    # kubie namespace switcher
      kaccount = "kubectl get pods --context us-e2 -n production -w | grep -E '^account-[^-]+-[^-]+$'";
      kwebsite = "kubectl get pods --context us-e1 -n production -w | grep -E '^website-[^-]+-[^-]+$'";
      du = "du -hsc";
      rm = "rm -i";
      gp = "git pull";
      gs = "git status";
      gd = "git diff";
    };

    history.size = 10000;
    history.ignoreAllDups = true;
    history.path = "$HOME/.zsh_history";
    history.ignorePatterns = [ "rm *" ];
    # Add paths in PATH
    initContent = ''
      # ~/sync/bin is Syncthing-replicated to the other machines, so a helper
      # script written here is runnable everywhere within seconds — no rebuild,
      # no commit. Syncthing preserves the executable bit, so chmod +x travels
      # with it. Use `#!/usr/bin/env bash`: NixOS has no /bin/bash.
      # Scripts worth versioning belong in the repo instead, not here.
      # Every synced folder (~/sync, ~/sync-*) may carry its own bin/; the
      # (N/) qualifier adds only the ones that exist on this host.
      path=($HOME/bin $HOME/.local/bin $HOME/sync{,-*}/bin(N/) $path)
      export PATH
      export KUBE_EDITOR=nvim
      export EDITOR=nvim

      if command -v mise >/dev/null 2>&1; then
        eval "$(mise activate zsh)"
      fi

      # Claude Code: personal account uses the default ~/.claude; `claudew`
      # runs the work (Team) account out of ~/.claude-work. CLAUDE_CONFIG_DIR
      # isolates login, history and memory, so both can run at the same time
      # in different terminals. Shared skills/commands/agents are symlinked
      # into ~/.claude-work by home/common/ai.nix.
      #
      # Both wrappers prompt for a session name. `--name` is written into the
      # session transcript, and transcripts sync between machines, so a named
      # session is one that can actually be found in `claude --resume` from
      # simos days later. Unnamed sessions are the ones that get lost.

      # True only for a fresh interactive session that has no name yet.
      function _claude_wants_name {
        local a
        for a in "$@"; do
          case "$a" in
            -n|--name|--name=*)              return 1 ;;  # already named
            -r|--resume|--resume=*|-c|--continue) return 1 ;;  # keeps its name
            -p|--print)                      return 1 ;;  # scripted
            -h|--help|-v|--version)          return 1 ;;
            --from-pr|--from-pr=*|--cloud|--cloud=*) return 1 ;;
          esac
        done
        # Subcommands are not sessions.
        case "''${1:-}" in
          agents|attach|auth|auto-mode|doctor|gateway|import|install|kill|logs|mcp|plugin|plugins|project|respawn|rm|setup-token|stop|ultrareview|update|upgrade) return 1 ;;
        esac
        # Never prompt without a terminal, so pipes and scripts are unaffected.
        [[ -t 0 && -t 1 ]] || return 1
        return 0
      }

      function _claude_launch {
        local cfgdir="$1"; shift
        local -a pre=()
        if _claude_wants_name "$@"; then
          local fallback="''${PWD:t}-$(date +%m%d-%H%M)"
          local name
          read "name?Session name [''${fallback}]: "
          [[ -z "$name" ]] && name="$fallback"
          pre=(--name "$name")
        fi
        if [[ -n "$cfgdir" ]]; then
          CLAUDE_CONFIG_DIR="$cfgdir" command claude "''${pre[@]}" "$@"
        else
          command claude "''${pre[@]}" "$@"
        fi
      }

      function claude  { _claude_launch "" "$@"; }
      function claudew { _claude_launch "$HOME/.claude-work" "$@"; }

      # Investigation launchers: make a synced topic dir, cd into it, and start a
      # session whose --name matches the dir — so the working files, the transcript,
      # and the `claude --resume` entry all share ONE identifier and travel between
      # machines. Plain `claude` / `claudew` above are untouched.
      #   claude-investigate  <topic>  -> ~/sync/<slug>       (personal account)
      #   claudew-investigate <topic>  -> ~/sync-work/<slug>  (work account)
      # The dir name and the session name are both the slug, so on another host:
      #   cd ~/sync-work/<slug> && claudew --resume
      function _claude_investigate {
        local cfgdir="$1" base="$2"; shift 2
        if [[ -z "$*" ]]; then
          print -u2 "usage: (claude|claudew)-investigate <topic>  — makes <base>/<slug>, starts a session named <slug> there"
          return 1
        fi
        # slugify all args: lowercase, spaces/underscores -> '-', drop the rest,
        # collapse repeats, trim leading/trailing dashes.
        local slug="''${(L)*}"
        slug="''${slug//[ _]/-}"
        slug="''${slug//[^a-z0-9-]/}"
        while [[ "$slug" == *--* ]]; do slug="''${slug//--/-}"; done
        slug="''${slug#-}"; slug="''${slug%-}"
        if [[ -z "$slug" ]]; then
          print -u2 "investigate: name is empty after slugifying; pick another"
          return 1
        fi
        local dir="''${base}/''${slug}"
        mkdir -p "$dir" || return 1
        cd "$dir" || return 1
        # Reuse the normal launcher. --name pins the session name to the dir name
        # and skips _claude_launch's interactive name prompt; the trailing prompt
        # is the first message, so the session actually persists (Claude Code never
        # saves a session you exit with zero messages) and Claude seeds ./CLAUDE.md
        # on launch.
        _claude_launch "$cfgdir" --name "$slug" "Starting investigation $slug. Create ./CLAUDE.md (title, today's date, one-line context placeholder), then ask me what this investigation is about."
      }
      function claude-investigate  { _claude_investigate ""                  "$HOME/sync"      "$@"; }
      function claudew-investigate { _claude_investigate "$HOME/.claude-work" "$HOME/sync-work" "$@"; }

      # kubie start
      function kubie_kitty_bg() {
        # Only attempt kitty remote control when actually inside kitty —
        # in a TTY the call blocks for ~20s per prompt trying to find a socket.
        [[ -z "$KITTY_WINDOW_ID" ]] && return
        if [[ -n "$KUBIE_ACTIVE" ]]; then
          kitty @ set-colors background=#4a0e0e 2>/dev/null
        else
          kitty @ set-colors background=#282a36 2>/dev/null
        fi
      }

      precmd_functions+=(kubie_kitty_bg)

      kubie_kitty_bg
      # kubie end

      # Source secrets from gitignored file
      if [ -f "$HOME/.config/secrets.env" ]; then
        source "$HOME/.config/secrets.env"
      fi

      # zoxide init
      eval "$(zoxide init zsh)"

      # inbox (~/sync/bin/inbox): surface reminders/handoffs for this host.
      # Silent when nothing is pending, so no noise on a clean machine.
      autoload -Uz add-zsh-hook
      # (a) once per boot (XDG_RUNTIME_DIR is tmpfs): one-line count + notify.
      if [[ -o interactive && -n "$commands[inbox]" ]]; then
        _inbox_flag="''${XDG_RUNTIME_DIR:-/tmp}/.inbox-greeted"
        if [[ ! -e "$_inbox_flag" ]]; then
          : > "$_inbox_flag"
          inbox check-all --notify 2>/dev/null
        fi
        unset _inbox_flag
      fi
      # (b) on entering ~/sync / ~/sync-work: that tree's items once (debounced).
      _inbox_chpwd() {
        [[ -n "$commands[inbox]" ]] || return
        local t
        case "$PWD" in
          "$HOME"/sync-work|"$HOME"/sync-work/*) t=work ;;
          "$HOME"/sync|"$HOME"/sync/*)           t=personal ;;
          *) _INBOX_LAST_TREE=""; return ;;
        esac
        if [[ "$t" != "''${_INBOX_LAST_TREE:-}" ]]; then
          _INBOX_LAST_TREE="$t"
          inbox check --tree "$t" 2>/dev/null
        fi
      }
      add-zsh-hook chpwd _inbox_chpwd

      # Key bindings for better navigation
      bindkey "^[[1;5D" backward-word      # Ctrl + Left Arrow
      bindkey "^[[1;5C" forward-word       # Ctrl + Right Arrow
      bindkey "^[[3;5~" kill-word          # Ctrl + Delete
      bindkey "^H" backward-kill-word      # Ctrl + Backspace
      bindkey "^[^?" backward-kill-word    # Alt + Backspace (most terminals)
      bindkey "^[\b" backward-kill-word    # Alt + Backspace (alternative binding)

      # getnix-index
      function getnixindexdb {
        local _index="index-$(uname -m | sed 's/^arm64$/aarch64/')-$(uname | tr A-Z a-z)"
        local _cache=~/.cache/nix-index
        local _file=''${_cache}/files
        test -d ''${_cache} || mkdir -p ''${_cache}
        curl -s -L -R -o ''${_file} -z ''${_file} \
          "https://github.com/Mic92/nix-index-database/releases/latest/download/''${_index}"
      }
      
      function kwide {
        kubectl $@ -o wide
      }

      function ktail {
        local _app=$1; shift
        kubectl logs --prefix -f -l app=''${_app} $@ | \
          grep -E -v 'health|metrics'
      }

      function kcopy {
        local src=$1
        local dest_or_app=$2
        local dest_path=''${3:-/tmp}
        
        if [[ -z "$src" ]] || [[ -z "$dest_or_app" ]]; then
          echo "Usage:"
          echo "  kcopy <local-file> <service> [remote-path]     # Copy TO pod"
          echo "  kcopy <service>:<remote-file> <local-path>     # Copy FROM pod"
          echo ""
          echo "Examples:"
          echo "  kcopy file.log myservice           # Copy to /tmp in pod"
          echo "  kcopy file.log myservice /app/     # Copy to /app/ in pod"
          echo "  kcopy myservice:/tmp/log.txt ./    # Copy from pod to local"
          return 1
        fi
        
        if [[ "$src" == *:* ]]; then
          local app="''${src%%:*}"
          local remote_path="''${src#*:}"
          local local_path="$dest_or_app"
          
          local pod=$(kubectl get pods -l app="$app" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
          
          if [[ -z "$pod" ]]; then
            echo "No pod found for app=$app"
            return 1
          fi
          
          echo "Copying from $pod:$remote_path to $local_path"
          kubectl cp "$pod:$remote_path" "$local_path"
        else
          local app="$dest_or_app"
          
          local pod=$(kubectl get pods -l app="$app" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
          
          if [[ -z "$pod" ]]; then
            echo "No pod found for app=$app"
            return 1
          fi
          
          echo "Copying $src to $pod:$dest_path"
          kubectl cp "$src" "$pod:$dest_path"
        fi
        
        echo -n "Exec into $pod? [y/N] "
        read -r response
        if [[ "$response" =~ ^[Yy]$ ]]; then
          kubectl exec -it "$pod" -- /bin/sh
        fi
      }

      function kgp {
        # 1) Watch mode shortcut: kgp -w [extra kubectl args...]
        if [[ "$1" == "-w" || "$1" == "--watch" ]]; then
          shift
          kubectl get pods -w "$@"
          return
        fi

        # 2) Regex mode + legacy behavior
        local pattern="''${1:-}"
        shift 2>/dev/null || true

        # optional --all to print all matches
        local mode=""
        if [[ "''${1:-}" == "--all" ]]; then
          mode="--all"
          shift
        fi

        # any remaining args are passed to "kubectl get pods ..."
        local extra_args=("$@")

        # No args → plain get pods (preserves your original behavior)
        if [[ -z "$pattern" ]]; then
          kubectl get pods "''${extra_args[@]}"
          return
        fi

        # Fetch pod names (respecting any extra args like -n, -A, -l, etc.)
        local pods
        IFS=' ' read -r -A pods <<< "$(kubectl get pods "''${extra_args[@]}" -o jsonpath='{.items[*].metadata.name}')"

        local matches=()
        for p in "''${pods[@]}"; do
          if [[ $p =~ $pattern ]]; then
            matches+=("$p")
          fi
        done

        if (( ''${#matches[@]} == 0 )); then
          echo "No pods match regex: $pattern"
          return 1
        fi

        if [[ "$mode" == "--all" ]]; then
          printf "%s\n" "''${matches[@]}"
          return
        fi

        # Default: first match (zsh arrays are 1-indexed)
        echo "''${matches[1]}"
      }

      typeset -A KUBE_GROUPS=(
        [all]="asia-se1 sa-br1 eu-w3 eu-w4 me-c2 us-e1 us-e2"
        [emea]="eu-w3 eu-w4 me-c2"
        [us]="us-e1 us-e2"
        [apac]="asia-se1 sa-br1"
      )

      function krun {
        local parallel=0 assume_yes=0 ns="" contexts=() nsflag=()

        # print help if no args
        if [[ $# -eq 0 ]]; then
          echo ""
          echo "Usage: krun [options] [kubectl command...]"
          echo ""
          echo "Options:"
          echo "  --all                Run on all contexts"
          echo "  --group <name>       Run on a predefined group (see below)"
          echo "  --contexts \"c1 c2\"   Run on specific contexts"
          echo "  -P, --parallel       Run all contexts in parallel"
          echo "  -n, --namespace NS   Specify namespace for all contexts"
          echo "  -y, --yes            Skip confirmation for mutating commands"
          echo ""
          echo "Options must come before --; everything after -- goes to kubectl."
          echo ""
          echo "Available context groups:"
          for group in "''${(k)KUBE_GROUPS[@]}"; do
            echo "  $group: ''${KUBE_GROUPS[$group]}"
          done
          echo ""
          echo "Current kube contexts:"
          kubectl config get-contexts -o name | sed 's/^/  /'
          echo ""
          echo "Examples:"
          echo "  krun --all -- get pods -A"
          echo "  krun --group us -P -- rollout restart deploy/myapp -n production"
          echo "  krun --contexts \"us-e1 eu-w4\" -- get nodes -o wide"
          echo ""
          return 0
        fi

        # parse flags
        while (( $# )); do
          case "$1" in
            --all)        contexts=(''${=KUBE_GROUPS[all]}); shift ;;
            --group)      contexts=(''${=KUBE_GROUPS[$2]}); shift 2 ;;
            --contexts)   contexts=(''${=2}); shift 2 ;;
            -P|--parallel) parallel=1; shift ;;
            -n|--namespace) ns="$2"; shift 2 ;;
            -y|--yes)     assume_yes=1; shift ;;
            --) shift; break ;;
            *)  break ;;
          esac
        done

        local cmd=("$@")
        # build namespace flag as an array; zsh does not word-split unquoted
        # expansions, so ''${ns:+--namespace "$ns"} would be a single argument
        [[ -n "$ns" ]] && nsflag=(--namespace "$ns")

        # default: current context only
        (( ''${#contexts} == 0 )) && contexts=($(kubectl config current-context))

        # safety prompt for mutating ops (unless user passed -y)
        if (( ! assume_yes )); then
          if [[ " ''${cmd[*]} " =~ "( apply | delete | scale | rollout | cordon | drain )" ]]; then
            echo "About to run on ''${#contexts} context(s): ''${contexts[*]}"
            read "REPLY?Continue? [y/N] "; [[ $REPLY =~ ^[Yy]$ ]] || return 1
          fi
        fi

        local pids=() rc=0
        for ctx in "''${contexts[@]}"; do
          if (( parallel )); then
            (
              echo ">>> [$ctx] kubectl ''${cmd[*]}"
              kubectl --context "$ctx" "''${nsflag[@]}" "''${cmd[@]}" \
                | sed -e "s/^/[$ctx] /"
              exit ''${pipestatus[1]}
            ) & pids+=($!)
          else
            echo ">>> [$ctx] kubectl ''${cmd[*]}"
            kubectl --context "$ctx" "''${nsflag[@]}" "''${cmd[@]}" \
              | sed -e "s/^/[$ctx] /"
            (( ''${pipestatus[1]} )) && rc=1
          fi
        done

        if (( parallel )); then
          for pid in "''${pids[@]}"; do wait "$pid" || rc=1; done
        fi
        return $rc
      }
    '';
  };
}
