# Antigravity (`agy`) Support Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Package `session-relay` as a native Antigravity (`agy`) plugin so its four core handoff/pause skills work cleanly in `agy`, while `/session-relay:do-plan` fails fast with an explicit `agy` diagnostic and zero hooks are loaded in `agy`.

**Architecture:** Add `.antigravity-plugin/plugin.json` without a root `hooks.json`, which makes `agy` load the plugin natively and skips Claude-extension hook staging of `hooks/hooks.json`. Update `skills/do-plan/SKILL.md` to detect `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CONVERSATION_ID` (after Claude Code, Grok, and Codex) and refuse cleanly; adapt `continue-plan-fresh-session` and `pause-after-current-task` prose for hosts without `Skill`/`TodoWrite`; document `agy` setup in `README.md` and `AGENTS.md`.

**Tech Stack:** JSON (Antigravity plugin manifest v1 schema), Markdown (`SKILL.md` / docs), Bash + Python 3 stdlib (tests), `agy plugin validate` CLI.

**Spec:** [docs/superpowers/specs/2026-11-30-agy-support-design.md](../specs/2026-11-30-agy-support-design.md)

## Global Constraints

- Native Antigravity manifest lives at `.antigravity-plugin/plugin.json` using `"$schema": "https://antigravity.google/schemas/v1/plugin.json"`, `"name": "session-relay"`, `"displayName": "Session Relay"`, and `"version": "0.17.0"` (matching `.claude-plugin/plugin.json` and `.codex-plugin/plugin.json`; do not bump versions on a feature branch).
- Do NOT create a root `hooks.json` or root `plugin.json`; `agy` must load `0` hooks and all `5` skills (`agy plugin validate --json .` exits `0` with `0` error findings, `components.skills == 5`, `components.hooks == 0`).
- Do NOT change behavior in Claude Code, Grok, or Codex; never edit `~/.config/session-relay/config.yaml`.
- Core 4 skills keep manual handoff via `docs/` prompt files (`transfer-session` and `exec-plan-fresh-session` unchanged in behavior; no `ConversationService` automation).
- Leave untracked `docs/2026-09-27-codex-do-plan-support-prompt.md` untouched and uncommitted.
- Full verification command: `for f in tests/test-*.sh; do bash "$f"; done`.

## Review Focus

