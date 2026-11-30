#!/usr/bin/env bash
# Manifest, packaging, and Antigravity (agy) validation tests for session-relay.
set -u
TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$TESTS_DIR/.." && pwd)"

FAIL=0
PASS=0

pass() { PASS=$((PASS+1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL+1)); echo "  FAIL: $1"; }

assert_eq() {
    local desc="$1" expected="$2" actual="$3"
    if [ "$expected" = "$actual" ]; then pass "$desc"
    else fail "$desc (expected '$expected', got '$actual')"; fi
}

assert_contains() {
    local desc="$1" needle="$2" file="$3"
    if grep -Fq -- "$needle" "$file"; then pass "$desc"
    else fail "$desc (missing in $file: '$needle')"; fi
}

assert_not_contains() {
    local desc="$1" needle="$2" file="$3"
    if grep -Fq -- "$needle" "$file"; then fail "$desc (unexpected in $file: '$needle')"
    else pass "$desc"; fi
}

echo "== agy plugin layout =="
if [ -f "$REPO/.antigravity-plugin/plugin.json" ]; then
    pass ".antigravity-plugin/plugin.json exists"
else
    fail ".antigravity-plugin/plugin.json exists (missing)"
fi

if [ ! -e "$REPO/hooks.json" ]; then
    pass "no root hooks.json (agy loads 0 hooks)"
else
    fail "no root hooks.json (found $REPO/hooks.json)"
fi

if [ ! -e "$REPO/plugin.json" ]; then
    pass "no root plugin.json (uses .antigravity-plugin/plugin.json)"
else
    fail "no root plugin.json (found $REPO/plugin.json)"
fi

echo "== agy manifest schema and 3-way parity =="
PY_OUT="$(python3 - "$REPO" <<'PY' 2>&1
import json, pathlib, re, sys

repo = pathlib.Path(sys.argv[1])
agy_path = repo / ".antigravity-plugin/plugin.json"
claude_path = repo / ".claude-plugin/plugin.json"
codex_path = repo / ".codex-plugin/plugin.json"

errors = []
if not agy_path.is_file():
    print("FAIL: .antigravity-plugin/plugin.json missing")
    sys.exit(1)

try:
    agy = json.loads(agy_path.read_text(encoding="utf-8"))
except ValueError as exc:
    print(f"FAIL: invalid JSON: {exc}")
    sys.exit(1)

if not isinstance(agy, dict):
    print("FAIL: manifest root must be a JSON object")
    sys.exit(1)

claude = json.loads(claude_path.read_text(encoding="utf-8"))
codex = json.loads(codex_path.read_text(encoding="utf-8"))

allowed_top = {
    "$schema", "name", "displayName", "description", "version", "disabled",
    "logo", "suggestedPrompts", "skills", "author", "homepage", "repository",
    "license", "keywords", "extensions",
}
unknown_top = sorted(set(agy.keys()) - allowed_top)
if unknown_top:
    errors.append(f"unknown top-level keys: {unknown_top}")

if agy.get("$schema") != "https://antigravity.google/schemas/v1/plugin.json":
    errors.append(f"unexpected $schema: {agy.get('$schema')!r}")

author = agy.get("author")
if isinstance(author, dict):
    unknown_author = sorted(set(author.keys()) - {"name", "email", "url"})
    if unknown_author:
        errors.append(f"unknown author keys: {unknown_author}")

name = agy.get("name", "")
if not isinstance(name, str) or not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name):
    errors.append(f"invalid kebab-case name: {name!r}")

if not (name == claude.get("name") == codex.get("name") == "session-relay"):
    errors.append(
        f"name mismatch across manifests: agy={name!r} claude={claude.get('name')!r} codex={codex.get('name')!r}"
    )

ver = agy.get("version")
if not isinstance(ver, str) or not ver.strip():
    errors.append(f"version must be a non-empty string, got {ver!r}")
elif not (ver == claude.get("version") == codex.get("version")):
    errors.append(
        f"version mismatch across manifests: agy={ver!r} "
        f"claude={claude.get('version')!r} codex={codex.get('version')!r}"
    )

for field in ("displayName", "description", "author", "repository", "license", "keywords"):
    val = agy.get(field)
    if not val:
        errors.append(f"empty or missing field: {field}")
    elif val != claude.get(field):
        errors.append(f"{field} differs from .claude-plugin/plugin.json: {val!r} != {claude.get(field)!r}")

if errors:
    for err in errors:
        print(f"FAIL: {err}")
    sys.exit(1)

print("OK")
PY
)"
PY_RC=$?
if [ "$PY_RC" -eq 0 ]; then
    pass "manifest schema, fields, and 3-way parity with Claude/Codex"
else
    fail "manifest schema, fields, and 3-way parity ($PY_OUT)"
fi

echo "== skills frontmatter =="
FM_OUT="$(python3 - "$REPO" <<'PY' 2>&1
import pathlib, re, sys

repo = pathlib.Path(sys.argv[1])
expected = [
    "continue-plan-fresh-session",
    "do-plan",
    "exec-plan-fresh-session",
    "pause-after-current-task",
    "transfer-session",
]
actual = sorted(p.name for p in (repo / "skills").iterdir() if p.is_dir())
if actual != expected:
    print(f"skill dirs mismatch: expected {expected}, got {actual}")
    sys.exit(1)

