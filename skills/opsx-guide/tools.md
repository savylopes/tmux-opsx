# Tools tmux-opsx relies on

Written by hand: these tools are installed or used by tmux-opsx, but the project
does not ship them. For the project's own skills, scripts and agents see
[reference.md](reference.md).

## openspec

The OpenSpec CLI (`npm i -g @fission-ai/openspec`, installed by `install.sh`).
It holds the changes of a repo in `openspec/changes/<change>/` (proposal,
design, specs, tasks.md) and the accepted specs in `openspec/specs/`.

```sh
openspec list                                  # the open changes of this repo
openspec status --change fix-x                 # what is done and what is left
openspec validate fix-x --strict               # check the change's artifacts
```

## /opsx:propose

OpenSpec's skill (also `openspec-propose`) that writes a new change: proposal,
design, specs and tasks, from a description.

```text
/opsx:propose "add rate limiting to the API"
```

## /opsx:apply

OpenSpec's skill (also `openspec-apply-change`) that works through a change's
tasks.md. In tmux-opsx it runs inside the change window: use
`/opsx-run <change> apply`, not `/opsx:apply` directly.

```text
/opsx-run add-rate-limiting apply
```

## /opsx:archive

OpenSpec's skill (also `openspec-archive-change`) that moves a finished change
to `openspec/changes/archive/` and merges its specs. `/opsx-run <change> land`
runs it after the merge. Only with the user's explicit yes.

```text
/opsx-run add-rate-limiting land
```

Other OpenSpec skills: `/opsx:explore` (think a problem through before a
change), `openspec-*` skill folders for the CLIs without slash commands.

## graphify

A knowledge graph of a repo's code (`graphify-out/graph.json`), used by the
subagents to find the files a task touches before reading code broadly.

```sh
graphify query "where are retries handled?" --graph graphify-out/graph.json --budget 1500
```

## OpenBot

The phone UI (openbot.run, github.com/nightly-labs/openbot; PolyForm
Noncommercial). It runs agents on this machine as the user and pushes to the
OpenBot app on the phone when an agent waits for input or finishes a turn.

- The **relay agent** `opsx` only relays: opsx-notify.sh sends it each push
  through OpenBot's Local scripts API on 127.0.0.1 (`POST /v1/agents/<id>/messages`
  with `curl -H @~/.config/OpenBot/automation/headers`), and the user's answer
  comes back from `GET /v1/agents/<id>/deliveries/<id>`. It needs no tools.
- A **driving agent** (for example `opsx-ops`, with shell access) uses this
  guide to answer "what is waiting for me?" and to pass instructions on.

```sh
opsx notify status        # relay questions waiting for the user, pushes not started
opsx notify test          # one test message to the relay agent, waits for its delivery
openbot status            # the OpenBot server: version, account, state
```

## The expose proxy

Caddy on :443 with a wildcard certificate for `*.<domain>`, set up by
`install.sh --expose-domain <domain>`. `/expose` publishes a local port or a
folder at `https://<name>--<project>.<domain>` behind a login; previews and
/explain pages use it.

```text
/expose 3000              # -> https://3000--<project>.<domain>
```
