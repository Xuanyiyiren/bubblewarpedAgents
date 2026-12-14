#!/usr/bin/env bash

SCRIPT_PATH="$(realpath "$0")"
MIB=$((1024 * 1024))

SYSTEM_BINDS=(
  --ro-bind /usr /usr
  --ro-bind /lib /lib
  --ro-bind /lib64 /lib64
  --ro-bind /bin /bin
  --ro-bind /etc/resolv.conf /etc/resolv.conf
  --ro-bind /etc/hosts /etc/hosts
  --ro-bind /etc/ssl /etc/ssl
  --ro-bind /etc/ca-certificates /etc/ca-certificates
  --ro-bind /etc/pkcs11 /etc/pkcs11
  --ro-bind /etc/passwd /etc/passwd
  --ro-bind /etc/group /etc/group
  --ro-bind-try /etc/proxychains.conf /etc/proxychains.conf
)

# These overrides must come after the broader system binds they mask.
OVERRIDE_BINDS=(
  --ro-bind /dev/null /usr/bin/sudo
)

# Isolate ~/.cache: sloppy apps dump sensitive/executable files there, risking prompt injection, leaks, or host escape.
mkdir -p "$HOME/.cache-sandbox"

# These paths might not exist.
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
  --ro-bind-try "$HOME/.pi/agent/permission-mode" "$HOME/.pi/agent/permission-mode"
  --ro-bind-try "$HOME/micromamba" "$HOME/micromamba"
  --ro-bind-try "$HOME/vcpkg" "$HOME/vcpkg"
  --bind-try "$HOME/vcpkg/downloads" "$HOME/vcpkg/downloads"
  --bind-try "$HOME/vcpkg/buildtrees" "$HOME/vcpkg/buildtrees"
  --bind-try "$HOME/vcpkg/packages" "$HOME/vcpkg/packages"
  --bind-try "$HOME/vcpkg/installed" "$HOME/vcpkg/installed"
)
PWD_GIT_BIND=(--ro-bind-try "$PWD/.git" "$PWD/.git")

GPU_BINDS=()
for dev in /dev/nvidia[0-9]* /dev/nvidiactl /dev/nvidia-uvm \
           /dev/nvidia-uvm-tools /dev/nvidia-caps; do
  [ -e "$dev" ] && GPU_BINDS+=(--dev-bind-try "$dev" "$dev")
done

# Set BWRAP_SHARE_PID=1 to disable PID isolation (e.g. for host PID-checked services like Houdini hserver).
PID_ARGS=(--unshare-pid)
[ "${BWRAP_SHARE_PID:-0}" = "1" ] && PID_ARGS=()

# --remount-ro / must stay after all mounts: locks the implicit root tmpfs.
exec bwrap \
  "${SYSTEM_BINDS[@]}" \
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
  --remount-ro / \
  --unsetenv DBUS_SESSION_BUS_ADDRESS \
  --unsetenv DBUS_SYSTEM_BUS_ADDRESS \
  --unsetenv SSH_AUTH_SOCK \
  --share-net \
  "${PID_ARGS[@]}" \
  --die-with-parent \
  --chdir "$PWD" \
  pi --perm yolo "$@"
