#!/usr/bin/env bash

SCRIPT_PATH="$(realpath "$0")"
MIB=$((1024 * 1024))

# Runtime-only OpenCode override. This merges into the normal OpenCode config
# and keeps unrelated existing settings intact.
OPENCODE_CONFIG_CONTENT='{
  "permission": "allow",
  "agent": {
    "build": { "permission": { "*": "allow" } },
    "plan": { "permission": { "*": "allow" } },
    "general": { "permission": { "*": "allow" } },
    "explore": { "permission": { "*": "allow" } },
    "scout": { "permission": { "*": "allow" } },
    "compaction": { "permission": { "*": "allow" } },
    "title": { "permission": { "*": "allow" } },
    "summary": { "permission": { "*": "allow" } }
  }
}'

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

# These paths might not exist.
HOME_BINDS=(
  --bind-try "$HOME/.cache" "$HOME/.cache"
  --ro-bind-try "$HOME/.local" "$HOME/.local"
  --ro-bind-try "$HOME/.npm" "$HOME/.npm"
  --ro-bind-try "$HOME/.agents" "$HOME/.agents"
  --ro-bind-try "$HOME/micromamba" "$HOME/micromamba"
  --ro-bind-try "$HOME/vcpkg" "$HOME/vcpkg"
  --bind-try "$HOME/vcpkg/downloads" "$HOME/vcpkg/downloads"
  --bind-try "$HOME/vcpkg/buildtrees" "$HOME/vcpkg/buildtrees"
  --bind-try "$HOME/vcpkg/packages" "$HOME/vcpkg/packages"
  --bind-try "$HOME/vcpkg/installed" "$HOME/vcpkg/installed"
  --bind-try "$HOME/.config/opencode" "$HOME/.config/opencode"
  --bind-try "$HOME/.local/share/opencode" "$HOME/.local/share/opencode"
  --bind-try "$HOME/.local/state/opencode" "$HOME/.local/state/opencode"
)
REPO_ROOT="$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null || true)"
[ -n "$REPO_ROOT" ] && HOME_BINDS+=(--ro-bind "$REPO_ROOT" "$REPO_ROOT")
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
  --size $((256 * MIB)) --tmpfs "$HOME" \
  "${HOME_BINDS[@]}" \
  --bind "$PWD" "$PWD" \
  "${PWD_GIT_BIND[@]}" \
  --ro-bind "$SCRIPT_PATH" "$SCRIPT_PATH" \
  --proc /proc \
  --dev /dev \
  "${GPU_BINDS[@]}" \
  --bind /tmp /tmp \
  --remount-ro / \
  --unsetenv DBUS_SESSION_BUS_ADDRESS \
  --unsetenv DBUS_SYSTEM_BUS_ADDRESS \
  --unsetenv SSH_AUTH_SOCK \
  --share-net \
  "${PID_ARGS[@]}" \
  --die-with-parent \
  --setenv OPENCODE_CONFIG_CONTENT "$OPENCODE_CONFIG_CONTENT" \
  --chdir "$PWD" \
  opencode "$@"
