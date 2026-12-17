[![add-on registry](https://img.shields.io/badge/DDEV-Add--on_Registry-blue)](https://addons.ddev.com)
[![tests](https://github.com/trebormc/ddev-codex/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/trebormc/ddev-codex/actions/workflows/tests.yml?query=branch%3Amain)
[![last commit](https://img.shields.io/github/last-commit/trebormc/ddev-codex)](https://github.com/trebormc/ddev-codex/commits)
[![release](https://img.shields.io/github/v/release/trebormc/ddev-codex)](https://github.com/trebormc/ddev-codex/releases/latest)

# ddev-codex

A DDEV add-on that runs [Codex CLI](https://github.com/openai/codex) (OpenAI's coding agent) in a dedicated container for AI-powered **Drupal** development, next to the Claude Code and OpenCode containers of the same workspace.

> **Part of [DDEV AI Workspace](https://github.com/trebormc/ddev-ai-workspace)** — a modular ecosystem of DDEV add-ons for AI-powered Drupal development.
>
> Created by [Robert Menetray](https://menetray.com) · Sponsored by [DruScan](https://druscan.com)

## What it gives you

- Codex in its own container. It reaches the web container over SSH (`ssh web`), the Playwright container over MCP and Beads through `bd`.
- The same agents, skills and rules as Claude Code and OpenCode, synced by [ddev-agents-sync](https://github.com/trebormc/ddev-agents-sync) and translated to Codex's formats.
- The same git policy (`GIT_ALLOW_COMMIT` / `GIT_ALLOW_OPERATIONS` with the `codex` tool id), enforced by a hook.
- One login shared by every DDEV project.
- `ai-delegate` on the `PATH`, so a session in any harness can hand a task to Codex, and Codex can hand one to the others.

## Quick Start

```bash
ddev add-on get trebormc/ddev-codex
ddev restart
ddev codex login --device-auth   # once, for all projects
ddev codex                       # interactive TUI
```

[ddev-ai-workspace](https://github.com/trebormc/ddev-ai-workspace) installs it by default,
next to Claude Code and OpenCode; its `AI_WORKSPACE_TOOLS` setting picks which of the three
you get. Installed on its own, as above, its dependencies come with it.

## Prerequisites

- DDEV >= v1.24.10
- A ChatGPT plan with Codex access, or an OpenAI API key

## Authentication

Credentials live in `~/.ddev/codex/auth.json` on the host. The container links
`~/.codex/auth.json` to that file. Codex follows the link and writes its updates next to
the target, so a login or a token refresh in one project serves them all.

| Method | How |
|---|---|
| ChatGPT plan, device code | `ddev codex login --device-auth`. Enable device code login in your ChatGPT security settings first |
| ChatGPT plan, existing login | Copy `~/.codex/auth.json` from a machine where you signed in to `~/.ddev/codex/auth.json`. Treat it like a password |
| API key | `printenv OPENAI_API_KEY \| ddev codex login --with-api-key`, or `CODEX_API_KEY=...` in `.ddev/.env.codex` for headless runs |

`ddev codex login status` shows the current state.

## Configuration

Environment variables in `.ddev/.env.codex`:

| Variable | Default | Purpose |
|---|---|---|
| `HOST_CODEX_CONFIG_DIR` | `~/.ddev/codex` | Shared host directory: `auth.json`, optional `config.toml` and `AGENTS.md` |
| `CODEX_VERSION` | `latest` | npm version of `@openai/codex` baked into the image |
| `CODEX_AUTO_UPDATE` | `true` | Update Codex on every container start |
| `CODEX_API_KEY` | unset | API-key auth for `codex exec` |

### Config layers

Codex merges its config layers itself, lowest first:

1. `/etc/codex/config.toml` (system layer). The entrypoint writes it on every start from:
   - the model in `.env.agents` (`CX_MODEL_MAIN`);
   - the baked defaults (`codex-build/config.default.toml`);
   - the Playwright MCP server.
2. `~/.codex/config.toml` (user layer): a copy of `~/.ddev/codex/config.toml` from the host, for all projects.
3. `.codex/config.toml` in the project (project layer).

The baked defaults are:

- `approval_policy = "never"` and `sandbox_mode = "danger-full-access"`. The container is the sandbox: Codex's bubblewrap sandbox needs user namespaces, which an unprivileged container does not provide.
- `check_for_update_on_startup = false`. The entrypoint handles updates.
- `cli_auth_credentials_store = "file"`. There is no keyring in the container.
- `project_doc_fallback_filenames = ["CLAUDE.md"]`. Projects that ship only a `CLAUDE.md` still give Codex their instructions.
- `project_doc_max_bytes = 262144`.
- The project path `/var/www/html` is trusted, so its `AGENTS.md` and `.codex/` load.

### Agents, skills and rules

ddev-agents-sync generates them from the agents repositories. The entrypoint places them
in the system layer:

| Source | In this container |
|---|---|
| `CLAUDE.md` + all `.claude/rules/*.md` | `~/.codex/AGENTS.md` (global instructions). Replaced by `~/.ddev/codex/AGENTS.md` if you create one |
| `.claude/agents/*.md` | `/etc/codex/agents/*.toml`: Codex agent roles, spawned with `spawn_agent` |
| `.claude/skills/` | `/etc/codex/skills/` |
| Git flags | `/etc/codex/hooks.json`: PreToolUse hook. System-layer hooks run without the trust prompt, headless runs included |

Models come from the `CX_MODEL_*` tokens in `.env.agents` (MAIN, GENIUS, SMART, NORMAL,
CHEAP, APPLIER, VISION). An unset token leaves Codex on its default model. List the
available ids with `ddev codex debug models`.

## Commands

| Command | Description |
|---|---|
| `ddev codex` | Interactive TUI |
| `ddev codex tui <title>` | TUI with a custom terminal tab title |
| `ddev codex exec "task"` | Headless run |
| `ddev codex login`, `resume`, `mcp`, `review`, `debug`, ... | Any `codex` subcommand or option is passed through |
| `ddev codex shell` | Bash in the container |
| `ddev codex <command>` | Run any other command in the container |
| `ddev cx ...` | Shortcut for `ddev codex ...` |

In the container shell: `drush`, `composer`, `phpunit`, `phpstan`, `web-exec`, `web-shell` and `bd` run in their own containers over SSH.

## Cross-harness delegation

The other harness containers reach this one as `ssh codex`, and this container reaches
them as `ssh claude-code` and `ssh opencode`. With `AI_DELEGATE_HARNESS=codex` (or the
review or visual role) in `.env.agents`, `ai-delegate` runs the task here with
`codex exec`. See "Cross-Harness Delegation" in the
[ddev-agents-sync](https://github.com/trebormc/ddev-agents-sync) README.

## Desktop notifications (optional)

A `Stop` hook posts "Session finished" to [ai-notify-bridge](https://github.com/trebormc/ai-notify-bridge) on the host when it is running. Codex has no "needs attention" event, and with `approval_policy = "never"` it never waits for approval.

## Multica integration (optional)

The same shared `~/.ddev/multica/.env.multica` that enables the Multica daemon in the
other AI containers enables it here. The runtime is registered as
`Codex DDEV (<project>)`. See the ddev-claude-code README for the full setup.

## Uninstallation

```bash
ddev add-on remove ddev-codex
ddev restart
```

`~/.ddev/codex` on the host is left in place, so your login survives.

## Part of DDEV AI Workspace

| Repository | Description | Relationship |
|------------|-------------|--------------|
| [ddev-ai-workspace](https://github.com/trebormc/ddev-ai-workspace) | Meta add-on that installs the AI development stack with one command. | Workspace |
| [ddev-claude-code](https://github.com/trebormc/ddev-claude-code) | [Claude Code](https://docs.anthropic.com/en/docs/claude-code) CLI container. | Alternative AI tool |
| [ddev-opencode](https://github.com/trebormc/ddev-opencode) | [OpenCode](https://opencode.ai) AI CLI container. | Alternative AI tool |
| [ddev-agents-sync](https://github.com/trebormc/ddev-agents-sync) | Syncs AI agent repositories and translates them for each tool. | Auto-installed dependency |
| [ddev-playwright-mcp](https://github.com/trebormc/ddev-playwright-mcp) | Headless Playwright browser for browser automation and visual testing. | Auto-installed dependency |
| [ddev-beads](https://github.com/trebormc/ddev-beads) | [Beads](https://github.com/steveyegge/beads) git-backed task tracker shared by all AI containers. | Auto-installed dependency |
| [ddev-ai-ssh](https://github.com/trebormc/ddev-ai-ssh) | SSH access to the web container. Generates per-project keys, installs sshd. | Auto-installed dependency |
| [drupal-ai-agents](https://github.com/trebormc/drupal-ai-agents) | 11 agents, 16 rules, 38 skills for Drupal development. | Agent configuration |

## Disclaimer

This project is an independent initiative by [Robert Menetray](https://menetray.com), sponsored by [DruScan](https://druscan.com). It is not affiliated with OpenAI, Anthropic, OpenCode, Beads, Playwright, Microsoft, or DDEV. AI-generated code may contain errors. Always review changes before deploying to production.

## License

Apache-2.0. See [LICENSE](LICENSE).
