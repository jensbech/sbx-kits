# sbx-kits

Kits and declarations for [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) (`sbx`).

- `kits/t3code`: [T3 Code](https://github.com/pingdotgg/t3code) on port 3773 in the sandbox.
- `kits/tailscale`: the sandbox as its own tailnet node, serving T3 Code at `https://<sandbox>.<tailnet>.ts.net`. Inbound-only unless you name hosts in `reach` ([Tailnet policy](#tailnet-policy)). `tailnet help` inside lists its commands.
- `envs/t3-local`, `envs/t3-tailnet`: declarations (host ports 3773, 3774), with Claude on `opus` and `high` effort.

## Network (once per machine)

`sbx` only allows an allowlist of dev services by default. To let agents browse, read docs and pull anything, while keeping every sandbox off what your machine can reach locally, run `make network`, which applies:

```bash
sbx policy allow network '**'
sbx policy deny network '100.64.0.0/10,fd7a:115c:a1e0::/48,**.ts.net'   # your tailnet
sbx policy deny network '10.0.0.0/8,172.16.0.0/12,192.168.0.0/16'       # your local network
sbx policy deny network 'localhost,127.0.0.0/8,::1/128'                  # services on the host (host.docker.internal)
```

A sandbox's own `localhost`, Docker inside it, its published ports and the MCP gateway keep working.

Deny wins, so tailnet hosts named in `reach` still go through the sandbox's own Tailscale connection only. `sbx policy log <sandbox>` shows what was blocked.

## Commands

```bash
sbx env create --name my-box envs/t3-tailnet  # my-box: any sandbox name; --env-arg t3Port=3780 for another host port
sbx exec -it my-box tailnet                    # log in to the tailnet
sbx exec -it my-box tailnet qr                 # pair a phone over the tailnet
sbx exec my-box t3 auth pairing create --base-dir /home/agent/.t3code --base-url http://localhost:3774   # pair this browser
sbx exec -it my-box bash                       # shell
sbx stop my-box
sbx env rm --name my-box envs/t3-tailnet       # logs out of the tailnet, then removes the sandbox
```

From anywhere: `make alias` adds `sbxk` to your shell (`~/.zshrc` or `~/.bashrc`; `RC=` picks another file, `make unalias` removes it), pointing at this checkout:

```bash
sbxk create my-box                                   # envs/t3-tailnet
sbxk create my-box t3-local --env-arg t3Port=3780    # another declaration and host port
sbxk create my-box --env-arg tags=tag:warp-git --env-arg reach=git.<tailnet>.ts.net   # may reach one tailnet host
sbxk login my-box                                    # Tailscale login link
sbxk qr my-box                                       # pair a phone over the tailnet
sbxk pair my-box                                     # pair this browser
sbxk shell my-box
sbxk rm my-box
```

If the declaration's host port is taken, `sbxk` picks the next free one and prints it.

The agent is a kit too: `claude` is `docker.io/sbx/claude:latest`, and the declarations set its `model` and `reasoningEffort` in `kits:`. Override them with `--kit-arg claude.model=sonnet`. Without a declaration:

```bash
sbx create claude --name my-box -p 3780:3773 \
  --kit-arg claude.model=opus --kit-arg claude.reasoningEffort=high \
  --kit ./kits/t3code --kit ./kits/tailscale
```

From GitHub, after allowing the repo as a kit source once:

```bash
sbx settings set kit.allowedSources '["docker.io/","dhi.io/","github.com/jensbech/sbx-kits"]'
sbx create claude --name my-box -p 3780:3773 \
  --kit-arg claude.model=opus --kit-arg claude.reasoningEffort=high \
  --kit "git+https://github.com/jensbech/sbx-kits#ref=main&dir=kits/t3code" \
  --kit "git+https://github.com/jensbech/sbx-kits#ref=main&dir=kits/tailscale"
```

Before a plain `sbx rm`, run `sbx exec my-box tailnet logout`, or the node stays in your tailnet.

## Kit arguments

| Kit | Argument | Default |
| --- | --- | --- |
| claude | `model` | Claude Code's default |
| claude | `reasoningEffort` | Claude Code's default (`low` … `max`, `auto`) |
| tailscale | `tags` | `tag:warp` (required) |
| tailscale | `servePort` | `3773` (empty: serve nothing) |
| tailscale | `hostname` | the sandbox name |
| tailscale | `reach` | empty: inbound only; `forgejo,git.example.ts.net` lets the sandbox connect to those tailnet hosts |
| t3code, tailscale | `version`, `sha256…` | pinned; change together |

## Tailnet policy

The node is inbound-only: your devices reach T3 Code on it, it reaches nothing on the tailnet. Tailscale denies whatever no rule allows, so it's enough that no rule has `tag:warp` (or `autogroup:tagged`, or `*`) as `src`. Remove the allow-all rule, then:

```json
"tagOwners": { "tag:warp": ["autogroup:admin"] },
"grants": [
  { "src": ["autogroup:member"], "dst": ["tag:warp"], "ip": ["tcp:443"] }
]
```

Optional guard: a `tests` entry is checked every time the policy is saved, and the save is refused if it fails. This one stops a later rule from letting sandboxes reach your `tag:service` machines:

```json
"tests": [
  { "src": "tag:warp", "deny": ["tag:service:22", "tag:service:443"] }
]
```

- The node always joins with its tag (never as one of your devices, which would get your access).
- The policy is the boundary: the agent has `sudo` in the sandbox. Beyond it, `tailscaled` runs in userspace mode without a proxy, and the kit denies `100.64.0.0/10`, `fd7a:115c:a1e0::/48` and `*.ts.net` through `sbx`'s proxy.

### Reaching a tailnet machine

To let some sandboxes reach one machine, say a git server at `git.<tailnet>.ts.net`, while the rest stay inbound-only:

1. Add two tags to `tagOwners` and save: `"tag:warp-git"` for those sandboxes, `"tag:git"` for the machine.
2. Give the machine `tag:git` alongside its other tags: in the admin console, Machines → ⋯ → Edit ACL tags. If it runs a Tailscale container, also add the tag to its `--advertise-tags`, or a restart drops it.
3. Allow it in the policy (`tcp:22` only if the machine serves SSH on its tailnet address):

   ```json
   "grants": [
     { "src": ["autogroup:member"], "dst": ["tag:warp", "tag:warp-git"], "ip": ["tcp:443"] },
     { "src": ["tag:warp-git"], "dst": ["tag:git"], "ip": ["tcp:443", "tcp:22"] }
   ],
   "tests": [
     { "src": "tag:warp-git", "accept": ["tag:git:443"] }
   ]
   ```

4. Create the sandbox with that tag and the machine's full name:

   ```bash
   sbxk create my-box --env-arg tags=tag:warp-git --env-arg reach=git.<tailnet>.ts.net
   sbxk login my-box
   ```

`tailscaled` then serves a SOCKS5/HTTP proxy on `localhost:1055` in the sandbox, and SSH and git send the `reach` hosts through it: `git clone https://git.<tailnet>.ts.net/<owner>/<repo>.git`. Other tools need the proxy themselves (`curl -x socks5h://localhost:1055`, or `HTTPS_PROXY=http://localhost:1055`); without it `sbx` blocks them. The kit tells the agent this in its `CLAUDE.md`. Policies can't name machines by MagicDNS name, so use a tag (or a `hosts` IP).

HTTPS needs MagicDNS and HTTPS certificates; without them use port 80. UDP is blocked, so traffic uses Tailscale's relays.

## Development

- After editing `kits/tailscale/tailnet`, run `kits/embed-tailnet.sh`.
- `make check` (`tests/kits.sh`): shellcheck, kit validation, env plans, pinned checksums. CI runs it.
- `make smoke` (`tests/smoke.sh`): end to end on a real sandbox.