errors = []
for skill in expected:
    path = repo / "skills" / skill / "SKILL.md"
    if not path.is_file():
        errors.append(f"missing {path}")
        continue
    text = path.read_text(encoding="utf-8")
    m = re.match(r"^---\n(.*?)\n---\n", text, re.S)
    if not m:
        errors.append(f"{skill}: missing YAML frontmatter")
        continue
    fm = m.group(1)
    nm = re.search(r"^name:\s*(\S+)\s*$", fm, re.M)
    dm = re.search(r"^description:\s*(.+)$", fm, re.M)
    if not nm or nm.group(1) != skill:
        errors.append(f"{skill}: frontmatter name mismatch ({nm.group(1) if nm else None!r})")
    if not dm or not dm.group(1).strip():
        errors.append(f"{skill}: missing non-empty description")

if errors:
    print("; ".join(errors))
    sys.exit(1)
print("OK")
PY
)"
FM_RC=$?
if [ "$FM_RC" -eq 0 ]; then
    pass "all 5 skills have valid YAML frontmatter"
else
    fail "skills frontmatter ($FM_OUT)"
fi

echo "== agy plugin validate =="
if command -v agy >/dev/null 2>&1; then
    VAL_JSON="$(agy plugin validate --json "$REPO" 2>/dev/null)"
    VAL_RC=$?
    assert_eq "agy plugin validate --json exits 0" "0" "$VAL_RC"
    VAL_CHECK="$(python3 - "$VAL_JSON" <<'PY' 2>&1
import json, sys

try:
    data = json.loads(sys.argv[1])
except ValueError as exc:
    print(f"invalid JSON from agy plugin validate: {exc}")
    sys.exit(1)

comp = data.get("components") or {}
findings = data.get("findings") or []
errs = [f for f in findings if f.get("severity") == "error"]
problems = []
if comp.get("skills") != 5:
    problems.append(f"expected components.skills == 5, got {comp.get('skills')!r}")
if comp.get("hooks") != 0:
    problems.append(f"expected components.hooks == 0, got {comp.get('hooks')!r}")
if errs:
    problems.append(f"validation errors: {errs}")
if problems:
    print("; ".join(problems))
    sys.exit(1)
print("OK")
PY
)"
    VAL_CHECK_RC=$?
    if [ "$VAL_CHECK_RC" -eq 0 ]; then
        pass "agy plugin validate reports 5 skills, 0 hooks, 0 errors"
    else
        fail "agy plugin validate JSON check ($VAL_CHECK)"
    fi
else
    echo "  SKIP: agy binary not on PATH; skipping live agy plugin validate"
fi

echo "== agy skills and docs contracts =="
CONT="$REPO/skills/continue-plan-fresh-session/SKILL.md"
PAUSE="$REPO/skills/pause-after-current-task/SKILL.md"
README="$REPO/README.md"
AGENTS="$REPO/AGENTS.md"

assert_contains "continue-plan mentions Antigravity / agy" 'Antigravity / `agy`' "$CONT"
assert_contains "continue-plan mentions update_steps" "update_steps" "$CONT"
assert_contains "continue-plan mentions SDD progress.md ledger" "progress.md" "$CONT"
assert_not_contains "continue-plan generalizes beyond Codex-only fresh session" "fresh Codex session" "$CONT"

assert_contains "pause-after-current-task mentions Antigravity / agy" 'Antigravity / `agy`' "$PAUSE"
assert_contains "pause-after-current-task mentions update_steps" "update_steps" "$PAUSE"
assert_contains "pause-after-current-task covers combined task-reviewer-prompt.md" "task-reviewer-prompt.md" "$PAUSE"
assert_contains "pause-after-current-task checklist generalizes TodoWrite row" "| Mark task complete in TodoWrite (or host tracker / SDD ledger) |" "$PAUSE"
assert_contains "pause-after-current-task checklist mentions combined task reviewer" "(or combined task reviewer)" "$PAUSE"
assert_not_contains "pause-after-current-task State B does not hardcode TodoWrite alone" "mark the task BLOCKED in TodoWrite." "$PAUSE"
assert_not_contains "pause-after-current-task Bottom Line does not hardcode TodoWrite alone" "the repo and TodoWrite must be" "$PAUSE"

assert_contains "README mentions Antigravity" "Antigravity" "$README"
assert_contains "README documents agy plugin install" "agy plugin install" "$README"
if python3 - "$README" <<'PY'
import pathlib, re, sys
text = re.sub(r"\s+", " ", pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
ok = bool(re.search(
    r"(do-plan.{0,80}(not supported|unsupported|refuses).{0,40}agy|"
    r"agy.{0,80}(not supported|unsupported|refuses).{0,40}do-plan)",
    text, re.I,
))
sys.exit(0 if ok else 1)
PY
then
    pass "README explicitly states do-plan is unsupported on agy"
else
    fail "README explicitly states do-plan is unsupported on agy"
fi

assert_contains "AGENTS.md documents agy plugin validate" "agy plugin validate" "$AGENTS"
assert_contains "AGENTS.md documents expected do-plan 24 KB validate warning" "skills/do-plan/SKILL.md" "$AGENTS"
assert_contains "AGENTS.md documents agy plugin install" "agy plugin install" "$AGENTS"
assert_contains "AGENTS.md names .antigravity-plugin/plugin.json in release rule" ".antigravity-plugin/plugin.json" "$AGENTS"

echo
echo "RESULTS: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
