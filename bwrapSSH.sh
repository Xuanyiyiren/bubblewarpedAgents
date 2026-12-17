#!/usr/bin/env bash

GPU_BINDS=()
for dev in /dev/nvidia[0-9]* /dev/nvidiactl /dev/nvidia-modeset /dev/nvidia-uvm \
           /dev/nvidia-uvm-tools /dev/nvidia-caps; do
  [ -e "$dev" ] && GPU_BINDS+=(--dev-bind-try "$dev" "$dev")
done

exec /usr/bin/bwrap \
  --ro-bind / / \
  --tmpfs /run/user \
  --bind /tmp /tmp \
  --bind "$HOME" "$HOME" \
  --tmpfs "$HOME/.ssh" \
  --ro-bind "$HOME/bubblewarpedAgents" "$HOME/bubblewarpedAgents" \
  --ro-bind "$HOME/.zshenv" "$HOME/.zshenv" \
  --ro-bind /dev/null "$HOME/.zshenv.zwc" \
  --proc /proc \
  --dev /dev \
  "${GPU_BINDS[@]}" \
  --die-with-parent \
  -- /usr/bin/zsh -lc -- "$SSH_ORIGINAL_COMMAND"