1. **Nested shell precedence (`ANTIGRAVITY_*` leaked into Claude Code, Grok, or Codex):** Launching `claude`, `grok`, or `codex` from inside an `agy` terminal keeps `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CONVERSATION_ID` in the environment; `do-plan` Step 1 must route Claude Code, Grok, and Codex *before* the `agy` refusal branch (tested in Task 2).
2. **Bare-terminal test contamination inside `agy`:** Running `tests/test-do-plan.sh` from an `agy` session inherits `ANTIGRAVITY_*`, so the bare-terminal refusal case must unset both `ANTIGRAVITY_AGENT` and `ANTIGRAVITY_CONVERSATION_ID` to exercise the generic no-host path (tested in Task 2).
3. **Partial `agy` environment:** Antigravity App, IDE, or future CLI releases may export only `ANTIGRAVITY_AGENT` or only `ANTIGRAVITY_CONVERSATION_ID`; `do-plan` Step 1 must detect either variable independently (tested in Task 2).
4. **Accidental Claude hook staging or invalid manifest fields:** Any unknown top-level field in `.antigravity-plugin/plugin.json` is silently dropped by the loader, and any root `hooks.json` or missing `.antigravity-plugin/plugin.json` would cause `agy` to run incompatible hooks on every tool call; `tests/test-agy-plugin.sh` pins allowed schema keys, absence of root `hooks.json` / `plugin.json`, and `agy plugin validate --json .` (`components.hooks == 0`, `components.skills == 5`, zero errors) (tested in Task 1).
5. **Three-way manifest version drift:** `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, and `.antigravity-plugin/plugin.json` must stay synchronized on `name` and `version`; `tests/test-agy-plugin.sh` asserts exact 3-way parity and `AGENTS.md` documents bumping all three on release (tested in Tasks 1 and 3).

---

## File Structure

- Create `.antigravity-plugin/plugin.json` — native Antigravity manifest for `session-relay` (`0.17.0`).
- Create `tests/test-agy-plugin.sh` — automated verification of `.antigravity-plugin/plugin.json`, 3-way manifest parity, no root `hooks.json`/`plugin.json`, skill frontmatter, live `agy plugin validate --json .` (when `agy` is on `PATH`), and `agy` skill/doc contracts.
- Modify `skills/do-plan/SKILL.md` — add Antigravity (`agy`) to host list and explicit refusal branch in Step 1.
- Modify `tests/test-do-plan.sh` — isolate bare-terminal test from `ANTIGRAVITY_*`, add `agy` refusal and host-precedence tests.
- Modify `skills/continue-plan-fresh-session/SKILL.md` — generalize Step 1 for hosts without `TodoWrite` (Codex, `agy`).
- Modify `skills/pause-after-current-task/SKILL.md` — include `agy` in host-without-`Skill`/`TodoWrite` guidance and allow unified task reviewer alongside separate spec/code reviewers.
- Modify `README.md` — add Antigravity (`agy`) overview, `do-plan` limitation note, and `Install` instructions.
- Modify `AGENTS.md` — add `agy` local testing instructions and update the release rule to cover all three plugin manifests.

---

### Task 1: Native Antigravity plugin manifest and validation test

**Files:**
- Create: `.antigravity-plugin/plugin.json`
- Create: `tests/test-agy-plugin.sh`

**Interfaces:**
- Consumes: `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, `skills/*/SKILL.md`
- Produces: `.antigravity-plugin/plugin.json` (valid Antigravity v1 manifest with `name == "session-relay"`, `version == "0.17.0"`), `tests/test-agy-plugin.sh` (test runner auto-picked by `for f in tests/test-*.sh`; Task 3 appends skill/doc contract checks to it)

- [ ] **Step 1: Write the failing test in `tests/test-agy-plugin.sh`**

Create `tests/test-agy-plugin.sh` following the repo's `PASS`/`FAIL` assertion style (`set -u`, `RESULTS: $PASS passed, $FAIL failed`, `[ "$FAIL" -eq 0 ]`) covering:
1. `.antigravity-plugin/plugin.json` exists; root `hooks.json` and root `plugin.json` do NOT exist.
2. Python 3 validation of `.antigravity-plugin/plugin.json`:
   - Parses as a JSON object; `$schema` is `"https://antigravity.google/schemas/v1/plugin.json"`.
   - Top-level keys are a subset of the official v1 schema keys (`$schema`, `name`, `displayName`, `version`, `disabled`, `logo`, `suggestedPrompts`, `skills`, `author`, `homepage`, `repository`, `license`, `keywords`, `extensions`).
   - `author` (if object) keys are a subset of `{"name", "email", "url"}`.
   - `name` matches `^[a-z0-9]+(-[a-z0-9]+)*$` and equals `name` in both `.claude-plugin/plugin.json` and `.codex-plugin/plugin.json` (`"session-relay"`).
   - `version` equals `version` in both `.claude-plugin/plugin.json` and `.codex-plugin/plugin.json`.
   - `displayName`, `description`, `repository`, `license`, `keywords` are non-empty and match `.claude-plugin/plugin.json`.
3. Frontmatter check for all 5 `skills/*/SKILL.md` directories (`continue-plan-fresh-session`, `do-plan`, `exec-plan-fresh-session`, `pause-after-current-task`, `transfer-session`): each starts with `---`, has `name:` matching its directory name, and has a non-empty `description:`.
4. Live `agy plugin validate --json "$REPO"` check when `command -v agy >/dev/null 2>&1` (otherwise prints a `SKIP:` line and does not fail):
   - Exits `0`.
   - Parsed stdout JSON has `components.skills == 5`, `components.hooks == 0`, and zero `findings` entries with `severity == "error"`.

- [ ] **Step 2: Run the test to verify it fails**

