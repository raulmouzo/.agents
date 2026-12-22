#!/usr/bin/env bash
# Installs the shared agent configuration for Claude Code and/or opencode.
#
# claude target (default), into ~/.claude:
#   AGENTS.md, CLAUDE.md (just "@AGENTS.md") and agents/*.md. Also merges the
#   permission rules in settings.json into ~/.claude/settings.json (requires
#   python3), leaving every other setting untouched.
# opencode target, into ${XDG_CONFIG_HOME:-~/.config}/opencode:
#   AGENTS.md, opencode.json and agents/*.md, generated from agents/*.md plus
#   the opencode frontmatter in opencode/agents/*.yml.
#
# If a destination already exists and differs, asks before replacing it; the
# old file is kept as <file>.bak.<YYYYMMDD-HHMMSS>.
#
# With --skills it also installs agent skills (the Orca skills through the orca
# CLI, public skills through npx skills). This is the only step that uses the
# network.
#
# Usage: ./install.sh [--target claude|opencode|all] [--skills] [-y|--yes]
#   --target T  What to install (default: claude).
#   --skills    Also install agent skills (downloads from GitHub/npm).
#   -y, --yes   Answer yes to recommended questions and no to optional ones
#               (for non-interactive runs).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="${HOME}/.claude"
OC_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/opencode"
ASSUME_YES=false
HARNESS="claude"
INSTALL_SKILLS=false

# Skills installed with --skills. Base ones are offered as recommended,
# optional ones are offered separately (and skipped by --yes).
ORCA_BASE=(orca-cli orchestration orca-computer-use)
ORCA_OPTIONAL=(orca-plugin-authoring orca-linear orca-jira orca-emulator orca-emulator-android)
# Public skills, one "owner/repo skill..." entry per source repo (skill names
# are the frontmatter names that `skills add -s` matches).
PUBLIC_BASE=(
  "vercel-labs/skills find-skills"
  "vercel-labs/agent-skills vercel-react-best-practices web-design-guidelines vercel-composition-patterns"
)
PUBLIC_OPTIONAL=(
  "anthropics/skills webapp-testing mcp-builder"
)

usage() {
  echo "Usage: $0 [--target claude|opencode|all] [--skills] [-y|--yes]" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes) ASSUME_YES=true; shift ;;
    --skills) INSTALL_SKILLS=true; shift ;;
    --target)
      [[ $# -ge 2 ]] || usage
      HARNESS="$2"; shift 2 ;;
    --target=*) HARNESS="${1#--target=}"; shift ;;
    *) usage ;;
  esac
done

case "$HARNESS" in
  claude|opencode|all) ;;
  *) usage ;;
esac

# confirm <question>: succeeds if the user answers yes (or --yes was given).
confirm() {
  local answer=""
  if [[ "$ASSUME_YES" == true ]]; then
    echo "$1 [y/N] y (--yes)"
    return 0
  fi
  read -r -p "$1 [y/N] " answer || true
  [[ "$answer" =~ ^[Yy]$ ]]
}

# offer <true|false> <question>: like confirm, but with --yes it answers yes
# only when the first argument says the item is recommended.
offer() {
  local recommended="$1" answer=""
  if [[ "$ASSUME_YES" == true ]]; then
    if [[ "$recommended" == true ]]; then
      echo "$2 [y/N] y (--yes: recommended)"
      return 0
    fi
    echo "$2 [y/N] n (--yes: optional)"
    return 1
  fi
  read -r -p "$2 [y/N] " answer || true
  [[ "$answer" =~ ^[Yy]$ ]]
}

install_file() {
  local src="$1" dest="$2"
  if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ ! -L "$dest" ]] && cmp -s "$src" "$dest"; then
      echo "Up to date ${dest}"
      return
    fi
    if ! confirm "${dest} already exists. Replace it?"; then
      echo "Skipped ${dest}"
      return
    fi
    mv "$dest" "${dest}.bak.$(date +%Y%m%d-%H%M%S)"
  fi
  cp "$src" "$dest"
  echo "Copied ${dest}"
}

# permissions_py <check|apply> <src> <dest>
# check: prints the rules in <src> that are missing from <dest>.
# apply: appends those rules to <dest>, creating it if needed.
permissions_py() {
  python3 - "$@" <<'PY'
import json, os, sys

mode, src, dest = sys.argv[1:4]
with open(src) as f:
    wanted = json.load(f)["permissions"]
settings = {}
if os.path.exists(dest):
    with open(dest) as f:
        settings = json.load(f)
perms = settings.setdefault("permissions", {})
missing = [(kind, rule) for kind, rules in wanted.items()
           for rule in rules if rule not in perms.get(kind, [])]

if mode == "check":
    for kind, rule in missing:
        print(f"  {kind}: {rule}")
else:
    for kind, rule in missing:
        perms.setdefault(kind, []).append(rule)
    output = json.dumps(settings, indent=2, ensure_ascii=False) + "\n"
    with open(dest, "w") as f:
        f.write(output)
PY
}

merge_permissions() {
  local src="${REPO}/settings.json" dest="${CLAUDE_DIR}/settings.json" missing
  if ! command -v python3 >/dev/null; then
    echo "python3 not found: skipped permissions in ${dest}"
    return
  fi
  missing="$(permissions_py check "$src" "$dest")"
  if [[ -z "$missing" ]]; then
    echo "Up to date ${dest} (permissions)"
    return
  fi
  echo "These permission rules will be added to ${dest}:"
  echo "$missing"
  if ! confirm "Add them?"; then
    echo "Skipped permissions in ${dest}"
    return
  fi
  permissions_py apply "$src" "$dest"
  echo "Merged permissions into ${dest}"
}

