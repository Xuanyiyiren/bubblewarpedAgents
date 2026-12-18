#!/usr/bin/env bash
# bwrapAgyPaseo.sh: bwrapAgyReadAll.sh for Paseo-launched agy.
# Paseo passes MCP servers over ACP JSON-RPC, so no /tmp config files need binding.
# Sessions start with --dangerously-skip-permissions since the enclosing bwrap is the boundary.
# Paseo state (including worktrees) and worktrees' main repos are shared read-only.
# Configure with extends: "antigravity", not "acp": Paseo's generic ACP client serves terminal/fs
# RPCs on the host, letting the sandbox delegate execution back; the antigravity provider does not.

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
  --ro-bind-try "$HOME/micromamba" "$HOME/micromamba"
  --ro-bind-try "$HOME/vcpkg" "$HOME/vcpkg"
  --bind-try "$HOME/vcpkg/downloads" "$HOME/vcpkg/downloads"
  --bind-try "$HOME/vcpkg/buildtrees" "$HOME/vcpkg/buildtrees"
  --bind-try "$HOME/vcpkg/packages" "$HOME/vcpkg/packages"
  --bind-try "$HOME/vcpkg/installed" "$HOME/vcpkg/installed"
  --bind-try "$HOME/.gemini/antigravity-cli" "$HOME/.gemini/antigravity-cli"
)
# agy prepends bin/ to PATH for its agentapi shim; keep it ephemeral so the host PATH can't be hijacked.
[ -d "$HOME/.gemini/antigravity-cli" ] && HOME_BINDS+=(--size $((32 * MIB)) --tmpfs "$HOME/.gemini/antigravity-cli/bin")
# Like .git: config that an unwrapped agy on the host would load and execute stays read-only.
# settings.json is bound as a copy that also turns off agy's terminal sandbox (redundant inside bwrap; agy acp ignores --settings).
if [ -f "$HOME/.gemini/antigravity-cli/settings.json" ]; then
  exec 3< <(jq '.enableTerminalSandbox = false' "$HOME/.gemini/antigravity-cli/settings.json")
  HOME_BINDS+=(--ro-bind-data 3 "$HOME/.gemini/antigravity-cli/settings.json")
fi
HOME_BINDS+=(
  --ro-bind-try "$HOME/.gemini/antigravity-cli/builtin" "$HOME/.gemini/antigravity-cli/builtin"
  # Keeping ~/.gemini/config read-only as a whole also prevents creating hooks.json or plugins/.
  --ro-bind-try "$HOME/.gemini/config" "$HOME/.gemini/config"
)
PWD_GIT_BIND=(--ro-bind-try "$PWD/.git" "$PWD/.git")
PWD_AGY_BINDS=(
  --ro-bind-try "$PWD/.agents" "$PWD/.agents"
  --ro-bind-try "$PWD/.agent" "$PWD/.agent"
  --ro-bind-try "$PWD/_agents" "$PWD/_agents"
  --ro-bind-try "$PWD/_agent" "$PWD/_agent"
)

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
  "${PWD_AGY_BINDS[@]}" \
  --ro-bind "$SCRIPT_PATH" "$SCRIPT_PATH" \
  --proc /proc \
  --dev /dev \
  "${GPU_BINDS[@]}" \
  --unsetenv DBUS_SESSION_BUS_ADDRESS \
  --unsetenv DBUS_SYSTEM_BUS_ADDRESS \
  --unsetenv SSH_AUTH_SOCK \
  --share-net \
  "${PID_ARGS[@]}" \
  --die-with-parent \
  --chdir "$PWD" \
  agy --dangerously-skip-permissions "$@"