Run: `bash tests/test-agy-plugin.sh`
Expected: FAIL because `.antigravity-plugin/plugin.json` does not exist and `agy plugin validate` fails with 1 error (`no plugin.json found`).

- [ ] **Step 3: Create `.antigravity-plugin/plugin.json`**

Create `.antigravity-plugin/plugin.json` with exact fields matching `.claude-plugin/plugin.json` plus `$schema`:

```json
{
  "$schema": "https://antigravity.google/schemas/v1/plugin.json",
  "name": "session-relay",
  "displayName": "Session Relay",
  "version": "0.17.0",
  "description": "Run a plan until the context fills up, pause at a clean checkpoint, and hand the work to a fresh session",
  "author": {
    "name": "Alexander V. Zinin",
    "email": "azinin@gmail.com",
    "url": "https://github.com/zinin"
  },
  "repository": "https://github.com/zinin/session-relay",
  "license": "MIT",
  "keywords": ["agent-skills", "plan-execution", "context", "session-handoff", "subagent-driven-development"]
}
```

- [ ] **Step 4: Run `tests/test-agy-plugin.sh` and inspect `agy plugin validate .`**

Run: `bash tests/test-agy-plugin.sh && agy plugin validate .`
Expected: `tests/test-agy-plugin.sh` exits `0` with `0 failed`; `agy plugin validate .` exits `0` (only expected multi-tool warnings for non-Antigravity files, 0 errors).

- [ ] **Step 5: Commit**

```bash
git add .antigravity-plugin/plugin.json tests/test-agy-plugin.sh
git commit -m "feat: add native Antigravity plugin manifest and validation test"
```

---

### Task 2: Explicit Antigravity refusal in `do-plan` Step 1

**Files:**
- Modify: `skills/do-plan/SKILL.md:15-48`
- Modify: `tests/test-do-plan.sh:94-118`

**Interfaces:**
- Consumes: Step 1 bash fence in `skills/do-plan/SKILL.md` (`### Resolve the config-driven default`), extracted by `fence()` in `tests/test-do-plan.sh`
- Produces: Explicit `ANTIGRAVITY_AGENT` / `ANTIGRAVITY_CONVERSATION_ID` refusal branch in Step 1 (exit `1`, stderr mentions `do-plan здесь не поддерживается`, `Antigravity` / `agy`, `/superpowers:subagent-driven-development`, and `/session-relay:pause-after-current-task`), evaluated after `CLAUDECODE`, `GROK_SESSION_ID`, and `CODEX_SESSION_ID`/`CODEX_THREAD_ID`.

- [ ] **Step 1: Add failing `agy` tests and bare-terminal env isolation to `tests/test-do-plan.sh`**

In `tests/test-do-plan.sh` (`== /do-plan: Step 1 behaviour ==`, around line 98):
1. Update the bare-terminal invocation to also unset `ANTIGRAVITY_AGENT` and `ANTIGRAVITY_CONVERSATION_ID`:
   ```bash
   OUT="$(cd "$T" && env -u CLAUDECODE -u GROK_SESSION_ID -u CODEX_SESSION_ID -u CODEX_THREAD_ID -u ANTIGRAVITY_AGENT -u ANTIGRAVITY_CONVERSATION_ID CLAUDE_PLUGIN_ROOT="$REPO" bash -c "$STEP1" 2>&1)"; RC=$?
   ```
   Keep the existing assertions (`rc 1`, `do-plan здесь не поддерживается`), plus assert it does NOT emit the `agy`-specific hint (`/superpowers:subagent-driven-development`).
2. Add explicit `agy` refusal assertions:
   - `ANTIGRAVITY_AGENT=1` (with Claude/Grok/Codex vars unset) → `rc 1`, output contains `do-plan здесь не поддерживается`, `agy`, `/superpowers:subagent-driven-development`, and `/session-relay:pause-after-current-task`.
   - `ANTIGRAVITY_CONVERSATION_ID=conv-42` alone (with `ANTIGRAVITY_AGENT` and Claude/Grok/Codex vars unset) → `rc 1`, output contains `do-plan здесь не поддерживается` and `/superpowers:subagent-driven-development`.