# build_opencode_agent <name> <dest>: frontmatter from opencode/agents/<name>.yml
# followed by the body of agents/<name>.md (its own frontmatter stripped).
build_opencode_agent() {
  local name="$1" dest="$2"
  {
    echo "---"
    cat "${REPO}/opencode/agents/${name}.yml"
    echo "---"
    awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm' \
      "${REPO}/agents/${name}.md"
  } > "$dest"
}

install_claude() {
  mkdir -p "${CLAUDE_DIR}/agents"
  install_file "${REPO}/AGENTS.md" "${CLAUDE_DIR}/AGENTS.md"
  install_file "${REPO}/CLAUDE.md" "${CLAUDE_DIR}/CLAUDE.md"
  for f in "${REPO}"/agents/*.md; do
    install_file "$f" "${CLAUDE_DIR}/agents/$(basename "$f")"
  done
  merge_permissions
}

install_opencode() {
  local f name
  mkdir -p "${OC_DIR}/agents"
  install_file "${REPO}/AGENTS.md" "${OC_DIR}/AGENTS.md"
  install_file "${REPO}/opencode/opencode.json" "${OC_DIR}/opencode.json"
  TMP_FILE="$(mktemp)"
  trap 'rm -f "$TMP_FILE"' EXIT
  for f in "${REPO}"/opencode/agents/*.yml; do
    name="$(basename "$f" .yml)"
    build_opencode_agent "$name" "$TMP_FILE"
    install_file "$TMP_FILE" "${OC_DIR}/agents/${name}.md"
  done
}

# install_orca_skills: skills bundled with the Orca app, through its CLI.
install_orca_skills() {
  local orca="" agents skill group
  local -a args
  if command -v orca >/dev/null; then
    orca="$(command -v orca)"
  elif [[ -x /Applications/Orca.app/Contents/Resources/bin/orca ]]; then
    orca=/Applications/Orca.app/Contents/Resources/bin/orca
  elif [[ -x "${HOME}/Applications/Orca.app/Contents/Resources/bin/orca" ]]; then
    orca="${HOME}/Applications/Orca.app/Contents/Resources/bin/orca"
  fi
  if [[ -z "$orca" ]]; then
    echo "Orca not found: skipped Orca skills"
    return
  fi
  case "$HARNESS" in
    claude) agents="claude" ;;
    opencode) agents="opencode" ;;
    all) agents="claude,opencode" ;;
  esac
  for group in base optional; do
    if [[ "$group" == base ]]; then
      args=(); for skill in "${ORCA_BASE[@]}"; do args+=(--skill "$skill"); done
      offer true "Install the Orca skills (${ORCA_BASE[*]})?" || continue
    else
      args=(); for skill in "${ORCA_OPTIONAL[@]}"; do args+=(--skill "$skill"); done
      offer false "Install the optional Orca skills (${ORCA_OPTIONAL[*]})?" || continue
    fi
    if ! "$orca" skills install "${args[@]}" --agent "$agents"; then
      echo "Warning: Orca skills install failed, continuing"
    fi
  done
}

# install_public_skills: public skills from GitHub, through npx skills.
install_public_skills() {
  local -a agent_flags
  local entry repo group recommended names skill
  local -a words args
  if ! command -v npx >/dev/null; then
    echo "npx not found: skipped public skills"
    return
  fi
  case "$HARNESS" in
    claude) agent_flags=(-a claude-code) ;;
    opencode) agent_flags=(-a opencode) ;;
    all) agent_flags=(-a claude-code -a opencode) ;;
  esac
  for group in base optional; do
    if [[ "$group" == base ]]; then
      recommended=true
      names=("${PUBLIC_BASE[@]}")
    else
      recommended=false
      names=("${PUBLIC_OPTIONAL[@]}")
    fi
    for entry in "${names[@]}"; do
      read -r -a words <<< "$entry"
      repo="${words[0]}"
      args=()
      for skill in "${words[@]:1}"; do args+=(-s "$skill"); done
      offer "$recommended" "Install ${words[*]:1} from ${repo}?" || continue
      if ! DISABLE_TELEMETRY=1 npx --yes skills add "$repo" -g "${agent_flags[@]}" "${args[@]}" -y; then
        echo "Warning: skills from ${repo} failed, continuing"
      fi
    done
  done
}

install_skills() {
  install_orca_skills
  install_public_skills
}

case "$HARNESS" in
  claude) echo "This will install into ${CLAUDE_DIR} (Claude Code)." ;;
  opencode) echo "This will install into ${OC_DIR} (opencode)." ;;
  all) echo "This will install into ${CLAUDE_DIR} (Claude Code) and ${OC_DIR} (opencode)." ;;
esac
if [[ "$INSTALL_SKILLS" == true ]]; then
  echo "The skills step also downloads from GitHub/npm."
fi
if ! confirm "Continue?"; then
  echo "Aborted. Nothing was installed."
  exit 1
fi

[[ "$HARNESS" == opencode ]] || install_claude
[[ "$HARNESS" == claude ]] || install_opencode
if [[ "$INSTALL_SKILLS" == true ]]; then
  install_skills
fi

echo "Done."
