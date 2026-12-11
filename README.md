# sbx-kits

Kits and environments for [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/) (`sbx`) that run [T3 Code](https://github.com/pingdotgg/t3code) with Claude inside a sandbox. You need `sbx`, `make` and a Tailscale account.

A **kit** is a plugin for one feature. An **environment** (`envs/`) bundles kits and settings. Your **tailnet** is your private Tailscale network.

| Path | Provides |
| --- | --- |
| `kits/t3code` | T3 Code on port 3773 |
| `kits/tailscale` | The sandbox as a tailnet node serving T3 Code at `https://<sandbox>.<tailnet>.ts.net`. Accepts connections only, unless `reach` names hosts. |
| `kits/git-credentials` | git stores HTTPS credentials for the named hosts. `sbxk git` loads a token into the sandbox. |
| `envs/t3-local` | T3 Code on host port 3773; Claude on `opus`, `high` effort |
| `envs/t3-tailnet` | The same, plus the tailscale and git-credentials kits, on host port 3774 |

## 1. Network (once per machine)

`make network` lets sandboxes reach the internet and blocks your tailnet, your local network and the host:

```bash
sbx policy allow network '**'
sbx policy deny network '100.64.0.0/10,fd7a:115c:a1e0::/48,**.ts.net'   # your tailnet
sbx policy deny network '10.0.0.0/8,172.16.0.0/12,192.168.0.0/16'       # your local network
sbx policy deny network 'localhost,127.0.0.0/8,::1/128'                  # the host
```

When a deny and an allow both match, the deny applies. The sandbox's own `localhost`, Docker, published ports and the MCP gateway keep working. A `reach` host is reachable only through the sandbox's Tailscale connection. `sbx policy log <sandbox>` shows what was blocked.

## 2. Shortcut (optional)

`make alias` adds `sbxk` to your shell config: `~/.zshrc`, `~/.bash_profile` on macOS, or `~/.bashrc` elsewhere. Set `RC=` to use another file, and run `make unalias` to remove it.

## 3. Create a sandbox

With `sbxk`:

```bash
sbxk create my-box                                   # envs/t3-tailnet
sbxk create my-box t3-local --env-arg t3Port=3780    # another declaration and host port
sbxk create my-box --env-arg tags=tag:warp-git --env-arg reach=git.<tailnet>.ts.net
sbxk plan my-box                                     # show what create would do
sbxk login my-box                                    # open the Tailscale link and approve it
sbxk qr my-box                                       # pair a phone over the tailnet
sbxk pair my-box                                     # pair this browser
sbxk git my-box                                      # give git a token for the reach host
sbxk shell my-box
sbxk rm my-box                                       # logs out of the tailnet, then removes the sandbox
```

If the declaration's default port is taken, `sbxk` picks the next free one and prints it. An explicit `t3Port` that is taken is an error.

With plain `sbx`:

```bash
sbx env create --name my-box envs/t3-tailnet   # --env-arg t3Port=3780 for another port
sbx exec -it my-box tailnet                     # log in (approve the link)
sbx exec -it my-box tailnet qr                  # pair a phone over the tailnet
sbx exec my-box t3 auth pairing create --base-dir /home/agent/.t3code --base-url http://localhost:3774   # pair this browser (3774 is the t3Port)
sbx exec -it my-box bash -l
sbx stop my-box
sbx env rm --name my-box envs/t3-tailnet        # logs out of the tailnet, then removes the sandbox
```

Remove sandboxes with `sbx env rm`, not `sbx rm`. Only `env rm` runs the tailnet logout. With `sbx rm`, run `sbx exec my-box tailnet logout` first, or the node stays in your tailnet.

### Without a declaration

```bash
sbx create claude --name my-box -p 3780:3773 \
  --kit-arg claude.model=opus --kit-arg claude.reasoningEffort=high \
  --kit ./kits/t3code --kit ./kits/tailscale
```

### From GitHub

Allow the repo as a kit source once, then reference the kits by URL:

```bash
sbx settings set kit.allowedSources '["docker.io/","dhi.io/","github.com/jensbech/sbx-kits"]'
sbx create claude --name my-box -p 3780:3773 \
  --kit-arg claude.model=opus --kit-arg claude.reasoningEffort=high \
  --kit "git+https://github.com/jensbech/sbx-kits#ref=main&dir=kits/t3code" \
  --kit "git+https://github.com/jensbech/sbx-kits#ref=main&dir=kits/tailscale"
```

If you forked the repo, use your own GitHub account in place of `jensbech`.

The agent is a kit too (`docker.io/sbx/claude:latest`). The environments set its `model` and `reasoningEffort`. With plain `sbx create`, change the model with `--kit-arg claude.model=sonnet`.

## Kit arguments

| Kit | Argument | Default |
| --- | --- | --- |
| claude | `model` | Claude Code's default |
| claude | `reasoningEffort` | Claude Code's default (`low` to `max`, or `auto`) |
| tailscale | `tags` | `tag:warp` (required) |
| tailscale | `servePort` | `3773`. Empty serves nothing. |
| tailscale | `hostname` | The sandbox name |
| tailscale | `reach` | Empty: accept connections only. `forgejo,git.example.ts.net` lets the sandbox connect to those tailnet hosts. |
| git-credentials | `hosts` | Empty. `t3-tailnet` sets it to `reach`. |
| t3code, tailscale | `version`, `sha256…` | Pinned in the kit YAML. Change them together; `make check` verifies them against the publishers. |

Environments take `t3Port`, the host port for T3 Code. `t3-tailnet` also takes `tags` and `reach`.

## Tailnet policy

Your devices can connect to the node, but the node starts no connections of its own. Tailscale denies anything no rule allows, so check that no rule lists `tag:warp` (or `autogroup:tagged`, or `*`) as a source. In the Tailscale admin console, under Access controls, remove any allow-all rule, then add:

```json
"tagOwners": { "tag:warp": ["autogroup:admin"] },
"grants": [
  { "src": ["autogroup:member"], "dst": ["tag:warp"], "ip": ["tcp:443"] }
]
```

Optional: a `tests` entry that Tailscale checks on every policy save. This one fails if a later rule lets sandboxes reach your `tag:service` machines:

```json
"tests": [
  { "src": "tag:warp", "deny": ["tag:service:22", "tag:service:443"] }
]
```

- The node joins with its tag only. Joining as one of your own devices would give it your access.
- Your Tailscale policy is what restricts the node. The agent has `sudo` in the sandbox, and the kit blocks `100.64.0.0/10`, `fd7a:115c:a1e0::/48` and `**.ts.net` through `sbx`'s proxy.
- The grants above allow `tcp:443`. Without HTTPS certificates the node serves plain HTTP on port 80, so allow `tcp:80` instead. UDP is blocked, so traffic goes through Tailscale's relays.

### Reaching one tailnet machine

To let some sandboxes reach one machine, such as a git server at `git.<tailnet>.ts.net`:

1. Add the tags to `tagOwners`: `tag:warp-git` for those sandboxes and `tag:git` for the machine.

   ```json
   "tagOwners": { "tag:warp": ["autogroup:admin"], "tag:warp-git": ["autogroup:admin"], "tag:git": ["autogroup:admin"] }
   ```

2. Add `tag:git` to the machine (admin console: Machines, then ⋯, then Edit ACL tags). If it runs as a Tailscale container, also add it to `--advertise-tags`, or a restart drops it.
3. Allow the traffic. Include `tcp:22` only if the machine serves SSH on its tailnet address:

   ```json
   "grants": [
     { "src": ["autogroup:member"], "dst": ["tag:warp", "tag:warp-git"], "ip": ["tcp:443"] },
     { "src": ["tag:warp-git"], "dst": ["tag:git"], "ip": ["tcp:443", "tcp:22"] }
   ],
   "tests": [
     { "src": "tag:warp-git", "accept": ["tag:git:443"] }
   ]
   ```

4. Create the sandbox with that tag and the machine's full name, then log in:

   ```bash
   sbxk create my-box --env-arg tags=tag:warp-git --env-arg reach=git.<tailnet>.ts.net
   sbxk login my-box
   ```

5. Give git a token for the machine, such as a Forgejo access token with repository access:

   ```bash
   sbxk git my-box
   ```

   The first time, `sbxk` asks for your username and token and saves them in `~/.config/sbx-kits/git-credentials` (mode 600). After that it reuses them for every new sandbox. It loads them into the sandbox with `git credential approve`, so git keeps them in `/home/agent/.git-credentials`. The agent in the sandbox can read the token. To use a new token, delete its line from the file and run `sbxk git` again. With several `reach` hosts, name one: `sbxk git my-box <host>`.

With `reach` set, `tailscaled` serves a SOCKS5 and HTTP proxy on `localhost:1055`. SSH to a `reach` host uses a `ProxyCommand`, and git's HTTP(S) traffic goes through the proxy. Other tools need the proxy set explicitly, for example `curl -x socks5h://localhost:1055`. Policies can't match machines by MagicDNS name, so use a tag or a `hosts` IP.

## Development

- After editing `kits/tailscale/tailnet`, run `kits/embed-tailnet.sh` to copy it into the kit YAML.
- `make check`: shellcheck, kit validation, env plans and pinned checksums. CI runs it.
- `make smoke`: runs `tests/smoke.sh` end to end on a real sandbox.