3. Add nested-shell precedence assertions:
   - `CLAUDECODE=1` + `ANTIGRAVITY_AGENT=1` (with `XDG_CONFIG_HOME="$T/xdg"` and no config) → `rc 0` and `DEFAULT_STOP=400000`.
   - `GROK_SESSION_ID=grok-parent` + `ANTIGRAVITY_AGENT=1` (with `XDG_CONFIG_HOME="$T/xdg"`, `GROK_HOME="$T/grok"`, and no config) → `rc 0` and `DEFAULT_STOP=400000`.
   - `CODEX_SESSION_ID=codex-parent` + `CODEX_THREAD_ID=codex-parent` + `ANTIGRAVITY_AGENT=1` → `rc 0` and `HOST=codex`.

- [ ] **Step 2: Run `tests/test-do-plan.sh` to verify the new cases fail**

Run: `bash tests/test-do-plan.sh`
Expected: FAIL on the new `agy` refusal assertions (missing `agy`, `/superpowers:subagent-driven-development`, `/session-relay:pause-after-current-task`).

- [ ] **Step 3: Update `skills/do-plan/SKILL.md` for Antigravity (`agy`)**

1. In the host bullet list (lines 15–21), add an **Antigravity (`agy`)** bullet stating that context-threshold auto-pause is not supported in `agy` and Step 1 refuses to start, pointing to `/superpowers:subagent-driven-development` + `/session-relay:pause-after-current-task` (while keeping the existing bullets for Claude Code, Codex, Grok, and bare terminal).
2. In Step 1's bash fence (lines 40–47), inside `if [ -z "${CLAUDECODE:-}" ] && [ -z "${GROK_SESSION_ID:-}" ]; then`, keep the `CODEX_SESSION_ID`/`CODEX_THREAD_ID` check first, then add an `elif [ -n "${ANTIGRAVITY_AGENT:-}${ANTIGRAVITY_CONVERSATION_ID:-}" ]; then` branch that prints to stderr:
   ```bash
   echo "/session-relay:do-plan: do-plan здесь не поддерживается: автопауза по контексту в Antigravity (agy) не реализована. Запускайте план через /superpowers:subagent-driven-development и используйте /session-relay:pause-after-current-task для ручной паузы." >&2
   exit 1
   ```
   Leave the existing bare-terminal fallback message untouched.

- [ ] **Step 4: Run `tests/test-do-plan.sh` and `tests/test-check-context-size.sh` to verify they pass**

Run: `bash tests/test-do-plan.sh && bash tests/test-check-context-size.sh`
Expected: PASS (0 failed in both suites).

- [ ] **Step 5: Commit**

```bash
git add skills/do-plan/SKILL.md tests/test-do-plan.sh
git commit -m "feat(do-plan): refuse explicitly on Antigravity (agy)"
```

---

### Task 3: Adapt core skills and repository docs for `agy`

**Files:**
- Modify: `skills/continue-plan-fresh-session/SKILL.md:20-29`
- Modify: `skills/pause-after-current-task/SKILL.md:28-84`
- Modify: `README.md:1-60`
- Modify: `AGENTS.md:1-25`
- Modify: `tests/test-agy-plugin.sh`

**Interfaces:**
- Consumes: `tests/test-agy-plugin.sh` from Task 1, `.antigravity-plugin/plugin.json` from Task 1
- Produces: `agy`-ready wording in `continue-plan-fresh-session` and `pause-after-current-task`, updated `README.md` and `AGENTS.md`, and contract assertions in `tests/test-agy-plugin.sh`.

- [ ] **Step 1: Add failing contract checks for skills and docs to `tests/test-agy-plugin.sh`**

