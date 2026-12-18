This repository exists because most vibe-coding tools come with permission controls that are far too loose and barely configurable. Instead of waiting for a product that is both pleasant to use and serious about security boundaries, I would rather define those boundaries myself.

The safety of my machine is ultimately my responsibility. This project uses `bubblewrap` to put that principle into practice with a sandbox I can inspect, tune, and trust.

I am not formally trained in computer science or security; this project mostly comes from reading a bit of the `bubblewrap` documentation and using it to build boundaries that make sense for my own machine.

The scripts here are meant to be simple starting points for anyone who needs them; I keep them as minimal as possible, and my own workflow is usually to copy one into the place where I need it and then add any special customization there.

`bwrapPi.sh` intentionally starts `pi-permission-modes` in YOLO mode. Pi's own permission and sandbox layers are not security boundaries here; the enclosing Bubblewrap namespace is.

## Remote commands over SSH

[`bwrapSSH.sh`](bwrapSSH.sh) sandboxes SSH commands sent by a local agent to a remote GPU server under my own account.
Because the server is dedicated to compute, the sandbox is looser than the workstation launchers: it exposes NVIDIA devices and binds `$HOME` and `/tmp` read-write, while hiding `~/.ssh` and mounting `~/bubblewarpedAgents` and `~/.zshenv` read-only.

### Server: `~/.ssh/authorized_keys`

Add a dedicated public key for the agent.
This example assumes `~/bubblewarpedAgents` and `~/.zshenv` exist under `/home/worker`.

```text
restrict,command="exec /usr/bin/bash /home/worker/bubblewarpedAgents/bwrapSSH.sh" ssh-ed25519 AAAA...
```

For the agent key, `sshd` disables PTY allocation and forwarding (`restrict`) and passes the requested command to `bwrapSSH.sh` via `SSH_ORIGINAL_COMMAND`.

### Workstation: `~/.ssh/config`

Give the agent access only to its dedicated key:

```sshconfig
Host gpu-agent
    HostName gpu.example.org
    User worker
    IdentityFile ~/.ssh/id_ed25519_gpu_agent
    IdentitiesOnly yes
    ForwardAgent no
    ClearAllForwardings yes
    ControlPath none
```

`ControlPath none` prevents the agent from reusing an SSH connection authenticated with my login key.

Example:

```sh
ssh gpu-agent 'nvidia-smi'
```

## Reference

- https://github.com/CaptainMcCrank/SandboxedClaudeCode/blob/main/bubblewrap_claude.sh
- https://gist.github.com/zeenix/db16ce70f1147c2ecb061e113b81f320
- https://wiki.archlinux.org/title/Bubblewrap/Examples
- https://github.com/valoq/bwscripts/
- https://github.com/StandingPadAnimations/sandboxing-scripts
