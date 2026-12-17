#!/usr/bin/env bash
# bwrapPiPaseo.sh: bwrapPiReadAll.sh for Paseo-launched pi.
# Files passed via --extension / --mcp-config are bound read-only after the /tmp bind.
# Paseo state (including worktrees) and worktrees' main repos are shared read-only.

SCRIPT_PATH="$(realpath "$0")"
MIB=$((1024 * 1024))

BASE_BINDS=(
  --ro-bind / /
  --size $((1 * MIB)) --tmpfs /mnt
)

# These overrides must come after the broader filesystem bind they override.
OVERRIDE_BINDS=(
  --ro-bind /dev/null /usr/bin/sudo
  --size $((16 * MIB)) --tmpfs "/run/user/$(id -u)"
  --tmpfs /run/dbus --remount-ro /run/dbus
)

# Isolate ~/.cache: sloppy apps dump sensitive/executable files there, risking prompt injection, leaks, or host escape.
mkdir -p "$HOME/.cache-sandbox"

# The $HOME directory is masked, and only the following paths are bound back in.
HOME_BINDS=(
  --bind "$HOME/.cache-sandbox" "$HOME/.cache"
  --ro-bind-try "$HOME/.local" "$HOME/.local"
  --ro-bind-try "$HOME/.npm" "$HOME/.npm"
  --ro-bind-try "$HOME/.bun" "$HOME/.bun"
  --ro-bind-try "$HOME/.agents" "$HOME/.agents"
  --bind-try "$HOME/.pi" "$HOME/.pi"
  # Like .git: config that an unwrapped pi on the host would load and execute stays read-only.
  # Missing paths are skipped.
  --ro-bind-try "$HOME/.pi/agent/AGENTS.md" "$HOME/.pi/agent/AGENTS.md"
  --ro-bind-try "$HOME/.pi/agent/settings.json" "$HOME/.pi/agent/settings.json"
  --ro-bind-try "$HOME/.pi/agent/models.json" "$HOME/.pi/agent/models.json"
  --ro-bind-try "$HOME/.pi/agent/trust.json" "$HOME/.pi/agent/trust.json"
  --ro-bind-try "$HOME/.pi/agent/npm" "$HOME/.pi/agent/npm"
  --ro-bind-try "$HOME/.pi/agent/git" "$HOME/.pi/agent/git"
  --ro-bind-try "$HOME/.pi/agent/extensions" "$HOME/.pi/agent/extensions"
  --ro-bind-try "$HOME/.pi/agent/skills" "$HOME/.pi/agent/skills"
  --ro-bind-try "$HOME/.pi/agent/prompts" "$HOME/.pi/agent/prompts"
  --ro-bind-try "$HOME/.pi/agent/mcp.json" "$HOME/.pi/agent/mcp.json"
  --ro-bind-try "$HOME/.pi/agent/sandbox.json" "$HOME/.pi/agent/sandbox.json"
  --ro-bind-try "$HOME/micromamba" "$HOME/micromamba"
  --ro-bind-try "$HOME/vcpkg" "$HOME/vcpkg"
  --bind-try "$HOME/vcpkg/downloads" "$HOME/vcpkg/downloads"
  --bind-try "$HOME/vcpkg/buildtrees" "$HOME/vcpkg/buildtrees"
  --bind-try "$HOME/vcpkg/packages" "$HOME/vcpkg/packages"
  --bind-try "$HOME/vcpkg/installed" "$HOME/vcpkg/installed"
)
PWD_GIT_BIND=(--ro-bind-try "$PWD/.git" "$PWD/.git")

# Paseo integration: prepare mounts here; bwrap applies them at the required positions below.
# Share Paseo config, state, and all projects' worktrees read-only.
HOME_BINDS+=(--ro-bind-try "$HOME/.paseo" "$HOME/.paseo")
# Paseo's own credentials stay with the daemon: remote host passwords, relay key, local credential.
for f in hosts.json local-credential daemon-keypair.json; do
  [ -e "$HOME/.paseo/$f" ] && HOME_BINDS+=(--ro-bind /dev/null "$HOME/.paseo/$f")
done

# Worktree gitfiles point into the main repo, which is shared read-only.
if [ -f "$PWD/.git" ]; then
  GIT_COMMON_DIR="$(git -C "$PWD" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"
  if [ -d "$GIT_COMMON_DIR" ]; then
    if [ "$(basename "$GIT_COMMON_DIR")" = ".git" ]; then
      MAIN_REPO="$(dirname "$GIT_COMMON_DIR")"
      HOME_BINDS+=(--ro-bind "$MAIN_REPO" "$MAIN_REPO")
    else
      # A separate Git directory's parent is not necessarily the main repo.
      PWD_GIT_BIND+=(--ro-bind "$GIT_COMMON_DIR" "$GIT_COMMON_DIR")
    fi
  fi
fi

# Files passed by Paseo, e.g. /tmp/paseo-pi-extension-*/paseo-integration.mjs.
# Bind the files themselves (not their directories) and only read-only.
PASEO_BINDS=()
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
  case "${args[i]}" in
    --extension|--mcp-config)
      f="${args[i+1]}"
      [ -f "$f" ] && PASEO_BINDS+=(--ro-bind "$f" "$f")
      ;;
  esac
done

GPU_BINDS=()
for dev in /dev/nvidia[0-9]* /dev/nvidiactl /dev/nvidia-uvm \
           /dev/nvidia-uvm-tools /dev/nvidia-caps; do
  [ -e "$dev" ] && GPU_BINDS+=(--dev-bind-try "$dev" "$dev")
done

# Set BWRAP_SHARE_PID=1 to disable PID isolation (e.g. for host PID-checked services like Houdini hserver).
PID_ARGS=(--unshare-pid)
[ "${BWRAP_SHARE_PID:-0}" = "1" ] && PID_ARGS=()

exec bwrap \
  "${BASE_BINDS[@]}" \
  "${OVERRIDE_BINDS[@]}" \
  --bind /tmp /tmp \
  --size $((256 * MIB)) --tmpfs "$HOME" \
  "${HOME_BINDS[@]}" \
  --bind "$PWD" "$PWD" \
  "${PWD_GIT_BIND[@]}" \
  --ro-bind "$SCRIPT_PATH" "$SCRIPT_PATH" \
  --proc /proc \
  --dev /dev \
  "${GPU_BINDS[@]}" \
  "${PASEO_BINDS[@]}" \
  --unsetenv DBUS_SESSION_BUS_ADDRESS \
  --unsetenv DBUS_SYSTEM_BUS_ADDRESS \
  --unsetenv SSH_AUTH_SOCK \
  --share-net \
  "${PID_ARGS[@]}" \
  --die-with-parent \
  --chdir "$PWD" \
  pi --no-sandbox "$@"