Append a `== agy skills and docs contracts ==` section to `tests/test-agy-plugin.sh` asserting:
1. `skills/continue-plan-fresh-session/SKILL.md` mentions Antigravity / `agy` (and `update_steps` or task artifact) alongside Codex in Step 1, and no longer limits the persisted progress file hint exclusively to Codex (`fresh Codex session` absent).
2. `skills/pause-after-current-task/SKILL.md` mentions Antigravity / `agy` alongside Codex in the host-without-`Skill`/`TodoWrite` guidance, and notes that spec + code quality review may run either as two reviewers or one combined task reviewer.
3. `README.md` mentions `Antigravity` / `agy`, includes `agy plugin install`, and notes that `do-plan` is not supported on `agy`.
4. `AGENTS.md` includes an `Antigravity` / `agy` working-tree load instruction (`agy plugin validate` and `agy plugin install`), and names `.antigravity-plugin/plugin.json` in the release version-bump rule alongside `.claude-plugin/plugin.json` and `.codex-plugin/plugin.json`.

- [ ] **Step 2: Run `tests/test-agy-plugin.sh` to verify the new checks fail**

Run: `bash tests/test-agy-plugin.sh`
Expected: FAIL on all newly added skill and doc contract assertions.

- [ ] **Step 3: Update `continue-plan-fresh-session`, `pause-after-current-task`, `README.md`, and `AGENTS.md`**

1. **`skills/continue-plan-fresh-session/SKILL.md` (Step 1, lines 20–29):**
   Update the fallback bullet for hosts without `TodoWrite` (including Codex and Antigravity / `agy`) to read the host's task tracker (`update_steps` / task artifact) and the persisted plan progress / SDD ledger (`progress.md`), and generalize `"so a fresh Codex session can skip reviewed tasks already completed"` to `"so a fresh session can skip reviewed tasks already completed"`.
2. **`skills/pause-after-current-task/SKILL.md` (Behavior + States C–D + Checklist, lines 28–84):**
   - Extend the host note (lines 30–37) from `(including Codex)` to `(including Codex and Antigravity / agy)`, naming `update_steps` / task artifact and SDD ledger `progress.md` as examples of the host task tracker / progress file (keep the Codex `finish RUN_ID` instruction scoped explicitly to `On Codex`).
   - Add a brief note covering States C–D / Checklist that in newer `superpowers` versions (such as on `agy`), spec compliance and code quality review may run in a single combined task reviewer (`task-reviewer-prompt.md`) rather than two separate dispatches — both verdicts remain mandatory before closing the task.
3. **`README.md`:**
   - Update intro paragraph (lines 3–6) to include Antigravity (`agy`) alongside Claude Code, Grok, and Codex.
   - In `Skills` (`do-plan` bullet), note that `agy` refuses to start `do-plan` (the four handoff/pause skills work natively in `agy`).
   - Add an `### Antigravity (agy)` subsection under `Install` showing `agy plugin install https://github.com/zinin/session-relay` (or local path), mentioning `.antigravity-plugin/plugin.json`, that no hooks are registered for `agy`, and that the four core skills work as `/session-relay:<skill>` while `do-plan` is unsupported on `agy`.
4. **`AGENTS.md`:**
   - Under `Load the working tree`, add an **Antigravity (`agy`)** bullet: validate with `agy plugin validate .`, install from the working tree with `agy plugin install "$PWD"`, verify with `agy plugin list --json`, and after changes run `agy plugin uninstall session-relay` and install again.
   - Under `While working in this repo`, update the manifest version-bump rule to list `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`, and `.antigravity-plugin/plugin.json` (all three bumped to the same version in `chore(release): X.Y.Z`).

- [ ] **Step 4: Run the entire test suite and `agy plugin validate .`**

Run: `for f in tests/test-*.sh; do echo "=== $f ==="; bash "$f" || exit 1; done && agy plugin validate .`
Expected: Every test script passes with 0 failures (`test-agy-plugin.sh`, `test-check-context-size.sh`, `test-codex-context.sh`, `test-do-plan.sh`, `test-list-host-models.sh`, `test-read-config.sh`) and `agy plugin validate .` exits `0`.

- [ ] **Step 5: Commit**

```bash
git add skills/continue-plan-fresh-session/SKILL.md skills/pause-after-current-task/SKILL.md README.md AGENTS.md tests/test-agy-plugin.sh
git commit -m "docs: adapt handoff/pause skills and docs for Antigravity (agy)"
```
