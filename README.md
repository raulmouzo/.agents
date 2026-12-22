# .agents

Global agent configuration for two harnesses, Claude Code and opencode: a set of shared rules (`AGENTS.md`) and three subagents that split non-trivial work into plan → code → review.

| Agent      | Model                                          | Role                                                                                  | Can edit files |
| ---------- | ---------------------------------------------- | ------------------------------------------------------------------------------------- | -------------- |
| `planner`  | opus in Claude Code; inherited in opencode | Reads code and official docs, returns a plan, library alternatives and open questions | No             |
| `coder`    | sonnet in Claude Code; inherited in opencode   | Implements the plan the user approved, nothing more                                   | Yes            |
| `reviewer` | opus in Claude Code; inherited in opencode     | Checks the result against the plan and `AGENTS.md`, runs typecheck/lint/tests         | No             |

Subagents can't spawn other subagents (the `Agent` tool is disallowed in Claude Code, `task: deny` in opencode), so the main session orchestrates the flow described in `AGENTS.md`.

## Layout

| Path                    | Used by     | Purpose                                                                  |
| ----------------------- | ----------- | ------------------------------------------------------------------------ |
| `AGENTS.md`             | both        | Shared rules                                                             |
| `CLAUDE.md`             | Claude Code | Just `@AGENTS.md`: Claude Code only reads `CLAUDE.md`, so it imports the rules |
| `agents/*.md`           | both        | Subagent prompts (Claude Code frontmatter)                               |
| `settings.json`         | Claude Code | Permission rules merged into `~/.claude/settings.json`                   |
| `opencode/opencode.json`| opencode    | Permissions (config format 1.x, the `permission` object)                 |
| `opencode/agents/*.yml` | opencode    | opencode-only frontmatter for each subagent                              |

## Install

```bash
./install.sh [--target claude|opencode|all] [--skills] [-y|--yes]
```

`--target` defaults to `claude`. `--skills` also installs agent skills (see [Skills](#skills-optional)).

**Claude Code** (`~/.claude`): `AGENTS.md`, `CLAUDE.md` (`@AGENTS.md`) and the subagents. It also merges the permission rules from `settings.json` into `~/.claude/settings.json` (requires `python3`), adding only the missing rules and leaving every other setting untouched.

**opencode** (`${XDG_CONFIG_HOME:-~/.config}/opencode`): `AGENTS.md`, `opencode.json` and the subagents in `agents/`. Each subagent is generated from `opencode/agents/<name>.yml` (frontmatter) plus the body of `agents/<name>.md`. opencode loads `~/.config/opencode/AGENTS.md` first, so no `CLAUDE.md` is needed there.

Notes:

- The opencode agents have no `model`, so they inherit the session model. To pin one locally, set `agent.<name>.model` in your own `opencode.jsonc`, which is loaded after `opencode.json` and wins on conflicts. Provider and model settings are not part of this repo.
- The opencode config uses the 1.x (V1) format (`permission`, `agent`), not the newer V2 format shown in the latest docs.
- Skills in `~/.claude/skills` and `~/.agents/skills` are discovered by opencode natively. To install some, see [Skills (optional)](#skills-optional).
- The script asks before replacing any file that already exists and differs. The old file is kept next to it as `<file>.bak.<YYYYMMDD-HHMMSS>`.

The script asks for confirmation, so it needs an interactive terminal. To run it non-interactively (for example from inside an agent), pass `--yes` to answer yes to every question, including replacing existing files (optional skill groups are the exception, see [Skills](#skills-optional)):

```bash
./install.sh --target all --yes
```

## Skills (optional)

`--skills` installs a set of agent skills after the configuration steps. Without it the script never touches the network.

| Group  | Skill                           | Source                     | Level       | Installer      | License            |
| ------ | ------------------------------- | -------------------------- | ----------- | -------------- | ------------------ |
| Orca   | `orca-cli`, `orchestration`, `orca-computer-use` | Bundled with Orca | recommended | `orca skills install` | Bundled with Orca |
| Orca   | `orca-plugin-authoring`, `orca-linear`, `orca-jira`, `orca-emulator`, `orca-emulator-android` | Bundled with Orca | optional | `orca skills install` | Bundled with Orca |
| Public | `find-skills`                   | `vercel-labs/skills`       | recommended | `npx skills`   | MIT                |
| Public | `vercel-react-best-practices`   | `vercel-labs/agent-skills` | recommended | `npx skills`   | MIT                |
| Public | `vercel-composition-patterns`   | `vercel-labs/agent-skills` | recommended | `npx skills`   | MIT                |
| Public | `web-design-guidelines`         | `vercel-labs/agent-skills` | recommended | `npx skills`   | No license declared |
| Public | `webapp-testing`                | `anthropics/skills`        | optional    | `npx skills`   | Apache-2.0         |
| Public | `mcp-builder`                   | `anthropics/skills`        | optional    | `npx skills`   | Apache-2.0         |

Each Orca group and each public source repo is offered separately. With `--yes`, only the recommended groups are installed and the optional ones are skipped.

Where they land: the shared `~/.agents/skills`, symlinked into `~/.claude/skills`. opencode reads `~/.agents/skills` natively. `--target` selects which agents are set up.

Requirements:

- Orca group: the Orca app (the `orca` CLI is found on `PATH`, in `/Applications/Orca.app` or in `~/Applications/Orca.app`). If missing, that group is skipped.
- Public group: Node >= 22.20 and `npx`. If `npx` is missing, that group is skipped.

Notes:

- The public skills are installed unpinned (latest from GitHub) with `npx skills add`, which overwrites existing copies without a backup.
- Orca skips copies you have modified.
- Telemetry of the `skills` CLI is disabled (`DISABLE_TELEMETRY=1`).
- A failed skills install prints a warning and does not abort the script.

## License

MIT
