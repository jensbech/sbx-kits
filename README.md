# sbx-kits

Kits and declarations for [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) (`sbx`).

- `kits/t3code`: [T3 Code](https://github.com/pingdotgg/t3code) on port 3773 in the sandbox.
- `kits/tailscale`: the sandbox as its own tailnet node, serving T3 Code at `https://<sandbox>.<tailnet>.ts.net`. `tailnet help` inside lists its commands.
- `envs/t3-local`, `envs/t3-tailnet`: declarations (host ports 3773, 3774), with Claude on `opus` and `high` effort.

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
| tailscale | `tags` | `tag:warp` (empty: untagged) |
| tailscale | `servePort` | `3773` (empty: serve nothing) |
| tailscale | `hostname` | the sandbox name |
| t3code, tailscale | `version`, `sha256…` | pinned; change together |

## Tailnet policy

Remove the allow-all rule, then:

```json
"tagOwners": { "tag:warp": ["autogroup:admin"] },
"acls": [
  { "action": "accept", "src": ["autogroup:member"], "dst": ["tag:warp:443"] }
]
```

HTTPS needs MagicDNS and HTTPS certificates; without them use port 80. UDP is blocked, so traffic uses Tailscale's relays.

## Development

- After editing `kits/tailscale/tailnet`, run `kits/embed-tailnet.sh`.
- `make check` (`tests/kits.sh`): shellcheck, kit validation, env plans, pinned checksums. CI runs it.
- `make smoke` (`tests/smoke.sh`): end to end on a real sandbox.
