<p align="center">
  <img src="assets/header.svg" alt=".agents" width="100%">
</p>

<p align="center">
  <a href="#install-with-an-ai-agent"><img src="assets/copy-for-llm.svg" alt="Copy for LLM" height="32"></a>
</p>

<p align="center">Personal agent rules for Claude Code and Codex: shared rules, Claude subagents and git approval settings.</p>

| Path | Purpose |
| --- | --- |
| `AGENTS.md` | Shared rules for both tools |
| `CLAUDE.md` | Just `@AGENTS.md`: Claude Code reads `CLAUDE.md`, so it imports the rules |
| `agents/*.md` | Claude subagents: `planner`, `coder`, `reviewer` |
| `claude/settings.json` | Claude permission rules (`ask` for risky git, `deny` for secret files) |
| `codex/git.rules` | Codex rules that ask before risky git commands |

## Install

Manual, nothing is installed for you:

- `AGENTS.md` -> `~/.claude/AGENTS.md` and `~/.codex/AGENTS.md`
- `CLAUDE.md` -> `~/.claude/CLAUDE.md` (Claude Code reads `CLAUDE.md`; it imports `AGENTS.md`)
- `agents/*.md` -> `~/.claude/agents/` (Claude only: Claude is usually the main session that orchestrates the work and launches subagents, and Codex only runs subagents when asked, so they are not ported)
- `claude/settings.json` -> replace the `permissions.ask` and `permissions.deny` lists in `~/.claude/settings.json` with its own, keeping your other settings
- `codex/git.rules` -> `~/.codex/rules/` (replaces an older `git-confirm.rules` if present). Codex reads rules at startup.
- Codex sandbox: add to `~/.codex/config.toml` if missing. It keeps writes inside the project and protects `.git`, while allowing network access:

  ```toml
  approval_policy = "on-request"
  sandbox_mode = "workspace-write"

  [sandbox_workspace_write]
  network_access = true
  ```

### Install with an AI agent

```text
Install or update the agent rules from https://github.com/raulmouzo/.agents in my user configuration, following "Install" in its README.md. Do not clone the repo: read each file from https://raw.githubusercontent.com/raulmouzo/.agents/main/<path>. The files are AGENTS.md, CLAUDE.md, agents/planner.md, agents/coder.md, agents/reviewer.md, claude/settings.json and codex/git.rules. Only install for the tools I have: ~/.claude for Claude Code, ~/.codex for Codex.

This may be an update of an earlier install. Before changing anything, compare every target with the repo and show me the plan: each target file, whether it exists, and the diff against what you would write. Leave out files that already match. Wait for my approval.

Then:
- Back up every existing file you change to <file>.bak.<YYYYMMDD-HHMMSS> next to it.
- Copy AGENTS.md, CLAUDE.md, the three agents and codex/git.rules to their targets.
- In ~/.claude/settings.json, replace the "permissions" "ask" and "deny" lists with the repo's, and keep every other setting.
- Add the Codex sandbox settings to ~/.codex/config.toml only where they are missing, without changing anything else in it.
- If ~/.codex/rules/git-confirm.rules exists, ask me before removing it.
- Do not touch files the repo does not ship, such as other subagents. Do not commit, and do not print any secret you read.

Finish by listing what changed, and verify the Codex rules with:
codex execpolicy check --rules ~/.codex/rules/git.rules -- git commit -m test
```

## Known limits

- Codex cannot ask before reading a file: it can only block reads, with a beta feature that cannot be combined with the `sandbox_mode` setting many Codex setups use. That is why `codex/` has no setting for `.env`; for Codex, the rule in `AGENTS.md` is all there is.
- Codex prefix rules cannot match `git -C <dir> push` or `--force` on any subcommand.
- These rules stop mistakes, not a determined agent. Branch protection on the remote is the real guarantee.
