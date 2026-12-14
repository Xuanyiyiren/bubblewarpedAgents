#!/usr/bin/env bash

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
  --bind-try "$HOME/.claude" "$HOME/.claude"
  --bind-try "$HOME/.claude.json" "$HOME/.claude.json"
  # Like .git: config that an unwrapped claude on the host would load and execute stays read-only.
  # Missing paths are skipped, so create them on the host first:
  #   mkdir -p ~/.claude/{hooks,commands,agents} && touch ~/.claude/CLAUDE.md
  --ro-bind-try "$HOME/.claude/settings.json" "$HOME/.claude/settings.json"
  --ro-bind-try "$HOME/.claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  --ro-bind-try "$HOME/.claude/hooks" "$HOME/.claude/hooks"
  --ro-bind-try "$HOME/.claude/plugins" "$HOME/.claude/plugins"
  --ro-bind-try "$HOME/.claude/commands" "$HOME/.claude/commands"
  --ro-bind-try "$HOME/.claude/agents" "$HOME/.claude/agents"
  --ro-bind-try "$HOME/.claude/skills" "$HOME/.claude/skills"
  --ro-bind-try "$HOME/.claude/rm-guard" "$HOME/.claude/rm-guard"
  --ro-bind-try "$HOME/.claude/jobs" "$HOME/.claude/jobs"
  --ro-bind-try "$HOME/.claude/daemon" "$HOME/.claude/daemon"
  --ro-bind-try "$HOME/.claude/dev-mods" "$HOME/.claude/dev-mods"
)
[ -d "$HOME/.claude/shell-snapshots" ] && HOME_BINDS+=(--size $((16 * MIB)) --tmpfs "$HOME/.claude/shell-snapshots")
[ -d "$HOME/.claude/session-env" ] && HOME_BINDS+=(--size $((16 * MIB)) --tmpfs "$HOME/.claude/session-env")
PWD_GIT_BIND=(--ro-bind-try "$PWD/.git" "$PWD/.git")
PWD_CLAUDE_BINDS=(
  --ro-bind-try "$PWD/.claude" "$PWD/.claude"
  --ro-bind-try "$PWD/.mcp.json" "$PWD/.mcp.json"
)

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
  "${PWD_CLAUDE_BINDS[@]}" \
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
  claude --dangerously-skip-permissions --settings '{"sandbox":{"enabled":false}}' "$@"
