#!/usr/bin/env zsh
# ai-mem test suite. Pure zsh, no framework, no network. Spins up a throwaway
# vault and a throwaway git repo, sources the module, and asserts the behaviors
# that matter: path guarding, project resolution, session prep, the context
# prompt, the config-driven skill picker, launcher generation, adapter dispatch,
# the commit-ready token, and ai-note appends.
#
# Run:  zsh tests/run.sh   (exits non-zero if any assertion fails)

emulate -L zsh
setopt no_unset pipe_fail

REPO_ROOT="${0:A:h:h}"

# --- tiny TAP-ish harness -----------------------------------------------------
integer PASS=0 FAIL=0
# Every server this suite starts is tracked and killed on the way out, however
# the run ends. A lingering one keeps a fixture vault bound to a fixed port,
# and the next `ai-mem-serve` attaches to it and shows three fake notes
# instead of the user's vault -- which is exactly what happened once.
typeset -ga SERVERS=()
cleanup_servers() { local p; for p in $SERVERS; do kill $p 2>/dev/null; done }
trap cleanup_servers EXIT INT TERM
ok()  { print -r -- "ok   - $1"; (( ++PASS )); }
nok() { print -r -- "NOT OK - $1"; (( ++FAIL )); }
is()       { [[ "$1" == "$2" ]] && ok "$3" || nok "$3 (got [$1] want [$2])"; }
has()      { [[ "$1" == *"$2"* ]] && ok "$3" || nok "$3 (missing [$2])"; }
hasnt()    { [[ "$1" != *"$2"* ]] && ok "$3" || nok "$3 (unexpected [$2])"; }
succeeds() { if eval "$1" >/dev/null 2>&1; then ok "$2"; else nok "$2 (expected success)"; fi }
fails()    { if eval "$1" >/dev/null 2>&1; then nok "$2 (expected failure)"; else ok "$2"; fi }
exists()   { [[ -e "$1" ]] && ok "$2" || nok "$2 (missing $1)"; }

# --- fixture: throwaway vault + git repo + a fake agent -----------------------
# Isolate from any parent shell that was itself launched via *-start (which
# exports these), so the assertions see only what this run produces.
unset AI_MEM_ACTIVE_SESSION_LOG AI_MEM_PREVIOUS_SESSION_LOG AI_MEM_ACTIVE_PROJECT \
      AI_MEM_CONTEXT_TOKEN AI_MEM_CONTEXT_READY 2>/dev/null || true

# install.sh appends its setup lines to ${ZDOTDIR:-$HOME}/.zshrc, and a piped
# run answers yes. Without this, a run from any checkout other than the one the
# user's rc already sources wrote a temp vault into their real ~/.zshrc -- and
# every new shell after that logged to a throwaway vault. It happened.
export ZDOTDIR="$(mktemp -d)"
export AI_MEM_ROOT="$(mktemp -d)/_Ai_Memory"
"$REPO_ROOT/install.sh" >/dev/null
has "$(<"$ZDOTDIR/.zshrc")" "$AI_MEM_ROOT" "install.sh in the suite writes to a throwaway rc, never the user's real ~/.zshrc"

# Register a fake agent + a fake skill BEFORE sourcing so the launcher loop and
# the picker pick them up. The adapter just records the prompt it was handed.
CAPTURE="$(mktemp)"
__ai_adapter_faketest() { print -r -- "$1" > "$CAPTURE"; }
faketest() { : }            # stub CLI so the missing-agent guard lets faketest through
__ai_adapter_ghost() { : }   # adapter exists but there is no `ghost` CLI on PATH
OMP_CAPTURE="$(mktemp)"
# The omp adapter keeps the shared vault text in a cache folder it hands to omp.
export XDG_CACHE_HOME="$(mktemp -d)"
OMP_PLUGIN_CAPTURE="$(mktemp)"
omp() {
  print -r -- "$*" > "$OMP_CAPTURE"
  local i=${@[(Ie)--plugin-dir]}
  (( i )) && print -r -- "${@[i+1]}" > "$OMP_PLUGIN_CAPTURE" || : > "$OMP_PLUGIN_CAPTURE"
}
omp_plugin_dir() { print -r -- "$(<"$OMP_PLUGIN_CAPTURE")"; }
omp_rule() { print -r -- "$(<"$(omp_plugin_dir)/rules/ai-memory.md")"; }
export AI_MEM_HARNESSES="claude codex agy gemini cursor opencode omp faketest ghost"
typeset -gA AI_MEM_SKILLS
AI_MEM_SKILLS[terse]='Use terse output this session?::Respond tersely; drop filler.'
AI_MEM_SKILL_ORDER=(terse)

source "$REPO_ROOT/shell/ai-mem.zsh"

WORK="$(mktemp -d)/demoproj"
mkdir -p "$WORK"
git -C "$WORK" init -q
git -C "$WORK" config user.email test@example.com
git -C "$WORK" config user.name  tester
cd "$WORK"

# --- 1. path guard ------------------------------------------------------------
succeeds '__ai_mem_guard "$AI_MEM_ROOT/_projects/x.md"' "guard allows a path inside the vault"
fails    '__ai_mem_guard /etc/passwd'                    "guard rejects a path outside the vault"

# --- 1b. module path is exported so a child shell can re-source it -------------
# `/ups` and other agents re-source the module in a plain non-interactive
# `zsh -c` (never `zsh -ic`) via "$AI_MEM_HOME/ai-mem.zsh"; that needs the var
# to cross the process boundary.
succeeds 'zsh -c "[[ -n \$AI_MEM_HOME ]]"'                "AI_MEM_HOME is exported to child shells"
succeeds 'zsh -c "source \$AI_MEM_HOME/ai-mem.zsh; type ai-mem-sleep >/dev/null"' \
                                                          "a child shell can re-source the module by \$AI_MEM_HOME"
# --- 2. project resolution = git repo basename --------------------------------
is "$(__ai_mem_resolve_project)" "demoproj" "project resolves to the git repo dir name"

# A project note can list its repos: a product split over several repos then
# has one project. Run in a vault of its own.
OWNERVAULT="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$OWNERVAULT" "$REPO_ROOT/install.sh" >/dev/null
OWNERDIR="$(mktemp -d)"
git init -q "$OWNERDIR/shop-web"
git -C "$OWNERDIR/shop-web" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$OWNERDIR/shop-web" worktree add -q "$OWNERDIR/shop-web-fix" 2>/dev/null
git init -q "$OWNERDIR/other"
mkdir "$OWNERDIR/shop-web/src"
in_owner_repo() { # <folder> <zsh code>
  ( cd "$OWNERDIR/$1" && env -u AI_MEM_PROJECT_DIR -u AI_MEM_SESSION_DIR AI_MEM_ROOT="$OWNERVAULT" \
      zsh -f -c "source '$REPO_ROOT/shell/ai-mem.zsh'; $2" 2>&1 )
}
is "$(in_owner_repo shop-web __ai_mem_resolve_project)" "shop-web" "a repo no note lists keeps its folder name"

print -rl -- "---" "type: ai-project-context" "repos: [shop-api, \"shop-web\"]" "---" "# Shop" > "$OWNERVAULT/_projects/shop.md"
is "$(in_owner_repo shop-web __ai_mem_resolve_project)" "shop" "a listed repo belongs to the project that lists it"
is "$(in_owner_repo shop-web/src __ai_mem_resolve_project)" "shop" "a folder inside a listed repo belongs to it too"
is "$(in_owner_repo shop-web-fix __ai_mem_resolve_project)" "shop" "a worktree of a listed repo belongs to it too"
is "$(in_owner_repo other __ai_mem_resolve_project)" "other" "a repo that is not listed keeps its own name"

print -r -- "Who uses the shop." > "$OWNERVAULT/_projects/shop-domain.md"
OWNER_CTX="$(in_owner_repo shop-web ai-context)"
has "$OWNER_CTX" "_projects/shop.md" "a listed repo loads the owner's project note"
has "$OWNER_CTX" "_projects/shop-domain.md" "a listed repo loads the owner's domain note"
has "$OWNER_CTX" "_session_logs/shop/shop-" "a listed repo logs to the owner's session logs"
in_owner_repo other 'ai-context shop-web' >/dev/null
[[ ! -e "$OWNERVAULT/_projects/shop-web.md" ]] \
  && ok "naming a listed repo does not create a project for it" \
  || nok "naming a listed repo does not create a project for it"
print -r -- "zebra receipt" >> "$OWNERVAULT/_session_logs/shop/shop-2020-01-01_00-00-00.md"
has "$(in_owner_repo other 'ai-mem-search "zebra receipt" shop-web')" "zebra receipt" "search accepts a listed repo's name"

print -rl -- "---" "repos:" "  - shop-api" "  - shop-web" "status: active" "---" > "$OWNERVAULT/_projects/shop.md"
is "$(in_owner_repo shop-web __ai_mem_resolve_project)" "shop" "the list form Obsidian writes works too"
print -rl -- "---" "status: active" "---" "repos: [shop-web]" > "$OWNERVAULT/_projects/shop.md"
is "$(in_owner_repo shop-web __ai_mem_resolve_project)" "shop-web" "repos: in the body of a note is ignored"

# The commit hook names the same project, or it would refuse every commit.
print -rl -- "---" "repos: [shop-web]" "---" > "$OWNERVAULT/_projects/shop.md"
print -rl -- "feat(shop): add a receipt" "" "- Print the receipt after each sale." "- Keep the last ten receipts for a reprint." "- Show the store name at the top." > "$OWNERDIR/msg"
HOOK_OUT="$(in_owner_repo shop-web "ai-context >/dev/null; sh '$REPO_ROOT/hooks/git/commit-msg' '$OWNERDIR/msg' && print accepted")"
has "$HOOK_OUT" "accepted" "the commit hook accepts a listed repo with its context loaded"

# --- 3. session prep creates notes and exports state --------------------------
resolved="$(__ai_mem_prepare_session)"
project="${resolved%%|*}"; rest="${resolved#*|}"
project_note="${rest%%|*}"; rest="${rest#*|}"
prev_log="${rest%%|*}"; session_note="${rest##*|}"
is "$project" "demoproj"                          "prepare_session reports the project"
exists "$project_note"                            "prepare_session creates the project note"
exists "$session_note"                            "prepare_session creates a session log"
is "$prev_log" ""                                 "no prior log on the first session"
has "$(<"$project_note")" "demoproj"              "project note has the name substituted in from the template"

# --- 3b. session log frontmatter links to the project note and prior session --
# A separate project name so this never perturbs demoproj's own session chain,
# which later sections rely on being exactly what section 3 created.
LT1="$(__ai_mem_prepare_session linktest)"
LT1_NOTE="${LT1##*|}"
has "$(<"$LT1_NOTE")" 'project: "[[linktest]]"' "session frontmatter links to the project note"
has "$(<"$LT1_NOTE")" 'previous: ""'            "first session has no previous link"

LT2="$(__ai_mem_prepare_session linktest)"
LT2_NOTE="${LT2##*|}"
LT1_BASENAME="${LT1_NOTE:t:r}"
has "$(<"$LT2_NOTE")" "previous: \"[[${LT1_BASENAME}]]\"" "second session links back to the first"

# Persistence beyond 2 sessions: a third session must chain to the second,
# not fall back to the first or drop the link entirely.
sleep 1.1  # filenames are second-granularity; guarantee a distinct timestamp
LT3="$(__ai_mem_prepare_session linktest)"
LT3_NOTE="${LT3##*|}"
LT2_BASENAME="${LT2_NOTE:t:r}"
has "$(<"$LT3_NOTE")" "previous: \"[[${LT2_BASENAME}]]\"" "third session links back to the second, not the first"

# A brand-new, different project gets the same treatment automatically, and
# its chain starts fresh -- it must not pick up linktest's history.
OTHERPROJ="$(__ai_mem_prepare_session othernewproj)"
OTHERPROJ_NOTE="${OTHERPROJ##*|}"
has "$(<"$OTHERPROJ_NOTE")" 'project: "[[othernewproj]]"' "a brand-new project also gets a correct project wikilink"
has "$(<"$OTHERPROJ_NOTE")" 'previous: ""'                 "a brand-new project's first session is isolated from another project's chain"

# --- 3c. the prior log is the newest one with content, not the newest file ----
# A session opened and closed leaves an untouched template. Handing that to the
# next session as "where you left off" carries nothing over.
SKIPDIR="$AI_MEM_SESSION_DIR/skipproj"
mkdir -p "$SKIPDIR"
print -r -- $'---\ntype: ai-session-log\n---\n\n# Session Outcome\n* **High-Level Summary:** real work' \
  > "$SKIPDIR/skipproj-2026-01-01_10-00-00.md"
print -r -- $'---\ntype: ai-session-log\n---\n\n# Session Outcome\n* **High-Level Summary:** [What changed or was decided]\n* **Next Step:** [Most important follow-up]' \
  > "$SKIPDIR/skipproj-2026-01-02_10-00-00.md"
is "$(__ai_mem_latest_session_log skipproj)" "$SKIPDIR/skipproj-2026-01-01_10-00-00.md" \
  "an unfilled newer log is skipped for the newest one with content"
print -r -- $'\n## 10:00\n- a note' >> "$SKIPDIR/skipproj-2026-01-02_10-00-00.md"
is "$(__ai_mem_latest_session_log skipproj)" "$SKIPDIR/skipproj-2026-01-02_10-00-00.md" \
  "a note under unfilled bullets counts as content"
# All-unfilled chains keep the newest file: section 3b's LT3 -> LT2 link covers it.
# --- 4. context prompt embeds the whole memory stack --------------------------
# Redirect (not $()) so ai-context runs in THIS shell and its exports survive.
CTXFILE="$(mktemp)"
ai-context > "$CTXFILE"
ctx="$(<"$CTXFILE")"
has "$ctx" "Read these notes before doing anything else:" "context prompt has the lead instruction"
has "$ctx" "type: ai-global-profile"                       "context prompt embeds the global profile"
has "$ctx" "Shared Standards"                              "context prompt embeds the standards note"
has "$ctx" "_projects/demoproj.md"                         "context prompt references the project note"
has "$ctx" "ai-mem-search"                                 "context prompt tells the agent ai-mem-search exists"
has "$ctx" "ai-mem-lint"                                   "context prompt tells the agent ai-mem-lint exists"
has "${AI_MEM_ACTIVE_SESSION_LOG:-}" "$AI_MEM_ROOT"        "active session log is exported under the vault"
has "${AI_MEM_ACTIVE_SESSION_LOG:-}" "demoproj"            "active session log belongs to this project"
is "${AI_MEM_ACTIVE_GIT_DIR:-}" "${WORK:A}/.git"         "the launch repo's git dir is exported for the hooks"

# --- 4b. prior session's Session Outcome bullets inline directly, no extra file
PREVLOG="$AI_MEM_SESSION_DIR/demoproj/demoproj-2026-08-20_10-00-00.md"
cat > "$PREVLOG" <<'EOF'
---
date: 2026-08-20
---

# Session Outcome
* **High-Level Summary:** built the thing
* **Important Decisions:** used option B
* **Constraints / Blockers:** none
* **Next Step:** ship it
EOF

inline_ctx="$(__ai_mem_context_prompt "$project_note" "$PREVLOG" "$session_note")"
has   "$inline_ctx" "used option B"                                    "prior session bullets are extracted and inlined directly from the log"
hasnt "$inline_ctx" "Read the latest prior session log for continuity" "no read-instruction fallback text when bullets are found"

nodigest_ctx="$(AI_MEM_NO_DIGEST=1 __ai_mem_context_prompt "$project_note" "$PREVLOG" "$session_note")"
hasnt "$nodigest_ctx" "used option B"                                    "AI_MEM_NO_DIGEST skips inlining even when bullets exist"
has   "$nodigest_ctx" "Read the latest prior session log for continuity" "AI_MEM_NO_DIGEST falls back to the read instruction"

# An untouched template (still has [bracket] placeholders) must not be inlined
# as if it were real content.
UNFILLEDLOG="$AI_MEM_SESSION_DIR/demoproj/demoproj-2026-08-21_10-00-00.md"
cat > "$UNFILLEDLOG" <<'EOF'
# Session Outcome
* **High-Level Summary:** [What changed or was decided]
* **Important Decisions:** [Durable decisions only]
* **Constraints / Blockers:** [What is still limiting progress]
* **Next Step:** [Most important follow-up]
EOF
unfilled_ctx="$(__ai_mem_context_prompt "$project_note" "$UNFILLEDLOG" "$session_note")"
has   "$unfilled_ctx" "Read the latest prior session log for continuity" "an untouched template's bracket placeholders fall back to the read instruction"
hasnt "$unfilled_ctx" "What changed or was decided"                     "bracket placeholder text is never inlined as if it were real content"

# A field written as a bare label with nested bullets under it must inline
# those bullets. Reading only the label line showed "—", which tells the next
# agent there were no decisions when the log held a list of them.
NESTEDLOG="$AI_MEM_SESSION_DIR/demoproj/demoproj-2026-08-22_10-00-00.md"
cat > "$NESTEDLOG" <<'EOF'
# Session Outcome
* **High-Level Summary:** shipped the cache
  - also fixed the menu
* **Important Decisions:**
  - keep footer config additive
    - unset means today's footer

  - audits stay view-only
* **Constraints / Blockers:** none
* **Next Step:** promote develop

# Work log
  - indented line after a heading is not part of any field
EOF
nested_ctx="$(__ai_mem_context_prompt "$project_note" "$NESTEDLOG" "$session_note")"
has   "$nested_ctx" "**Decisions:** keep footer config additive; unset means today's footer; audits stay view-only" \
  "nested bullets under a bare label are inlined, blank lines inside the list included"
has   "$nested_ctx" "**Summary:** shipped the cache; also fixed the menu" "nested bullets after an inline value are appended"
has   "$nested_ctx" "**Blockers:** none"                                "the next top-level bullet ends the previous field"
hasnt "$nested_ctx" "indented line after a heading"                     "a heading ends the field even if indented lines follow"
# --- 5. commit-ready token is written and matches the shell -------------------
token_file="$AI_MEM_ROOT/_session_logs/.context-ready/demoproj.token"
exists "$token_file"                                       "ai-context writes the commit-ready token file"
is "$(sed -n 1p "$token_file")" "${AI_MEM_CONTEXT_TOKEN:-}" "token file matches the exported token"

# --- 6. config-driven skill picker -------------------------------------------
AI_MEM_SKILL_ORDER=()
is "$(__ai_session_modes_pick </dev/null)" "" "picker is empty when no skills are registered"
AI_MEM_SKILL_ORDER=(terse)
picked="$(printf 'y\n' | __ai_session_modes_pick)"
is "$picked" "terse"                                            "picker returns a skill answered yes"
is "$(printf 'n\n' | __ai_session_modes_pick)" ""                "picker drops a skill answered no"
print -r -- "y" | __ai_session_start faketest >/dev/null 2>&1
has "$(<"$CAPTURE")" "Respond tersely" \
  "a skill picked at the terminal prompt reaches the harness's opening message"

AI_MEM_NONINTERACTIVE=1
AI_MEM_MANUAL_SKILLS=""
print -r -- "y" | __ai_session_start faketest >/dev/null 2>&1
hasnt "$(<"$CAPTURE")" "Respond tersely" \
  "noninteractive *-start skips the terminal skill picker"
__ai_session_start faketest --mode rpc --extension /tmp/t3-extension.ts >/dev/null 2>&1
hasnt "$(<"$CAPTURE")" "--mode rpc" \
  "noninteractive transport arguments stay out of the memory prompt"
hasnt "$(<"$CAPTURE")" "t3-extension.ts" \
  "noninteractive extension paths stay out of the memory prompt"
unset AI_MEM_NONINTERACTIVE AI_MEM_MANUAL_SKILLS
has "$(__ai_session_modes_instructions terse)" "Respond tersely" "instructions inject the chosen skill's block"

# --- 7. launcher generation ---------------------------------------------------
for a in claude codex gemini cursor opencode omp faketest; do
  succeeds "typeset -f ${a}-start" "generated launcher: ${a}-start"
done
fails 'typeset -f bogus-start' "no launcher for an unregistered agent"

# The new setting is the source of truth; the old variable remains accepted
# for existing installs but must not override an explicit harness list.
HARNESS_CONFIG_OUT="$(AI_MEM_ROOT="$(mktemp -d)/_Ai_Memory" AI_MEM_HARNESSES=omp AI_MEM_AGENTS=codex zsh -c '
  source "'$REPO_ROOT'/shell/ai-mem.zsh"
  typeset -f omp-start >/dev/null && echo omp-start
  typeset -f codex-start >/dev/null && echo codex-start
' 2>/dev/null)"
has "$HARNESS_CONFIG_OUT" "omp-start" "AI_MEM_HARNESSES selects the requested launcher"
hasnt "$HARNESS_CONFIG_OUT" "codex-start" "AI_MEM_HARNESSES overrides the compatibility alias"

# A preferred harness lets a familiar entry point (for example codex-start)
# route through another harness without changing the user's muscle memory.
PREFERRED_CAPTURE="$(mktemp)"
__ai_adapter_preferredtest() { print -r -- "$1" > "$PREFERRED_CAPTURE"; }
preferredtest() { :; }
AI_MEM_PREFERRED_HARNESS=preferredtest
__ai_session_start codex </dev/null >/dev/null 2>&1
has "$(<"$PREFERRED_CAPTURE")" "Read these notes before doing anything else:" \
   "preferred harness receives the codex-start session"
unset AI_MEM_PREFERRED_HARNESS

# A same-named alias from another plugin (e.g. ai-prompt-search wraps
# claude-start/codex-start as aliases) used to make zsh refuse to `eval` the
# launcher function at all: "defining function based on alias", parse error
# near '()'. Re-source in a throwaway shell with that alias predefined.
ALIAS_CONFLICT_OUT="$(AI_MEM_ROOT="$(mktemp -d)/_Ai_Memory" zsh -c '
  alias claude-start="echo should-not-run"
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  typeset -f claude-start >/dev/null && echo is-function || echo not-a-function
' 2>&1)"
has   "$ALIAS_CONFLICT_OUT" "is-function"   "a pre-existing same-named alias does not break launcher generation"
hasnt "$ALIAS_CONFLICT_OUT" "parse error"    "no parse error when a launcher name collides with an existing alias"

# --- 7b. stale-shell detection ------------------------------------------------
# An already-open shell keeps the function definitions it loaded at startup,
# so editing the module or upgrading the package changes nothing there. The
# launcher would otherwise run, report success, and silently use months-old
# behaviour. Copy the module to a temp dir so the test can mutate it without
# touching the repo.
STALEDIR="$(mktemp -d)"
cp "$REPO_ROOT/shell/ai-mem.zsh" "$REPO_ROOT/shell/adapters.zsh" "$STALEDIR/"
STALE_FRESH_OUT="$(AI_MEM_ROOT="$(mktemp -d)/_Ai_Memory" zsh -c "
  source '$STALEDIR/ai-mem.zsh'
  __ai_session_start bogus </dev/null
" 2>&1)"
hasnt "$STALE_FRESH_OUT" "older copy" "no stale warning when the loaded module matches the file on disk"

STALE_CHANGED_OUT="$(AI_MEM_ROOT="$(mktemp -d)/_Ai_Memory" zsh -c "
  source '$STALEDIR/ai-mem.zsh'
  printf '\n# edited after this shell sourced it\n' >> '$STALEDIR/ai-mem.zsh'
  __ai_session_start bogus </dev/null
" 2>&1)"
has "$STALE_CHANGED_OUT" "older copy"      "warns when the module changed after this shell sourced it"
has "$STALE_CHANGED_OUT" "source ~/.zshrc" "the stale warning names the concrete fix"
rm -rf "$STALEDIR"

# --- 8. adapter dispatch: unknown agent errors, known agent gets the prompt ---
fails '__ai_session_start bogus </dev/null' "dispatch fails for an agent with no adapter"
faketest-start </dev/null >/dev/null 2>&1
has "$(<"$CAPTURE")" "Read these notes before doing anything else:" "adapter receives the assembled memory prompt"
has "$(<"$CAPTURE")" "demoproj"                                     "assembled prompt carries project context"

# --- 8b. missing agent CLI is blocked before a session log is created ---------
ghost_before="$(find "$AI_MEM_SESSION_DIR" -name 'demoproj-*.md' 2>/dev/null | wc -l | tr -d ' ')"
ghost_out="$(ghost-start </dev/null 2>&1)"; ghost_rc=$?
[[ $ghost_rc -ne 0 ]] && ok "missing agent CLI makes the launcher fail" || nok "missing agent CLI makes the launcher fail"
has "$ghost_out" "not found on PATH" "missing agent CLI prints a clear message"
ghost_after="$(find "$AI_MEM_SESSION_DIR" -name 'demoproj-*.md' 2>/dev/null | wc -l | tr -d ' ')"
is "$ghost_after" "$ghost_before" "missing agent CLI creates no stray session log"

# --- 9. ai-note appends under Live Notes -------------------------------------
ai-note "wired the payment webhook" >/dev/null
today_log="$(__ai_mem_today_session_log demoproj)"
has "$(<"$today_log")" "### Live Notes"           "ai-note creates the Live Notes section"
has "$(<"$today_log")" "wired the payment webhook" "ai-note appends the note text"

# --- 9b. ai-lesson files a cross-project Problem/Solution note under _lessons/
LESSON_FILE="$AI_MEM_ROOT/_lessons/rate-limiting.md"
fails 'ai-lesson' "ai-lesson fails without a topic"
fails 'ai-lesson rate-limiting' "ai-lesson fails without a problem"
fails 'ai-lesson rate-limiting "fixed window lost bursts"' "ai-lesson fails without a solution"
succeeds 'ai-lesson rate-limiting "fixed window lost bursts" "token bucket beat fixed window for bursty traffic"' \
  "ai-lesson accepts a topic, problem, and solution"
exists "$LESSON_FILE" "ai-lesson creates _lessons/<topic-slug>.md"
has "$(<"$LESSON_FILE")" "### Problem"                  "ai-lesson writes a Problem header"
has "$(<"$LESSON_FILE")" "fixed window lost bursts"      "ai-lesson appends the problem text"
has "$(<"$LESSON_FILE")" "### Solution"                 "ai-lesson writes a Solution header"
has "$(<"$LESSON_FILE")" "token bucket beat fixed window" "ai-lesson appends the solution text"
has "$(<"$LESSON_FILE")" "[[demoproj]]" "ai-lesson tags the entry with a project wikilink, not a plain bracket"
ai-lesson "Rate Limiting!!" "second problem, same topic" "second solution" >/dev/null
is "$(grep -c '^## ' "$LESSON_FILE")" "2" "ai-lesson slugifies the topic so a re-run appends to the same file"
# Inside the vault the cwd names the vault's own repo, not a project: use the
# active session's project, or refuse. The vault here is a git repo, as a real
# backed-up vault is; that is where the old code tagged the repo's name.
GITVAULT="$(mktemp -d)/vaultrepo"; mkdir -p "$GITVAULT/_Ai_Memory/_lessons"; git -C "$GITVAULT" init -q
( cd "$GITVAULT/_Ai_Memory/_lessons" && AI_MEM_ROOT="$GITVAULT/_Ai_Memory" AI_MEM_ACTIVE_PROJECT=realproj \
    ai-lesson in-vault-check "p" "s" >/dev/null 2>&1 )
has "$(<"$GITVAULT/_Ai_Memory/_lessons/in-vault-check.md" 2>/dev/null)" "[[realproj]]" \
  "ai-lesson run inside the vault tags the active session's project, not the vault repo"
fails '( cd "$GITVAULT/_Ai_Memory/_lessons" && AI_MEM_ROOT="$GITVAULT/_Ai_Memory" AI_MEM_ACTIVE_PROJECT= ai-lesson in-vault-none "p" "s" )' \
  "ai-lesson inside the vault with no active project refuses instead of guessing"
is "$(find "$GITVAULT" -name 'in-vault-none.md' | wc -l | tr -d ' ')" "0" "the refused lesson writes no file"

exists "$AI_MEM_ROOT/_lessons/_lesson_template.md" "install.sh seeds a _lesson_template.md, matching the project/session template pattern"
LESSON_TEMPLATE_BACKUP="$(<"$AI_MEM_ROOT/_lessons/_lesson_template.md")"
print -r -- $'---\ntype: ai-lesson\ntopic: "{{topic}}"\nmarker: CUSTOM-TEMPLATE-MARKER\n---\n\n# {{topic}}' > "$AI_MEM_ROOT/_lessons/_lesson_template.md"
ai-lesson custom-template-check "problem" "proves the template file drives creation, not a hardcoded string" >/dev/null
has "$(<"$AI_MEM_ROOT/_lessons/custom-template-check.md")" "CUSTOM-TEMPLATE-MARKER" \
  "ai-lesson expands _lesson_template.md (with {{topic}} substituted) for new files, not a hardcoded format"
print -r -- "$LESSON_TEMPLATE_BACKUP" > "$AI_MEM_ROOT/_lessons/_lesson_template.md"
succeeds 'ai-mem-search "token bucket"' "ai-mem-search already covers _lessons/ with no extra wiring"

# --- 9c. reinforcement (LTP): a lesson recalled more often ranks higher ------
# The count of dated entries is the reinforcement signal. A first recording is
# a plain append; a second is the same pathway firing again, which ai-lesson
# announces and ai-mem-search ranks above a once-seen lesson.
LTP_FIRST="$(ai-lesson ltp-strong "first hit ZZMARK" "solution one")"
has "$LTP_FIRST" "Appended to" "a lesson recorded once reports a plain append"
LTP_SECOND="$(ai-lesson ltp-strong "second hit ZZMARK" "solution two")"
has "$LTP_SECOND" "Reinforced" "recording the same lesson again reports reinforcement, not a plain append"
has "$LTP_SECOND" "2 recalls" "the reinforcement message counts how many times the lesson has fired"
ai-lesson ltp-weak "only hit ZZMARK" "solution only" >/dev/null
# Both are lessons, so both outrank any log; the twice-recorded one must lead.
LTP_FIRST_HIT="$(ai-mem-search ZZMARK | grep -oE 'ltp-(strong|weak)' | head -1)"
is "$LTP_FIRST_HIT" "ltp-strong" "the twice-recalled lesson ranks above the once-recalled one"

LESSON_COUNT_BEFORE="$(find "$AI_MEM_ROOT/_lessons" -type f -name '*.md' | wc -l | tr -d ' ')"
fails 'ai-lesson "!!!" "problem" "solution"' "ai-lesson rejects a topic that slugifies to nothing"
is "$(find "$AI_MEM_ROOT/_lessons" -type f -name '*.md' | wc -l | tr -d ' ')" "$LESSON_COUNT_BEFORE" \
  "a rejected topic creates no stray file"

ai-lesson "../../etc/evil" "problem" "should not escape the vault" >/dev/null
is "$(find "$AI_MEM_ROOT" -name 'evil.md' -o -name '*passwd*' 2>/dev/null)" "" \
  "ai-lesson cannot path-traverse out of _lessons/ via a crafted topic"
exists "$AI_MEM_ROOT/_lessons/etc-evil.md" "a crafted topic is slugified flat, not treated as a path"

# --- 9a. inlined notes are bounded -------------------------------------------
# Every other path into the launch prompt was already capped; the inlined
# notes were not, so a profile that grows made EVERY session in EVERY project
# more expensive, forever, with nothing reporting it.
CAPVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$CAPVAULT"
BIGNOTE="$CAPVAULT/_Global_Profile.md"
{ print -r -- "---"; print -r -- "type: reference"; print -r -- "---"
  for i in {1..600}; do print -r -- "line $i: padding that makes this note long enough to trip the cap"; done
} > "$BIGNOTE"
# Measure the way the code does: $(<file) drops the trailing newline, so
# wc -c reports one byte more than the string the cap actually sees.
BIGBODY="$(<"$BIGNOTE")"
BIGLEN=${#BIGBODY}

CAPPED="$(AI_MEM_ROOT="$CAPVAULT" AI_MEM_NOTE_MAX_CHARS=2000 __ai_mem_note_contents "$BIGNOTE")"
(( ${#CAPPED} < BIGLEN )) && ok "a long inlined note is truncated" \
                          || nok "a long inlined note is truncated"
has "$CAPPED" "truncated at 2000 of $BIGLEN chars" \
   "truncation states the real total, not just that it truncated"
has "$CAPPED" "$BIGNOTE" "truncation names the path to read the rest"
# Markdown cut mid-line can leave half a heading or an unterminated fence,
# which reads as content rather than as damage.
LASTLINE="$(print -r -- "$CAPPED" | tail -2 | head -1)"
case "$LASTLINE" in
  *"padding that makes this note long enough to trip the cap") ok "the cut lands on a line boundary" ;;
  *) nok "the cut lands on a line boundary (got [$LASTLINE])" ;;
esac

# Under the cap, nothing is touched: the notice must never appear on a note
# that fits, or every short profile would look truncated.
SMALL="$CAPVAULT/_small.md"
print -r -- "just a short note" > "$SMALL"
SMALLOUT="$(AI_MEM_ROOT="$CAPVAULT" AI_MEM_NOTE_MAX_CHARS=2000 __ai_mem_note_contents "$SMALL")"
is "$SMALLOUT" "just a short note" "a note under the cap is passed through untouched"
hasnt "$SMALLOUT" "truncated at" "a short note carries no truncation notice"

has "$(AI_MEM_ROOT="$CAPVAULT" AI_MEM_NOTE_MAX_CHARS=2000 __ai_mem_note_contents "$BIGNOTE" 2>&1 >/dev/null)" \
  "only 2000 of $BIGLEN characters" "a cut note is reported to the person who launched, not only to the agent"

# Without a cap the agent gets every line. An 8,000-char default once cut a
# user's standards in half for months.
UNCAPPED="$(unset AI_MEM_NOTE_MAX_CHARS; AI_MEM_ROOT="$CAPVAULT" __ai_mem_note_contents "$BIGNOTE")"
is "$UNCAPPED" "$BIGBODY" "by default a long note reaches the agent whole"

# --- 9b. agy (Antigravity) adapter -------------------------------------------
# agy replaced the Gemini CLI in practice. Its --prompt is an alias for
# --print, which runs one turn and exits; a launcher must open a session the
# developer keeps working in, so the adapter has to use -i. Stubbed, because
# agy is a real binary here and an unstubbed call would start a session.
AGY_CAPTURE="$(mktemp)"
agy() { printf "%s\n" "$*" > "$AGY_CAPTURE"; }
__ai_adapter_agy "AGY MEMORY PROMPT" "" </dev/null
has "$(<"$AGY_CAPTURE")" "--add-dir"         "agy adapter grants the vault with --add-dir"
has "$(<"$AGY_CAPTURE")" "$AI_MEM_ROOT"      "agy adapter passes the vault path"
has "$(<"$AGY_CAPTURE")" "AGY MEMORY PROMPT" "agy adapter hands over the memory prompt"
has "$(<"$AGY_CAPTURE")" "-i"                "agy adapter opens an interactive session, not a one-shot print"
hasnt "$(<"$AGY_CAPTURE")" "--print"         "agy adapter never uses print mode, which would exit after one turn"
unset -f agy

# --- 9c. omp adapter ----------------------------------------------------------
# omp's bare command is the interactive TUI; -p/--print is one-shot and must
# not be used by a *-start launcher.
__ai_adapter_omp "OMP MEMORY PROMPT" "SESSION MODE" </dev/null
has "$(<"$OMP_CAPTURE")" "OMP MEMORY PROMPT" "omp adapter passes the memory prompt"
has "$(<"$OMP_CAPTURE")" "--add-dir $AI_MEM_ROOT" "omp adapter grants vault access"
has "$(omp_rule)" "SESSION MODE" "omp adapter injects selected session skills"
has "$(omp_rule)" $'alwaysApply: true\nagents: main\n---' "omp adapter sends the shared text as an always-on rule for the main agent"
hasnt "$(<"$OMP_CAPTURE")" "--print" "omp adapter does not use one-shot print mode"

# The usage snapshot asks the providers online, and must not hold up the start.
OMP_SLOW_BIN="$(mktemp -d)"
print -r -- $'#!/bin/sh\necho $$ > "$0.pid"\nexec sleep 30' > "$OMP_SLOW_BIN/omp"
chmod +x "$OMP_SLOW_BIN/omp"
usage_with() { ( unset -f omp; path=("$OMP_SLOW_BIN" $path); "$@" ) }
SECONDS=0
AI_MEM_OMP_USAGE_TIMEOUT=1 usage_with __ai_omp_usage_snapshot > "$OMP_SLOW_BIN/said"
(( SECONDS < 10 )) && ok "a usage check that hangs does not hold up omp" || nok "a usage check that hangs does not hold up omp (took ${SECONDS}s)"
has "$(<"$OMP_SLOW_BIN/said")" "starting without it" "omp adapter says that the usage snapshot is left out"
sleep 1
[[ "$(<"$OMP_SLOW_BIN/omp.pid")" == <2-> ]] && ok "the hanging usage check did run" || nok "the hanging usage check did run"
fails 'kill -0 "$(<"$OMP_SLOW_BIN/omp.pid")"' "a usage check that hangs is ended"
print -r -- $'#!/bin/sh\nsleep 1\necho "Claude 7 days"\necho "12% used"' > "$OMP_SLOW_BIN/omp"
has "$(usage_with __ai_omp_usage_snapshot)" $'Claude 7 days\n12% used' "omp adapter shows the whole usage snapshot"
rm -rf "$OMP_SLOW_BIN"

# GUI clients still invoke the literal omp-start function. RPC moves the
# assembled opening prompt into the system channel because no user turn exists
# when the process starts.
AI_MEM_NONINTERACTIVE=1
print -r -- "y" | omp-start --mode rpc >/dev/null 2>&1
OMP_RPC_CAPTURE="$(<"$OMP_CAPTURE")"
has "$OMP_RPC_CAPTURE" "--mode rpc" \
  "literal omp-start preserves RPC transport arguments"
has "$OMP_RPC_CAPTURE" "BEGIN AI MEMORY CONTEXT" \
  "literal omp-start injects assembled vault context into RPC"
OMP_RPC_RULE="$(omp_rule)"
OMP_RPC_PLUGIN="$(omp_plugin_dir)"
has "$OMP_RPC_RULE" "Read these notes before doing anything else:" \
  "literal omp-start carries the vault notes into RPC"
has "$OMP_RPC_RULE" "type: ai-global-profile" \
  "the shared rule holds the global profile"
hasnt "$OMP_RPC_CAPTURE" "type: ai-global-profile" \
  "the global profile is not sent a second time in the per-session prompt"
has "$OMP_RPC_CAPTURE" "Active session log: $AI_MEM_ROOT" \
  "the per-session prompt names the session log"
hasnt "$OMP_RPC_RULE" "demoproj" \
  "the shared rule holds nothing about the project or the session"
hasnt "$OMP_RPC_RULE" "Respond tersely" \
  "noninteractive RPC does not wait for or apply terminal skill answers"
# One changed character in the shared text costs every new session the cache.
( cd "$(mktemp -d)" && git init -q . && omp-start --mode rpc >/dev/null 2>&1 )
[[ -n "$OMP_RPC_PLUGIN" ]] && is "$(omp_plugin_dir)" "$OMP_RPC_PLUGIN" \
  "a session in another project shares the same text, so OMP can reuse its cache"
omp-start --mode rpc >/dev/null 2>&1
has "$(<"$token_file")" "source=omp-start" \
  "literal omp-start records itself as the context source"
AI_MEM_MANUAL_SKILLS=terse
omp-start --mode rpc >/dev/null 2>&1
has "$(omp_rule)" "Respond tersely" \
  "noninteractive RPC applies explicitly configured skills without prompting"
unset AI_MEM_MANUAL_SKILLS
XDG_CACHE_HOME=/dev/null omp-start --mode rpc >/dev/null 2>&1
has "$(<"$OMP_CAPTURE")" "type: ai-global-profile" \
  "an unwritable cache folder falls back to sending the notes per session"
hasnt "$(<"$OMP_CAPTURE")" "--plugin-dir" \
  "an unwritable cache folder is not handed to omp"
unset AI_MEM_NONINTERACTIVE

# The suite pins its own AI_MEM_HARNESSES above, so assert the SHIPPED default
# instead: without agy in it, a real user gets "command not found" from
# agy-start with no sign that an adapter exists.
has "$(<"$REPO_ROOT/shell/ai-mem.zsh")" "AI_MEM_HARNESSES:=" \
   "AI_MEM_HARNESSES is the preferred launcher setting"
has "$(<"$REPO_ROOT/shell/ai-mem.zsh")" "opencode omp" \
   "omp is in the shipped default AI_MEM_HARNESSES"
typeset -f agy-start >/dev/null \
  && ok "agy-start is generated" \
  || nok "agy-start is generated"

# --- 10. cursor adapter: prompt to cursor-agent, skills to the rule file ------
# cursor has no headless prompt path; the adapter persists the session's skills
# as an always-apply rule instead. Verify that offline with the GUI launch stubbed.
CURSOR_HOME="$(mktemp -d)"; _OLDHOME="$HOME"; export HOME="$CURSOR_HOME"
open()   { : ; }   # stub `open -a Cursor`
# Both entry points are stubbed before any adapter call. cursor-agent is a
# real binary on a developer machine, and the adapter now prefers it -- an
# unstubbed test would shell out to the installed CLI and, on a logged-in
# machine, actually start an agent session.
cursor() { : ; }
cursor-agent() { : ; }
CRULE="$HOME/.cursor/rules/_ai-session.mdc"
__ai_adapter_cursor "mem" "SESSION SKILL BLOCK" </dev/null
exists "$CRULE"                                "cursor adapter writes the managed rule file"
has "$(<"$CRULE")" "SESSION SKILL BLOCK"       "cursor rule carries the session skill block"
__ai_adapter_cursor "mem" "" </dev/null
[[ ! -e "$CRULE" ]] && ok "cursor adapter clears the rule when no skills are chosen" \
                    || nok "cursor adapter clears the rule when no skills are chosen"
# Cursor ships two entry points and only one of them can take a prompt.
# `cursor-agent` accepts it positionally; the `cursor` GUI has no prompt path,
# so preferring the GUI silently discards the whole memory prompt -- the
# agent starts with no vault context and nothing reports a failure.
CURSOR_CAPTURE="$(mktemp)"
cursor-agent() { print -r -- "$1" > "$CURSOR_CAPTURE"; }
__ai_adapter_cursor "MEMORY PROMPT BODY" "" </dev/null
is "$(<"$CURSOR_CAPTURE")" "MEMORY PROMPT BODY" \
   "cursor adapter hands the memory prompt to cursor-agent"

# And it must be preferred over the GUI when both exist.
: > "$CURSOR_CAPTURE"
GUI_CAPTURE="$(mktemp)"
cursor() { print -r -- "gui-launched" > "$GUI_CAPTURE"; }
__ai_adapter_cursor "PREFER AGENT" "" </dev/null
is "$(<"$CURSOR_CAPTURE")" "PREFER AGENT" "cursor adapter prefers cursor-agent over the GUI"
is "$(<"$GUI_CAPTURE")"    ""             "cursor adapter does not also launch the GUI"
unfunction cursor-agent 2>/dev/null

unfunction open cursor 2>/dev/null
export HOME="$_OLDHOME"

# --- 12. session-summary.sh optionally backs up a git-backed vault -----------
GITVAULT="$(mktemp -d)"
git -C "$GITVAULT" init -q
git -C "$GITVAULT" config user.email t@t.com
git -C "$GITVAULT" config user.name t
mkdir -p "$GITVAULT/proj"
GITVAULT_LOG="$GITVAULT/proj/hooklog.md"
print -r -- $'---\ndate: 2026-08-28\n---\n\n# Session Outcome' > "$GITVAULT_LOG"
git -C "$GITVAULT" add -A && git -C "$GITVAULT" commit -q -m "initial vault state"

AI_MEM_ROOT="$GITVAULT" AI_MEM_ACTIVE_SESSION_LOG="$GITVAULT_LOG" \
  bash "$REPO_ROOT/hooks/claude/session-summary.sh"
is "$(git -C "$GITVAULT" status --short)" ""                     "vault backup hook leaves the git-backed vault clean after committing"
has "$(git -C "$GITVAULT" log --oneline -1)" "vault backup"       "vault backup hook creates a commit"

NOGITVAULT="$(mktemp -d)/not_a_git_repo"
mkdir -p "$NOGITVAULT/proj"
NOGITVAULT_LOG="$NOGITVAULT/proj/hooklog.md"
print -r -- $'---\ndate: 2026-08-28\n---' > "$NOGITVAULT_LOG"
succeeds 'AI_MEM_ROOT="$NOGITVAULT" AI_MEM_ACTIVE_SESSION_LOG="$NOGITVAULT_LOG" bash "$REPO_ROOT/hooks/claude/session-summary.sh"' \
  "vault backup hook no-ops cleanly when the vault isn't git-backed"

# --- ai-note/ai-lesson trigger a real vault backup too, not just the Stop
# hook -- Stop can silently never fire, so a note must be durable the moment
# it's written.
NOTEVAULT="$(mktemp -d)"
git -C "$NOTEVAULT" init -q
git -C "$NOTEVAULT" config user.email t@t.com
git -C "$NOTEVAULT" config user.name t

NOTEWORK="$(mktemp -d)/repo"
mkdir -p "$NOTEWORK"
git -C "$NOTEWORK" init -q
git -C "$NOTEWORK" config user.email t@t.com
git -C "$NOTEWORK" config user.name t
git -C "$NOTEWORK" commit --allow-empty -q -m init

AI_MEM_ROOT="$NOTEVAULT" zsh -c '
  "'"$REPO_ROOT"'/install.sh" >/dev/null 2>&1
  git -C "'"$NOTEVAULT"'" add -A && git -C "'"$NOTEVAULT"'" commit -q -m "seed" 2>/dev/null
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  cd "'"$NOTEWORK"'"
  ai-note "backup smoke test" >/dev/null
'
has "$(git -C "$NOTEVAULT" log --oneline -1)" "vault backup" "ai-note triggers a real vault backup commit, not just the Stop hook"

# --- ai-mem-vault-backup: the public entry point anything else can call
# (e.g. the update-session-log skill, which edits files directly and never
# goes through ai-note/ai-lesson).
echo "more" >> "$NOTEVAULT/_Global_Profile.md"
BACKUP_OUT="$(AI_MEM_ROOT="$NOTEVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-vault-backup
')"
has "$BACKUP_OUT" "pushed" "ai-mem-vault-backup reports pushed when there is something to commit"
is "$(git -C "$NOTEVAULT" status --short)" "" "ai-mem-vault-backup leaves the vault clean after committing"
BACKUP_OUT2="$(AI_MEM_ROOT="$NOTEVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-vault-backup
')"
has "$BACKUP_OUT2" "nothing to commit" "ai-mem-vault-backup reports nothing to commit on a clean tree"

# A concurrent Stop from a second terminal must skip cleanly, not crash --
# and a lock abandoned by a crashed run must not wedge every future backup.
LOCKVAULT="$(mktemp -d)"
git -C "$LOCKVAULT" init -q
git -C "$LOCKVAULT" config user.email t@t.com
git -C "$LOCKVAULT" config user.name t
mkdir -p "$LOCKVAULT/proj"
LOCKVAULT_LOG="$LOCKVAULT/proj/hooklog.md"
echo "# Session Outcome" > "$LOCKVAULT_LOG"
git -C "$LOCKVAULT" add -A && git -C "$LOCKVAULT" commit -q -m init

mkdir "$LOCKVAULT/.git/aimem-backup.lock"
echo "more" >> "$LOCKVAULT_LOG"
succeeds 'AI_MEM_ROOT="$LOCKVAULT" AI_MEM_ACTIVE_SESSION_LOG="$LOCKVAULT_LOG" bash "$REPO_ROOT/hooks/claude/session-summary.sh"' \
  "vault backup hook exits cleanly when another process holds a fresh lock"
exists "$LOCKVAULT/.git/aimem-backup.lock" "a fresh, contended lock is left untouched, not stolen"
is "$(git -C "$LOCKVAULT" log --oneline | wc -l | tr -d ' ')" "1" "no backup commit happens while the lock is held by someone else"
rmdir "$LOCKVAULT/.git/aimem-backup.lock"

mkdir "$LOCKVAULT/.git/aimem-backup.lock"
touch -t "$(date -v-61S '+%Y%m%d%H%M.%S' 2>/dev/null || date -d '61 seconds ago' '+%Y%m%d%H%M.%S')" "$LOCKVAULT/.git/aimem-backup.lock"
AI_MEM_ROOT="$LOCKVAULT" AI_MEM_ACTIVE_SESSION_LOG="$LOCKVAULT_LOG" bash "$REPO_ROOT/hooks/claude/session-summary.sh"
is "$(git -C "$LOCKVAULT" log --oneline | wc -l | tr -d ' ')" "2" "a lock older than 60s is reclaimed and the backup proceeds"

# --- 12b. pre-compact.sh nudges once, then gets out of the way ----------------
PCVAULT="$(mktemp -d)"
mkdir -p "$PCVAULT/proj"
PCVAULT_LOG="$PCVAULT/proj/pclog.md"
echo "# Session Outcome" > "$PCVAULT_LOG"

pc_out="$(AI_MEM_ACTIVE_SESSION_LOG="$PCVAULT_LOG" bash "$REPO_ROOT/hooks/claude/pre-compact.sh" 2>&1)"
pc_rc=$?
is "$pc_rc" "2"                          "pre-compact hook blocks the first auto-compact"
has "$pc_out" "ai-note"                  "pre-compact hook's block message points at ai-note"
exists "${PCVAULT_LOG%.md}.precompact-nudged" "pre-compact hook leaves a one-shot marker"

succeeds 'AI_MEM_ACTIVE_SESSION_LOG="$PCVAULT_LOG" bash "$REPO_ROOT/hooks/claude/pre-compact.sh"' \
  "pre-compact hook allows every compact attempt after the first nudge"

succeeds 'env -u AI_MEM_ACTIVE_SESSION_LOG bash "$REPO_ROOT/hooks/claude/pre-compact.sh"' \
  "pre-compact hook no-ops outside a claude-start session"

# --- 12c. hooks write only in the repo the session was launched in ------------
# Launcher exports outlive the agent in the user's shell. A later plain
# `claude` in another repo inherits them, and once wrote that repo's commits
# into the wrong project's log.
GUARD_A="$(mktemp -d)/repo-a"; GUARD_B="$(mktemp -d)/repo-b"
for r in "$GUARD_A" "$GUARD_B"; do
  mkdir -p "$r"; git -C "$r" init -q
  git -C "$r" -c user.email=t@t.com -c user.name=t commit -q --allow-empty -m init
done
git -C "$GUARD_A" worktree add -q "${GUARD_A}-wt" 2>/dev/null
GUARD_LOG="$(mktemp -d)/guard.md"
print -r -- "# Session Outcome" > "$GUARD_LOG"
guard_hook() {  # guard_hook <dir> <hook>: run a hook from <dir> as a session launched in repo A
  (cd "$1" && AI_MEM_ROOT="$(mktemp -d)" AI_MEM_ACTIVE_GIT_DIR="${GUARD_A:A}/.git" \
    AI_MEM_ACTIVE_SESSION_LOG="$GUARD_LOG" bash "$REPO_ROOT/hooks/claude/$2" >/dev/null 2>&1)
}
guard_hook "$GUARD_B" session-start.sh
[[ ! -e "${GUARD_LOG%.md}.startsha" ]] && ok "session-start hook skips a repo the session was not launched in" \
  || nok "session-start hook skips a repo the session was not launched in"
guard_hook "$GUARD_B" session-summary.sh
hasnt "$(<"$GUARD_LOG")" "Auto Session Log" "session-summary hook skips a repo the session was not launched in"
guard_hook "${GUARD_A}-wt" session-start.sh
exists "${GUARD_LOG%.md}.startsha"            "session-start hook runs in a worktree of the launch repo"
guard_hook "${GUARD_A}-wt" session-summary.sh
has "$(<"$GUARD_LOG")" "Auto Session Log"   "session-summary hook runs in a worktree of the launch repo"

# ai-note appends at EOF, below the auto block. The next Stop rewrites the
# block and once cut from its marker to EOF, which erased every such note.
print -r -- $'\n### Live Notes\n\n- 10:00 keep this note' >> "$GUARD_LOG"
guard_hook "${GUARD_A}-wt" session-summary.sh
print -r -- $'\n- 10:05 and this later one' >> "$GUARD_LOG"
guard_hook "${GUARD_A}-wt" session-summary.sh
has "$(<"$GUARD_LOG")" "keep this note"          "session-summary hook keeps a note written below the auto block"
has "$(<"$GUARD_LOG")" "and this later one"      "session-summary hook keeps a note appended after a rewrite"
is "$(grep -c '^## Auto Session Log' "$GUARD_LOG")" "1" "session-summary hook leaves exactly one auto block"

# --- 13. ai-mem-lint catches broken/orphaned links -----------------------------
LINTVAULT="$(mktemp -d)"
mkdir -p "$LINTVAULT/_session_logs/lintproj" "$LINTVAULT/_projects"
cat > "$LINTVAULT/_session_logs/lintproj/lintproj-2026-08-28_10-00-00.md" <<'EOF'
---
type: ai-session-log
date: 2026-08-28
project: "[[lintproj]]"
previous: ""
---
EOF
: > "$LINTVAULT/_projects/lintproj.md"

_OLD_SESSION_DIR="$AI_MEM_SESSION_DIR"
_OLD_PROJECT_DIR="$AI_MEM_PROJECT_DIR"
AI_MEM_SESSION_DIR="$LINTVAULT/_session_logs"
AI_MEM_PROJECT_DIR="$LINTVAULT/_projects"

LINTOUT="$(ai-mem-lint)"; LINTEXIT=$?
is  "$LINTEXIT" "0"                        "ai-mem-lint reports clean on a well-linked vault"
has "$LINTOUT" "ok: vault links are clean" "ai-mem-lint's clean message"

# Break it three ways: no project link, dangling previous, orphaned project note.
cat > "$LINTVAULT/_session_logs/lintproj/lintproj-2026-08-28_11-00-00.md" <<'EOF'
---
date: 2026-08-28
project: plain-text
previous: "[[does-not-exist]]"
---
EOF
: > "$LINTVAULT/_projects/orphanproj.md"

LINTOUT2="$(ai-mem-lint)"; LINTEXIT2=$?
is  "$LINTEXIT2" "1"                    "ai-mem-lint exits non-zero when issues exist"
has "$LINTOUT2" "orphaned session log"  "ai-mem-lint catches a missing project link"
has "$LINTOUT2" "dangling previous link" "ai-mem-lint catches a dangling previous link"
has "$LINTOUT2" "unreferenced project note" "ai-mem-lint catches an unreferenced project note"

# ai-mem-sleep moves older logs into _archive/; a previous link to one still
# resolves in Obsidian (by basename), so it is not dangling.
mkdir -p "$LINTVAULT/_session_logs/lintproj/_archive"
: > "$LINTVAULT/_session_logs/lintproj/_archive/archived-log.md"
sed -i.bak 's/does-not-exist/archived-log/' "$LINTVAULT/_session_logs/lintproj/lintproj-2026-08-28_11-00-00.md"
hasnt "$(ai-mem-lint)" "dangling previous link" "ai-mem-lint resolves a previous link into the project's _archive/"

AI_MEM_SESSION_DIR="$_OLD_SESSION_DIR"
AI_MEM_PROJECT_DIR="$_OLD_PROJECT_DIR"

# --- 13b. ai-mem-sleep decays old session logs, and never a lesson -----------
_SLEEP_OLD_ROOT="$AI_MEM_ROOT"; _SLEEP_OLD_SESS="$AI_MEM_SESSION_DIR"
SLEEPVAULT="$(mktemp -d)/_Ai_Memory"
export AI_MEM_ROOT="$SLEEPVAULT"
export AI_MEM_SESSION_DIR="$SLEEPVAULT/_session_logs"
mkdir -p "$AI_MEM_SESSION_DIR/sleepproj" "$SLEEPVAULT/_lessons"
for d in 2026-09-01 2026-09-02 2026-09-03 2026-09-04 2026-09-05; do
  echo "recent SLEEPNEEDLE" > "$AI_MEM_SESSION_DIR/sleepproj/sleepproj-${d}_10-00-00.md"
done
for d in 2020-01-01 2020-02-02; do
  echo "ancient SLEEPNEEDLE" > "$AI_MEM_SESSION_DIR/sleepproj/sleepproj-${d}_10-00-00.md"
done
echo "durable SLEEPNEEDLE" > "$SLEEPVAULT/_lessons/sleep-keep.md"

SLEEP_DRY="$(AI_MEM_SLEEP_KEEP=5 ai-mem-sleep 2>/dev/null)"
has "$SLEEP_DRY" "2 log(s) to archive"  "ai-mem-sleep dry run reports the archivable logs"
has "$SLEEP_DRY" "Re-run with --apply"  "ai-mem-sleep dry run moves nothing"
is "$(find "$AI_MEM_SESSION_DIR/sleepproj" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')" "7" \
  "ai-mem-sleep dry run leaves every log in place"
# A shell that carries the functions but not the derived exports (Claude Code's
# Bash tool snapshot) must still find the logs from AI_MEM_ROOT alone.
has "$(unset AI_MEM_SESSION_DIR; AI_MEM_SLEEP_KEEP=5 ai-mem-sleep 2>/dev/null)" "2 log(s) to archive" \
  "ai-mem-sleep derives the session dir from AI_MEM_ROOT when AI_MEM_SESSION_DIR is unset"

AI_MEM_SLEEP_KEEP=5 ai-mem-sleep --apply >/dev/null 2>&1
is "$(find "$AI_MEM_SESSION_DIR/sleepproj" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')" "5" \
  "ai-mem-sleep --apply keeps the newest five logs hot"
is "$(find "$AI_MEM_SESSION_DIR/sleepproj/_archive" -name '*.md' 2>/dev/null | wc -l | tr -d ' ')" "2" \
  "ai-mem-sleep --apply archives the two ancient logs, not deletes them"
exists "$SLEEPVAULT/_lessons/sleep-keep.md" "ai-mem-sleep never touches a lesson"
SLEEP_SEARCH="$(ai-mem-search SLEEPNEEDLE 2>/dev/null)"
hasnt "$SLEEP_SEARCH" "ancient SLEEPNEEDLE" "ai-mem-search skips archived session logs"
has   "$SLEEP_SEARCH" "durable SLEEPNEEDLE" "the lesson stays in the hot search path"

# --- 13c. ai-mem-sleep edges: age gate, keep floor, sidecars, idempotence -----
_SLEEP2_ROOT="$(mktemp -d)/_Ai_Memory"
export AI_MEM_ROOT="$_SLEEP2_ROOT"
export AI_MEM_SESSION_DIR="$_SLEEP2_ROOT/_session_logs"
mkdir -p "$AI_MEM_SESSION_DIR/aged" "$AI_MEM_SESSION_DIR/fresh" \
         "$AI_MEM_SESSION_DIR/tiny" "$AI_MEM_SESSION_DIR/loose" "$_SLEEP2_ROOT/_lessons"
# aged: seven ancient logs; the oldest carries a .startsha sidecar.
for d in 2020-01-01 2020-01-02 2020-01-03 2020-01-04 2020-01-05 2020-01-06 2020-01-07; do
  echo "aged log" > "$AI_MEM_SESSION_DIR/aged/aged-${d}_10-00-00.md"
done
echo "sha" > "$AI_MEM_SESSION_DIR/aged/aged-2020-01-01_10-00-00.startsha"
# fresh: seven logs, all dated RELATIVE to today so the age gate is tested
# regardless of when CI runs -- absolute dates would rot into the archive window.
zmodload zsh/datetime 2>/dev/null
for off in 5 12 20 30 40 55 65; do
  fd="$(strftime '%Y-%m-%d' $(( EPOCHSECONDS - off * 86400 )))"
  echo "fresh log" > "$AI_MEM_SESSION_DIR/fresh/fresh-${fd}_10-00-00.md"
done
# tiny: fewer than KEEP, so nothing is eligible however old.
for d in 2020-01-01 2020-01-02 2020-01-03; do
  echo "tiny log" > "$AI_MEM_SESSION_DIR/tiny/tiny-${d}_10-00-00.md"
done
# loose: six ancient logs plus a non-dated file that sorts past the keep window.
for d in 2020-01-01 2020-01-02 2020-01-03 2020-01-04 2020-01-05 2020-01-06; do
  echo "loose log" > "$AI_MEM_SESSION_DIR/loose/loose-${d}_10-00-00.md"
done
echo "not a dated log" > "$AI_MEM_SESSION_DIR/loose/0000-loose.md"

SLEEP2_DRY="$(AI_MEM_SLEEP_KEEP=5 AI_MEM_SLEEP_CONSOLIDATE=5 ai-mem-sleep 2>/dev/null)"
has   "$SLEEP2_DRY" "fresh: 7 hot logs" "ai-mem-sleep flags a busy project as a consolidation candidate"
hasnt "$SLEEP2_DRY" "tiny: 3 hot logs" "a project below the consolidation threshold is not flagged"

AI_MEM_SLEEP_KEEP=5 ai-mem-sleep --apply >/dev/null 2>&1
is "$(find "$AI_MEM_SESSION_DIR/fresh" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')" "7" \
  "the age gate keeps recent logs hot even when there are more than KEEP of them"
is "$(find "$AI_MEM_SESSION_DIR/fresh/_archive" -name '*.md' 2>/dev/null | wc -l | tr -d ' ')" "0" \
  "an all-recent project has nothing to archive"
is "$(find "$AI_MEM_SESSION_DIR/aged" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')" "5" \
  "the keep floor holds the newest KEEP of an all-old project hot"
is "$(find "$AI_MEM_SESSION_DIR/aged/_archive" -name '*.md' 2>/dev/null | wc -l | tr -d ' ')" "2" \
  "the rest of an all-old project is archived"
exists "$AI_MEM_SESSION_DIR/aged/_archive/aged-2020-01-01_10-00-00.startsha" \
  "a log's .startsha sidecar follows it into the archive"
is "$(find "$AI_MEM_SESSION_DIR/tiny" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')" "3" \
  "a project with fewer than KEEP logs is left untouched"
exists "$AI_MEM_SESSION_DIR/loose/0000-loose.md" "a non-dated file is never archived, even past the keep window"
AI_MEM_SLEEP_KEEP=5 ai-mem-sleep --apply >/dev/null 2>&1
is "$(find "$AI_MEM_SESSION_DIR/aged" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')" "5" \
  "a second ai-mem-sleep --apply is idempotent"

# Unfilled logs: a template nobody filled in (optionally with an Auto Session
# Log that saw no commits and a clean tree) holds nothing to recall.
_SLEEP3_ROOT="$(mktemp -d)/_Ai_Memory"
export AI_MEM_ROOT="$_SLEEP3_ROOT"
export AI_MEM_SESSION_DIR="$_SLEEP3_ROOT/_session_logs"
E="$AI_MEM_SESSION_DIR/empt"
mkdir -p "$E" "$_SLEEP3_ROOT/_lessons"
_tmpl=$'---\ntype: ai-session-log\nproject: "[[empt]]"\nprevious: "[[empt-2020-01-01_10-00-00]]"\n---\n\n# Session Outcome\n* **High-Level Summary:** [What changed or was decided]\n* **Next Step:** [Most important follow-up]\n'
_noop_auto=$'\n## Auto Session Log\n_Auto-generated 2020-01-01 10:00:00. Edit the Session Outcome section above for durable notes._\n\n* **Repo:** /tmp/x\n* **Branch:** main\n* **Commits this session:**\n- (no commits this session)\n* **Uncommitted changes at last checkpoint:**\n- (working tree clean)\n'
# Five filled ancient logs, older than three newer unfilled ones.
for d in 2020-01-01 2020-01-02 2020-01-03 2020-01-04 2020-01-05; do
  print -r -- "${_tmpl/\[What changed or was decided\]/real work}" > "$E/empt-${d}_10-00-00.md"
done
print -r -- "$_tmpl" > "$E/empt-2020-02-01_10-00-00.md"
print -r -- "$_tmpl$_noop_auto" > "$E/empt-2020-02-02_10-00-00.md"
echo sha > "$E/empt-2020-02-02_10-00-00.startsha"
print -r -- "${_tmpl}* **Next Step:** [[a-real-link]]" > "$E/empt-2020-02-03_10-00-00.md"
print -r -- "${_tmpl}${_noop_auto/- \(no commits this session\)/- abc123 fix: a commit}" > "$E/empt-2020-02-04_10-00-00.md"
_today="$(strftime '%Y-%m-%d' $EPOCHSECONDS)"
print -r -- "$_tmpl" > "$E/empt-${_today}_10-00-00.md"
has "$(AI_MEM_SLEEP_KEEP=5 ai-mem-sleep 2>/dev/null)" "empt: 2 unfilled log(s) to archive" \
  "ai-mem-sleep reports unfilled logs separately"
AI_MEM_SLEEP_KEEP=5 ai-mem-sleep --apply >/dev/null 2>&1
for d in 2020-02-01 2020-02-02; do
  exists "$E/_archive/empt-${d}_10-00-00.md" "an old unfilled log ($d) is archived regardless of KEEP"
done
exists "$E/_archive/empt-2020-02-02_10-00-00.startsha" "an unfilled log's .startsha follows it into the archive"
exists "$E/empt-${_today}_10-00-00.md" "an unfilled log from today stays: its session may still be running"
exists "$E/empt-2020-02-03_10-00-00.md" "a bullet holding a [[wikilink]] counts as content"
exists "$E/empt-2020-02-04_10-00-00.md" "an Auto Session Log with a commit counts as content"
exists "$E/empt-2020-01-03_10-00-00.md" "unfilled logs do not take KEEP slots from filled ones"
exists "$E/_archive/empt-2020-01-02_10-00-00.md" "filled logs past KEEP still decay by age"
# A log whose frontmatter fence never closes still has a body to keep.
mkdir -p "$AI_MEM_SESSION_DIR/brok"
_brok="$AI_MEM_SESSION_DIR/brok/brok-$(strftime '%Y-%m-%d' $(( EPOCHSECONDS - 3 * 86400 )))_10-00-00.md"
print -r -- $'---\ntype: ai-session-log\nproject: "[[brok]]"\nrepo_root: /x# Session Outcome\n* **High-Level Summary:**\n  * shipped the real fix' > "$_brok"
AI_MEM_SLEEP_KEEP=5 ai-mem-sleep --apply >/dev/null 2>&1
exists "$_brok" "a log with unclosed frontmatter and a body is not archived as unfilled"

export AI_MEM_ROOT="$_SLEEP_OLD_ROOT"; export AI_MEM_SESSION_DIR="$_SLEEP_OLD_SESS"

# --- 13d. ai-mem-lint ranks links to notes not written yet, not as errors ---
_LINK_ROOT="$(mktemp -d)/_Ai_Memory"
export AI_MEM_ROOT="$_LINK_ROOT"
export AI_MEM_SESSION_DIR="$_LINK_ROOT/_session_logs"
export AI_MEM_PROJECT_DIR="$_LINK_ROOT/_projects"
mkdir -p "$AI_MEM_PROJECT_DIR" "$_LINK_ROOT/_lessons"
echo "# proj" > "$AI_MEM_PROJECT_DIR/proj.md"
printf '# lesson\n\nSee [[proj]], [[proj|an alias]], and [[ghost-note]].\n' > "$_LINK_ROOT/_lessons/x.md"
# ghost-note is linked twice and lone-note once, so ghost-note ranks first.
printf '# other\n\n[[ghost-note]] and [[lone-note]]\n' > "$_LINK_ROOT/_lessons/y.md"
# A session log links proj, so the vault has no real issue left.
mkdir -p "$AI_MEM_SESSION_DIR/proj"
print -rl -- "---" "type: ai-session-log" 'project: "[[proj]]"' "---" "body" > "$AI_MEM_SESSION_DIR/proj/proj-2026-01-01_00-00-00.md"
# Not dead links: a shell test in a code span and in a fenced block, a
# template placeholder, and a folder-path link to a note that exists.
print -rl -- '# code' 'run `[[ -n $X ]]` first' '```sh' '[[ -f /tmp/y ]]' '```' \
  'template [[{{project_name}}]]' 'path [[_projects/proj]] and [[../_projects/proj]]' > "$_LINK_ROOT/_lessons/code.md"
LINK_OUT="$(ai-mem-lint 2>/dev/null)"; LINK_EXIT=$?
has   "$LINK_OUT" "3 link(s) to 2 note(s) not written yet" "ai-mem-lint counts links to notes not written yet"
has   "$LINK_OUT" "most linked: [[ghost-note]] 2, [[lone-note]] 1" "ai-mem-lint ranks them, most-linked first"
is    "$LINK_EXIT" "0"                      "a link to a note not written yet is not a lint error"
has   "$LINK_OUT" "ok: vault links are clean" "the vault is clean when only unwritten-note links remain"
hasnt "$LINK_OUT" "[[proj]]"                "a wikilink that resolves is not flagged"
hasnt "$LINK_OUT" "-n \$X"                  "a [[...]] inside inline code is not a wikilink"
hasnt "$LINK_OUT" "-f /tmp/y"               "a [[...]] inside a fenced code block is not a wikilink"
hasnt "$LINK_OUT" "{{project_name}}"        "a template placeholder is not a dangling link"
hasnt "$LINK_OUT" "[[_projects/proj]]"      "a folder-path wikilink resolves by its last segment"
hasnt "$LINK_OUT" "[[../_projects/proj]]"   "a relative folder-path wikilink resolves by its last segment"
hasnt "$LINK_OUT" "[[an alias]]"            "an aliased wikilink resolves on its target, not its alias"
export AI_MEM_ROOT="$_SLEEP_OLD_ROOT"; export AI_MEM_SESSION_DIR="$_SLEEP_OLD_SESS"
export AI_MEM_PROJECT_DIR="$_OLD_PROJECT_DIR"

# --- 13e. ai-mem-sleep-schedule generates and installs a nightly run ---------
SCHED_DRY="$(AI_MEM_ROOT="$_LINK_ROOT" ai-mem-sleep-schedule --at 02:30 2>/dev/null)"
has "$SCHED_DRY" "ai-mem-sleep --apply" "the schedule runs the bedtime pass"
has "$SCHED_DRY" "ai-mem.zsh"          "the schedule sources the module (a cron/launchd shell would not)"
has "$SCHED_DRY" "install with"        "the dry run tells you how to install it"
has "$SCHED_DRY" "export AI_MEM_ROOT=$_LINK_ROOT" \
  "the scheduled job carries the vault path (it does not read ~/.zshrc)"
if [[ "$OSTYPE" == darwin* ]]; then
  has "$(AI_MEM_ROOT="$HOME/Documents/vault/_Ai_Memory" ai-mem-sleep-schedule 2>/dev/null)" "folder that macOS protects" \
    "the schedule warns when the vault is in a macOS-protected folder"
  hasnt "$SCHED_DRY" "folder that macOS protects" "no warning for a vault outside the protected folders"
fi
SCHED_BAD="$(ai-mem-sleep-schedule --at 99:99 2>&1)"; SCHED_BAD_EXIT=$?
is  "$SCHED_BAD_EXIT" "2"              "an invalid --at time is rejected"
has "$SCHED_BAD" "HH:MM"              "the rejection names the expected format"
# Install to a throwaway target, without touching the real launchd/crontab.
if [[ "$OSTYPE" == darwin* ]]; then
  SCHED_AGENTS="$(mktemp -d)"
  AI_MEM_SLEEP_NO_LAUNCHCTL=1 AI_MEM_LAUNCHAGENTS="$SCHED_AGENTS" AI_MEM_ROOT="$_LINK_ROOT" \
    ai-mem-sleep-schedule --install --at 04:15 >/dev/null 2>&1
  exists "$SCHED_AGENTS/app.ai-mem.sleep.plist" "--install writes the launchd plist"
  has "$(<"$SCHED_AGENTS/app.ai-mem.sleep.plist")" "ai-mem-sleep --apply" "the installed plist runs the bedtime pass"
  AI_MEM_SLEEP_NO_LAUNCHCTL=1 AI_MEM_LAUNCHAGENTS="$SCHED_AGENTS" ai-mem-sleep-schedule --uninstall >/dev/null 2>&1
  is "$(find "$SCHED_AGENTS" -name '*.plist' | wc -l | tr -d ' ')" "0" "--uninstall removes the plist"
fi
# --- 14. ai-mem-search finds text across the vault -----------------------------
SEARCHVAULT="$(mktemp -d)"
mkdir -p "$SEARCHVAULT/_session_logs/searchproj1" "$SEARCHVAULT/_session_logs/searchproj2"
echo "the answer is 42" > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-01-01_00-00-00.md"
echo "nothing relevant here" > "$SEARCHVAULT/_session_logs/searchproj2/searchproj2-2026-01-01_00-00-00.md"

_OLD_AI_MEM_ROOT="$AI_MEM_ROOT"
_OLD_SESSION_DIR2="$AI_MEM_SESSION_DIR"
_OLD_PROJECT_DIR2="$AI_MEM_PROJECT_DIR"
AI_MEM_ROOT="$SEARCHVAULT"
AI_MEM_SESSION_DIR="$SEARCHVAULT/_session_logs"
AI_MEM_PROJECT_DIR="$SEARCHVAULT/_projects"

succeeds 'ai-mem-search "the answer"'                    "ai-mem-search finds a term present in the vault"
has "$(ai-mem-search "the answer")" "searchproj1"        "ai-mem-search reports the matching file"
fails 'ai-mem-search "nope-not-here"'                     "ai-mem-search exits non-zero when nothing matches"
has "$(ai-mem-search "nope-not-here")" "no matches"       "ai-mem-search prints an explicit empty state, not silence"
fails 'ai-mem-search "the answer" searchproj2'            "ai-mem-search scoped to a project without the term finds nothing"
succeeds 'ai-mem-search "the answer" searchproj1'         "ai-mem-search scoped to the right project finds it"

mkdir -p "$SEARCHVAULT/_projects"
print -r -- $'---\ntype: ai-project-context\nproject_name: searchproj1\n---\n\n# Project Snapshot\n* **Purpose:** internal tool for testing the search layer' \
  > "$SEARCHVAULT/_projects/searchproj1.md"
echo "the answer involves [[searchproj1]] specifically" > "$SEARCHVAULT/_session_logs/searchproj2/searchproj2-2026-02-02_00-00-00.md"
HOPS_OUT="$(ai-mem-search "the answer")"
has "$HOPS_OUT" "one hop out"                       "ai-mem-search always adds a hop section when a match links out, no flag needed"
has "$HOPS_OUT" "_projects/searchproj1.md"           "ai-mem-search resolves the [[wikilink]] to its target note"
has "$HOPS_OUT" "internal tool for testing the search layer" \
  "ai-mem-search shows the linked project's Purpose as an excerpt"
HOPS_NOLINK_OUT="$(ai-mem-search "nothing relevant")"
hasnt "$HOPS_NOLINK_OUT" "one hop out" "ai-mem-search adds nothing when no match links anywhere"
fails 'ai-mem-search'                                     "ai-mem-search fails without a search term"
fails 'ai-mem-search "x" no-such-project'                 "ai-mem-search fails cleanly for an unknown project"

# --- ai-mem-search is agent-facing: correctness and bounded output ----------
# A case-sensitive default made the tool report a confident "no matches" for
# a term the vault did hold under different casing -- measured on the real
# vault, `precompact` found 0 vs 3 with -i. A false empty state is worse than
# a noisy one because it is indistinguishable from the truth.
# (deliberately avoids the word the recency test below searches for -- now
# that matching is case-insensitive, a fixture containing it would silently
# become that test's newest hit)
echo "A CamelCase Token here" > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-07-07_07-00-00.md"
succeeds 'ai-mem-search camelcase' "ai-mem-search matches case-insensitively, so a casing mismatch is not a false empty state"
has "$(ai-mem-search camelcase)" "CamelCase" "ai-mem-search returns the differently-cased hit"

# -F: the caller is usually an agent passing a free-text term; regex
# metacharacters in it must match literally rather than blowing up or
# silently matching something else.
echo 'literal a.b(c) token' > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-07-08_07-00-00.md"
succeeds 'ai-mem-search "a.b(c)"' "ai-mem-search treats regex metacharacters in the term literally"
fails 'ai-mem-search "a.b(X)"'    "ai-mem-search does not spuriously match a near-miss metachar term"

# Bounded output: an unbounded dump overflowed the host's tool-response cap
# on a real vault (~29k tokens for one ordinary term) and was silently
# truncated, leaving the agent unable to tell "hidden" from "absent".
BOUNDVAULT_DIR="$SEARCHVAULT/_session_logs/searchproj1"
for i in $(seq 1 12); do
  echo "boundedterm occurrence $i" > "$BOUNDVAULT_DIR/searchproj1-2026-09-$(printf '%02d' $i)_00-00-00.md"
done
BOUND_OUT="$(AI_MEM_SEARCH_LIMIT=5 ai-mem-search boundedterm)"
is "$(print -r -- "$BOUND_OUT" | grep -c '^_session_logs/')" "5" "ai-mem-search caps the number of result lines at AI_MEM_SEARCH_LIMIT"
has "$BOUND_OUT" "12 match(es)"  "ai-mem-search reports the true total even when it shows fewer"
has "$BOUND_OUT" "7 hidden"      "ai-mem-search says explicitly how many results it withheld"
has "$BOUND_OUT" "narrow with"   "ai-mem-search suggests a concrete next step when it truncates"
hasnt "$(ai-mem-search boundedterm)" "hidden" "ai-mem-search adds no truncation notice when nothing was withheld"

# The count must lead: a reader with a bounded context window needs the size
# of the result set before the result set, not after it.
has "$(print -r -- "$BOUND_OUT" | head -1)" "12 match(es)" "ai-mem-search prints the match count as the very first line"

# Paths are printed relative to a root stated once, rather than repeating an
# absolute prefix on every line (a third to a half of all output bytes on a
# real vault).
ROOTSTRIP_OUT="$(ai-mem-search "the answer")"
has   "$ROOTSTRIP_OUT" "paths below $SEARCHVAULT" "ai-mem-search states the root once in a header"
has   "$ROOTSTRIP_OUT" "_session_logs/searchproj1/" "ai-mem-search prints result paths relative to that root"
hasnt "$(print -r -- "$ROOTSTRIP_OUT" | grep '^_session_logs/')" "$SEARCHVAULT" \
  "ai-mem-search does not repeat the absolute root on every result line"

# Recency ordering: three dated hits, newest must come first, oldest last,
# and the output must contain nothing but the expected lines (regression
# guard for a real zsh bug hit while building this -- `local` re-declared on
# each loop iteration inside a piped while-loop leaked a stray "ts=<value>"
# line into stdout).
echo "needle here" > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-01-01_00-00-00.md"
echo "needle here" > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-06-15_12-30-00.md"
echo "needle here" > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-03-10_08-00-00.md"
RECENCY_OUT="$(ai-mem-search needle)"
# Filter to just the result lines rather than indexing by absolute line
# number -- the output carries a header (count, root, separator) and an
# earlier version of this test broke purely because that header shifted the
# offsets, which says nothing about whether the sort itself works.
RECENCY_HITS="$(print -r -- "$RECENCY_OUT" | grep -E '^_session_logs/')"
has "$(print -r -- "$RECENCY_HITS" | head -1)" "2026-06-15_12-30-00" "ai-mem-search sorts the newest match first"
has "$(print -r -- "$RECENCY_HITS" | tail -1)" "2026-01-01_00-00-00" "ai-mem-search sorts the oldest match last"
hasnt "$RECENCY_OUT" "ts=" "ai-mem-search never leaks its internal sort-key variable into the output"

# Widened search. A multi-word term with no exact phrase hit falls back to its
# words, so word order no longer decides between "found" and "never written
# down". The note holding both words must outrank a NEWER note holding one,
# or recency would bury the answer just as it did before.
print -rl -- "quokkabar sits on one line" "zebrafoo sits on another" \
  > "$SEARCHVAULT/_session_logs/searchproj1/searchproj1-2026-08-01_00-00-00.md"
echo "zebrafoo alone" > "$SEARCHVAULT/_session_logs/searchproj2/searchproj2-2026-08-02_00-00-00.md"
WIDE_OUT="$(ai-mem-search "zebrafoo quokkabar")"; WIDE_EXIT=$?
is  "$WIDE_EXIT" "0" "ai-mem-search finds words that never appear as one phrase"
has "$WIDE_OUT" "any of: zebrafoo quokkabar" "ai-mem-search says it widened the term to its words"
has "$(print -r -- "$WIDE_OUT" | grep -E '^_session_logs/' | head -1)" "searchproj1-2026-08-01" \
  "a note holding more of the words outranks a newer note holding fewer"
has "$(ai-mem-search "the answer")" "match(es) for 'the answer'" "an exact phrase hit is not widened"
fails 'ai-mem-search "nowordone nowordtwo"' "ai-mem-search still fails when no word matches"
has "$(ai-mem-search "nowordone nowordtwo")" "also tried each word: nowordone, nowordtwo" \
  "the empty state says the words were tried too, so it reads as absent, not missed"

# Performance regression guard. The recency sort once spawned two
# subprocesses PER MATCHED LINE, which cost 25s for a common term on a real
# 486-file vault while the grep underneath it took 0.16s -- a bug every
# correctness test above passed straight through. The bound here is
# deliberately loose (this completes in well under a second once the sort is
# a single awk pass); it exists to catch a return to per-line subprocess
# spawning, not to police small changes.
PERFDIR="$SEARCHVAULT/_session_logs/searchproj2"
for i in $(seq 1 400); do
  printf 'perfneedle line one\nperfneedle line two\nperfneedle line three\n' \
    > "$PERFDIR/searchproj2-2026-10-$(printf '%02d' $(( (i % 28) + 1 )))_$(printf '%02d' $(( i % 24 )))-00-00.md"
done
PERF_START=$(date +%s)
AI_MEM_SEARCH_LIMIT=5 ai-mem-search perfneedle >/dev/null 2>&1
PERF_ELAPSED=$(( $(date +%s) - PERF_START ))
# Bound chosen by measuring both implementations at exactly this fixture
# size: the awk version takes 0.009s, the old per-line-subprocess version
# 6.9s. A 10s bound looked generous but would have let the regression pass;
# 3s keeps a ~300x margin for the correct path while still failing the
# broken one by more than 2x.
[[ "$PERF_ELAPSED" -lt 3 ]] \
  && ok  "ai-mem-search sorts a large result set without per-line subprocess spawning (${PERF_ELAPSED}s)" \
  || nok "ai-mem-search sorts a large result set without per-line subprocess spawning (took ${PERF_ELAPSED}s, expected <3s)"

AI_MEM_ROOT="$_OLD_AI_MEM_ROOT"
AI_MEM_SESSION_DIR="$_OLD_SESSION_DIR2"
AI_MEM_PROJECT_DIR="$_OLD_PROJECT_DIR2"

# --- recall log: does a returning problem find its lesson? -----------------
# ai-mem-search logs each lesson it SHOWS; ai-mem-recall then splits repeat
# lesson entries into "found by a search first" and "recall misses".
RECV="$(mktemp -d)/_Ai_Memory"; mkdir -p "$RECV/_lessons" "$RECV/_session_logs" "$RECV/_projects"
_RC_ROOT="$AI_MEM_ROOT"; _RC_SESS="$AI_MEM_SESSION_DIR"; _RC_PROJ="$AI_MEM_PROJECT_DIR"
AI_MEM_ROOT="$RECV"; AI_MEM_SESSION_DIR="$RECV/_session_logs"; AI_MEM_PROJECT_DIR="$RECV/_projects"
has "$(ai-mem-recall)" "no searches logged yet" "ai-mem-recall says so when nothing is logged"
print -rl -- "# found-me" "" "## 2026-01-01 10:00 [[p]]" "" "### Problem" "quokka shadow database" > "$RECV/_lessons/found-me.md"
print -rl -- "# missed-me" "" "## 2026-01-01 10:00 [[p]]" "" "### Problem" "zebra webhook retries" > "$RECV/_lessons/missed-me.md"
print -r -- "quokka in a session log" > "$RECV/_session_logs/note.md"
ai-mem-search "quokka" >/dev/null
RC_LOG="$(<"$RECV/.ai-mem/recall.tsv")"
has   "$RC_LOG" "found-me"     "ai-mem-search logs a lesson it showed"
hasnt "$RC_LOG" "missed-me"    "ai-mem-search does not log a lesson it did not show"
hasnt "$RC_LOG" "note"         "ai-mem-search logs lessons only, not other notes"
hasnt "$(ai-mem-search "quokka")" ".ai-mem/" "the recall log never appears in search results"
ai-lesson found-me "quokka again" "fix" >/dev/null
ai-lesson missed-me "zebra again" "fix" >/dev/null
ai-lesson brand-new "first time" "fix" >/dev/null
RC_OUT="$(ai-mem-recall)"
has "$RC_OUT" "1 new lesson(s), 2 repeat(s)" "ai-mem-recall separates new lessons from repeats"
has "$RC_OUT" "found by a search in the 24h before: 1 of 2; not found (recall misses): 1" \
  "a repeat whose lesson a search showed counts as found, the other as a miss"
has "$RC_OUT" "  missed-me (" "ai-mem-recall names the lesson that was missed"
AI_MEM_ROOT="$_RC_ROOT"; AI_MEM_SESSION_DIR="$_RC_SESS"; AI_MEM_PROJECT_DIR="$_RC_PROJ"

# --- agent shells reach the memory commands the prompt names ---------------
# OMP/T3 put bin/ on the agent's PATH, but an agent shell is plain bash with no
# zsh functions. Only ai-mem-search had an executable, so an agent told to run
# ai-lesson wrote the lesson by hand: no entry time, no backup.
for _cmd in ai-mem-search ai-lesson ai-note ai-mem-lint; do
  [[ -x "$REPO_ROOT/bin/$_cmd" ]] && ok "bin/$_cmd is executable for agent shells" \
    || nok "bin/$_cmd is executable for agent shells (missing or not executable)"
done
WRAPV="$(mktemp -d)/_Ai_Memory"; mkdir -p "$WRAPV/_lessons" "$WRAPV/_session_logs" "$WRAPV/_projects"
WRAPR="$(mktemp -d)/wrapproj"; mkdir -p "$WRAPR"; git -C "$WRAPR" init -q
( cd "$WRAPR" && env -i HOME="$HOME" PATH="$REPO_ROOT/bin:/usr/bin:/bin:${commands[zsh]:h}" AI_MEM_ROOT="$WRAPV" \
    bash -c 'ai-lesson wrap-check "p" "s"' >/dev/null 2>&1 )
has "$(<"$WRAPV/_lessons/wrap-check.md" 2>/dev/null)" "[[wrapproj]]" \
  "bin/ai-lesson works from a plain bash shell with no zsh functions loaded"
has "$(grep '^## ' "$WRAPV/_lessons/wrap-check.md" 2>/dev/null)" ":" \
  "a lesson written through bin/ai-lesson carries an entry time, which ai-mem-recall needs"

# --- graph server ------------------------------------------------------------
# The vault is already a graph: notes with a `type` and wikilinks between them.
# These assert the shape it serves, and that the note route cannot be talked
# into reading outside the vault.
GVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$GVAULT/_projects" "$GVAULT/_lessons" "$GVAULT/_archive"
print -rl -- "---" "type: ai-project-context" "tags: [alpha, beta]" "---" "# Demo Project" > "$GVAULT/_projects/demo.md"
# The code span, the fenced block and the {{placeholder}} are not links, and
# the folder-path link resolves to demo.md by its last segment.
print -rl -- "---" "type: ai-lesson" "---" "# A Lesson" "seen on [[demo]] and [[_projects/demo]]" \
  'run `[[ -n $X ]]` first' '```sh' '[[ -f /tmp/y ]]' '```' 'template [[{{project_name}}]]' > "$GVAULT/_lessons/lesson-one.md"
print -rl -- "---" "type: ai-lesson" "---" "# Orphan" "points at [[nothing-here]]" > "$GVAULT/_lessons/orphan.md"
print -rl -- "---" "type: ai-session-log" "---" "# Archived Template" > "$GVAULT/_archive/old.md"

GPORT=7793
AI_MEM_ROOT="$GVAULT" node "$REPO_ROOT/bin/ai-mem-serve.js" "$GPORT" --no-open >/dev/null 2>&1 &
GPID=$!
SERVERS+=($!)
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -sf -o /dev/null "http://127.0.0.1:$GPORT/api/graph" 2>/dev/null && break
  sleep 0.3
done

GJSON="$(curl -sf "http://127.0.0.1:$GPORT/api/graph" 2>/dev/null)"
gfield() { print -r -- "$GJSON" | node -e '
  let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const g=JSON.parse(s);
  const q=process.argv[1];
  if(q==="nodes")     return process.stdout.write(String(g.nodes.length));
  if(q==="edges")     return process.stdout.write(String(g.edges.length));
  if(q==="types")     return process.stdout.write(g.nodes.map(n=>n.type).sort().join(","));
  if(q==="tags")      return process.stdout.write((g.nodes.find(n=>n.id.endsWith("demo.md"))||{}).tags.join("|"));
  if(q==="edgepair")  return process.stdout.write(g.edges.map(e=>e.source+">"+e.target).join(","));
  if(q==="dangle_orphan") return process.stdout.write(String((g.nodes.find(n=>n.id.endsWith("orphan.md"))||{}).dangling||0));
  if(q==="dangle_demo")   return process.stdout.write(String((g.nodes.find(n=>n.id.endsWith("demo.md"))||{}).dangling||0));
  if(q==="dangle_lesson") return process.stdout.write(String((g.nodes.find(n=>n.id.endsWith("lesson-one.md"))||{}).dangling||0));
})' "$1"; }

is "$(gfield nodes)" "3" "graph server returns active notes, excluding archives"
# Two lessons link out but only one target exists. OKF requires consumers to
# tolerate links that do not resolve, so the dangling one is dropped rather
# than drawn to a node that is not there.
is "$(gfield edges)" "1" "graph server drops a wikilink with no matching note"
has "$(gfield edgepair)" "_projects/demo.md" "graph server resolves a wikilink by basename"
is "$(gfield tags)" "alpha|beta" "graph server parses an inline frontmatter list"
# The dead edge is dropped, but its source is flagged so the graph can mark it
# (a dashed ring in the viewer) rather than lose it silently.
is "$(gfield dangle_orphan)" "1" "graph server flags a note that carries a dangling link"
is "$(gfield dangle_demo)" "0" "a note with no dangling link is not flagged"
is "$(gfield dangle_lesson)" "0" "graph server ignores code, {{placeholders}} and resolves a folder-path link"

# Notes are created from templates and inherit the template's heading. Titling
# by first H1 gave 354 notes the label "Session Outcome" and 34 "Project
# Snapshot" on a real vault -- every project and every log sharing two names
# between them, which is worse than no labels at all.
TVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$TVAULT/_projects" "$TVAULT/_session_logs/demo" "$TVAULT/_lessons"
print -rl -- "---" "type: ai-project-context" "project_name: alpha-svc" "---" "# Project Snapshot" > "$TVAULT/_projects/alpha-svc.md"
print -rl -- "---" "type: ai-project-context" "---" "# Project Snapshot" > "$TVAULT/_projects/beta-svc.md"
print -rl -- "---" "type: ai-session-log" "---" "# Session Outcome" > "$TVAULT/_session_logs/demo/demo-2026-08-31_09-15-00.md"
print -rl -- "---" "type: ai-session-log" "---" "# Session Outcome" > "$TVAULT/_session_logs/demo/demo-2026-08-30_14-02-00.md"
print -rl -- "---" "type: ai-lesson" "---" "# a-genuinely-unique-heading" > "$TVAULT/_lessons/uniq.md"

TPORT=7798
AI_MEM_ROOT="$TVAULT" node "$REPO_ROOT/bin/ai-mem-serve.js" "$TPORT" --no-open >/dev/null 2>&1 &
TPID=$!
SERVERS+=($TPID)
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -sf -o /dev/null "http://127.0.0.1:$TPORT/api/graph" 2>/dev/null && break
  sleep 0.3
done
TITLES="$(curl -sf "http://127.0.0.1:$TPORT/api/graph" 2>/dev/null | node -e '
  let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{
  const g=JSON.parse(s);process.stdout.write(g.nodes.map(n=>n.title).sort().join("|"))})')"
hasnt "$TITLES" "Project Snapshot" "a template heading shared by several notes is not used as a title"
hasnt "$TITLES" "Session Outcome"  "a shared session heading is not used as a title either"
has   "$TITLES" "alpha-svc"        "a project note is titled by its project_name"
has   "$TITLES" "beta-svc"         "a project note with no project_name falls back to its filename"
has   "$TITLES" "a-genuinely-unique-heading" "an H1 unique to one note is still used as its title"
has   "$TITLES" "2026-08-31 09:15" "a session log is titled by its moment, which is what distinguishes it"
kill $TPID 2>/dev/null

# The viewer attaches to an already-running server so an agent need not check.
# That must not mean attaching to a server for a DIFFERENT vault: a leftover
# from a test run answers /api/graph perfectly well, and silently showing the
# wrong notes while reporting success is the exact failure this tool exists to
# prevent.
OTHER="$(mktemp -d)/_Ai_Memory"
mkdir -p "$OTHER/_projects"
print -rl -- "---" "type: ai-project-context" "---" "# Other" > "$OTHER/_projects/other.md"
MISMATCH="$(AI_MEM_ROOT="$OTHER" node "$REPO_ROOT/bin/ai-mem-serve.js" "$GPORT" --no-open 2>&1)"
MISMATCH_CODE=$?
is  "$MISMATCH_CODE" "1"                    "ai-mem-serve refuses a port already serving a different vault"
has "$MISMATCH" "different vault"           "ai-mem-serve says the vault differs rather than claiming success"
has "$MISMATCH" "$GVAULT"                   "ai-mem-serve names which vault is actually being served"
has "$(gfield types)" "ai-project-context" "graph server reports each note's declared type"

NOTE_OK="$(curl -sf "http://127.0.0.1:$GPORT/api/note?path=_projects/demo.md" 2>/dev/null)"
has "$NOTE_OK" "Demo Project" "graph server serves a note inside the vault"
NOTE_BAD="$(curl -s "http://127.0.0.1:$GPORT/api/note?path=../../../etc/passwd" 2>/dev/null)"
has   "$NOTE_BAD" "not inside the vault" "graph server refuses a note path escaping the vault"
hasnt "$NOTE_BAD" "root:" "graph server leaks nothing when it refuses"

# The vault holds private project history; the viewer has no business being
# reachable from anywhere but this machine.
if node -e '
  const net=require("net"), os=require("os");
  const ext=Object.values(os.networkInterfaces()).flat().find(i=>i&&i.family==="IPv4"&&!i.internal);
  if(!ext) process.exit(0);                       // no external interface to test against
  const s=net.connect({host:ext.address,port:Number(process.argv[1]),timeout:1200});
  s.on("connect",()=>{s.destroy();process.exit(1)});
  s.on("error",()=>process.exit(0));
  s.on("timeout",()=>{s.destroy();process.exit(0)});
' "$GPORT"; then
  ok "graph server binds to loopback only, not to a routable interface"
else
  nok "graph server binds to loopback only, not to a routable interface"
fi

exists "$REPO_ROOT/web/viewer.html" "the viewer the server serves is shipped in the package"
kill $GPID 2>/dev/null

# --- MCP server: the only channel a GUI client has ----------------------------
# The *-start launchers reach an agent through its opening prompt. A GUI opened
# from the Dock never runs one, so Claude Desktop and the Cursor GUI see
# nothing. These assertions drive the server over real stdio JSON-RPC rather
# than unit-testing its internals, because the wire format is the contract.
MCPVAULT="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$MCPVAULT" "$REPO_ROOT/install.sh" >/dev/null
mkdir -p "$MCPVAULT/_lessons"
print -rl -- "---" "type: ai-lesson" "---" "vault holds a needle" > "$MCPVAULT/_lessons/mcp-probe.md"
# GUI MCP context must not lose a long engineering profile to the shell launch cap.
{
  print -rl -- "---" "type: ai-global-profile" "---"
  for i in {1..1200}; do print -r -- "profile-filler-$i"; done
  print -r -- "GUI_PROFILE_SENTINEL"
} > "$MCPVAULT/_Global_Profile.md"
print -rl -- "---" "type: ai-standards" "mirror_of: _Global_Profile.md" "---" "GUI_STANDARDS_SENTINEL" > "$MCPVAULT/_Standards.md"

MCP_IN="$(mktemp)"
{
  print -r -- '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
  print -r -- '{"jsonrpc":"2.0","method":"notifications/initialized"}'
  print -r -- '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
  print -r -- '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search_memory","arguments":{"term":"needle"}}}'
  print -r -- '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"search_memory","arguments":{"term":"zzz-absent"}}}'
  print -r -- '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"read_note","arguments":{"path":"../../../etc/passwd"}}}'
  print -r -- '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"read_note","arguments":{"path":"_lessons/mcp-probe.md"}}}'
  print -r -- '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"add_note","arguments":{"text":"written by a GUI client"}}}'
  print -r -- '{"jsonrpc":"2.0","id":8,"method":"bogus/method"}'
  print -r -- '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"add_lesson","arguments":{"topic":"mcp-probe-lesson","problem":"p","solution":"s"}}}'
  print -r -- '{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"add_lesson","arguments":{"topic":"only-a-topic"}}}'
  print -r -- '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"search_memory","arguments":{"term":"written by a GUI client"}}}'
  print -r -- '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"get_context","arguments":{}}}'
} > "$MCP_IN"
# GUI clients start the MCP server and call get_context before almost every
# answer. A read must leave no file behind: ~290 empty global logs piled up
# when every read wrote a skeleton. :A resolves /var -> /private/var on macOS,
# so the path guard sees one prefix for the vault and the GUI session dir.
LAZYVAULT="$(mktemp -d)"; LAZYVAULT="${LAZYVAULT:A}/_Ai_Memory"
AI_MEM_ROOT="$LAZYVAULT" "$REPO_ROOT/install.sh" >/dev/null
LAZY_DIR="$LAZYVAULT/_globalize_mem/_session_logs"
LAZY_OUT="$(mktemp)"
{
  print -r -- '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
  print -r -- '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_context","arguments":{}}}'
  print -r -- '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_context","arguments":{}}}'
} | AI_MEM_ROOT="$LAZYVAULT" node "$REPO_ROOT/bin/ai-mem-mcp.js" > "$LAZY_OUT" 2>/dev/null
LAZY_LOGS=("$LAZY_DIR"/_globalize_mem-*.md(N))
is "$#LAZY_LOGS" "0" "MCP initialize and get_context create no global session log"
[[ ! -e "$LAZYVAULT/_projects/_globalize_mem.md" ]] \
  && ok "GUI global sessions do not create a project note" \
  || nok "GUI global sessions do not create a project note"
has "$(<"$LAZY_OUT")" "not created yet" "get_context says the global log is created by the first write"

# The first write creates the log at the path the server pinned, in the
# compact global format, and later writes from the same server append to it.
{
  print -r -- '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
  print -r -- '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_context","arguments":{}}}'
  print -r -- '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"add_note","arguments":{"text":"first GUI note"}}}'
  print -r -- '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"add_note","arguments":{"text":"second GUI note"}}}'
} | AI_MEM_ROOT="$LAZYVAULT" node "$REPO_ROOT/bin/ai-mem-mcp.js" > "$LAZY_OUT" 2>/dev/null
LAZY_LOGS=("$LAZY_DIR"/_globalize_mem-*.md(N))
is "$#LAZY_LOGS" "1" "one MCP server writes its notes to one global session log"
LAZY_PINNED="$(grep -oE 'Active session log: [^ \\"]+\.md' "$LAZY_OUT" | head -1)"
is "${LAZY_LOGS[1]:-}" "${LAZY_PINNED#Active session log: }" "the first write creates the log at the path get_context reported"
LAZY_BODY="$(<"${LAZY_LOGS[1]:-/dev/null}")"
has   "$LAZY_BODY" "first GUI note"             "the global log holds the first note"
has   "$LAZY_BODY" "second GUI note"            "the global log holds the second note"
has   "$LAZY_BODY" "type: ai-global-session"    "the global log uses the compact global type"
has   "$LAZY_BODY" 'project: "[[_globalize_mem]]"' "the global log links its project note, so lint does not call it orphaned"
hasnt "$LAZY_BODY" "Session Outcome"            "the global log does not use the repository template"

# A new server links its log to the newest log with content. The old log is
# renamed to an old timestamp so the new server can never pin the same second.
LAZY_OLD="$LAZY_DIR/_globalize_mem-2000-01-01_00-00-00.md"
mv "$LAZY_LOGS[1]" "$LAZY_OLD"
{
  print -r -- '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
  print -r -- '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"add_note","arguments":{"text":"third GUI note"}}}'
} | AI_MEM_ROOT="$LAZYVAULT" node "$REPO_ROOT/bin/ai-mem-mcp.js" >/dev/null 2>&1
LAZY_NEW=("$LAZY_DIR"/_globalize_mem-*.md(N)); LAZY_NEW=(${LAZY_NEW:#$LAZY_OLD})
is  "$#LAZY_NEW" "1" "a second server's first write creates its own global log"
has "$(<"${LAZY_NEW[1]:-/dev/null}")" "[[_globalize_mem-2000-01-01_00-00-00]]" "the new global log links back to the log with content"
rm -f "$LAZY_OUT"

MCP_OUT="$(mktemp)"
# Run from inside a git repo so project resolution has something to resolve.
( cd "$WORK" && env -u AI_MEM_NOTE_MAX_CHARS AI_MEM_ROOT="$MCPVAULT" node "$REPO_ROOT/bin/ai-mem-mcp.js" < "$MCP_IN" 2>/dev/null > "$MCP_OUT" )

# Every reply must be one line of valid JSON, and a notification must get none.
is "$(wc -l < "$MCP_OUT" | tr -d ' ')" "12" "MCP server answers every request and never answers a notification"
if node -e 'require("fs").readFileSync(process.argv[1],"utf8").trim().split("\n").forEach(l=>JSON.parse(l))' "$MCP_OUT" 2>/dev/null; then
  ok "MCP server emits one valid JSON object per line"
else
  nok "MCP server emits one valid JSON object per line"
fi

mcpfield() { node -e '
  const ls=require("fs").readFileSync(process.argv[1],"utf8").trim().split("\n").map(JSON.parse);
  const m=ls.find(x=>x.id==process.argv[2]);
  if(process.argv[3]==="text") process.stdout.write(m.result.content[0].text);
  else if(process.argv[3]==="isError") process.stdout.write(String(!!m.result.isError));
  else if(process.argv[3]==="tools") process.stdout.write(m.result.tools.map(t=>t.name).sort().join(","));
  else if(process.argv[3]==="error") process.stdout.write(m.error?m.error.message:"");
' "$MCP_OUT" "$1" "$2"; }

is "$(mcpfield 2 tools)" "add_lesson,add_note,get_context,open_graph,read_note,search_memory" "MCP server advertises its read, write and viewer tools"
has "$(mcpfield 3 text)" "needle" "MCP search reaches the vault's contents"

# "no matches" is an answer, not a transport fault: the model must see it and
# adapt rather than the client reporting a broken tool.
has "$(mcpfield 4 text)" "no matches"  "MCP search reports an empty result as content"
is  "$(mcpfield 4 isError)" "false"    "MCP search does not flag an empty result as an error"

# The vault is the boundary. A string prefix check would let ../ through.
is  "$(mcpfield 5 isError)" "true"     "MCP read_note refuses a path escaping the vault"
has "$(mcpfield 5 text)" "not inside the vault" "MCP read_note says why it refused"
has "$(mcpfield 6 text)" "vault holds a needle" "MCP read_note reads a note by vault-relative path"
has "$(mcpfield 8 error)" "method not found" "MCP server rejects an unknown method as a JSON-RPC error"

# A GUI that can only read leaves nothing behind, so the next session starts
# cold. These prove the write path actually reaches the vault, not just that
# the tool returns success.
is  "$(mcpfield 7 isError)" "false" "MCP add_note succeeds"
is  "$(mcpfield 9 isError)" "false" "MCP add_lesson succeeds"
is  "$(mcpfield 10 isError)" "true" "MCP add_lesson refuses a call missing problem and solution"
# Validate the exact destination returned by add_note. Recursive grep can hide
# a wrong path and behaves differently when a fixture has extra entries.
MCP_NOTE_PATH="$(mcpfield 7 text)"
MCP_NOTE_PATH="${MCP_NOTE_PATH#Appended to }"
MCPVAULT_REAL="$(cd "$MCPVAULT" && pwd -P)"
if [[ "$MCP_NOTE_PATH" == "$MCPVAULT_REAL/_globalize_mem/_session_logs/_globalize_mem-"* ]] &&
   [[ -f "$MCP_NOTE_PATH" ]] && grep -q "written by a GUI client" "$MCP_NOTE_PATH" 2>/dev/null; then
  ok "MCP add_note lands in the GUI global session log on disk"
else
  nok "MCP add_note lands in the GUI global session log on disk"
fi
exists "$MCPVAULT/_lessons/mcp-probe-lesson.md" "MCP add_lesson creates the cross-project lesson file"
has "$(<"$MCPVAULT/_lessons/mcp-probe-lesson.md")" "[[_globalize_mem]]" "MCP add_lesson tags the GUI global project"
# The round trip is the point: what a GUI writes must be findable afterwards.
has "$(mcpfield 11 text)" "match(es)" "what a GUI writes is immediately findable by search"
has "$(mcpfield 12 text)" "GUI_PROFILE_SENTINEL" "GUI MCP context includes the complete global profile"
has "$(mcpfield 12 text)" "GUI_STANDARDS_SENTINEL" "GUI MCP context includes standards additions"
has "$(mcpfield 12 text)" "_globalize_mem/_session_logs/_globalize_mem-" "GUI MCP context defaults to the top-level GUI global session log"
hasnt "$(mcpfield 12 text)" "truncated at" "GUI MCP context does not truncate engineering standards"

# instructions is how a GUI learns the vault exists at all. Without it a model
# has no reason to call any of these tools.
if node -e '
  const ls=require("fs").readFileSync(process.argv[1],"utf8").trim().split("\n").map(JSON.parse);
  const i=ls.find(x=>x.id==1).result.instructions || "";
  process.exit(/get_context/.test(i) && /search_memory/.test(i) && /add_lesson/.test(i) ? 0 : 1);
' "$MCP_OUT"; then
  ok "MCP initialize returns instructions naming the read-first and write-back tools"
else
  nok "MCP initialize returns instructions naming the read-first and write-back tools"
fi
if node -e '
  const ls=require("fs").readFileSync(process.argv[1],"utf8").trim().split("\n").map(JSON.parse);
  const i=ls.find(x=>x.id==1).result.instructions || "";
  process.exit(/GUI_PROFILE_SENTINEL/.test(i) && /GUI_STANDARDS_SENTINEL/.test(i) ? 0 : 1);
' "$MCP_OUT"; then
  ok "MCP initialize primes GUI clients with global profile and standards"
else
  nok "MCP initialize primes GUI clients with global profile and standards"
fi
if node -e '
  const ls=require("fs").readFileSync(process.argv[1],"utf8").trim().split("\n").map(JSON.parse);
  const i=ls.find(x=>x.id==1).result.instructions || "";
  process.exit(/^HARD RULES/.test(i) && /Call get_context before/.test(i) && /detailed body/.test(i) ? 0 : 1);
' "$MCP_OUT"; then
  ok "MCP puts the context gate and commit-body rule before the full standards payload"
else
  nok "MCP puts the context gate and commit-body rule before the full standards payload"
fi
if node -e '
  const ls=require("fs").readFileSync(process.argv[1],"utf8").trim().split("\n").map(JSON.parse);
  const tools=ls.find(x=>x.id==2).result.tools || [];
  const t=tools.find(x=>x.name==="get_context");
  process.exit(t && /^REQUIRED FIRST ACTION/.test(t.description) ? 0 : 1);
' "$MCP_OUT"; then
  ok "MCP marks get_context as the required first action"
else
  nok "MCP marks get_context as the required first action"
fi

# --- Open Knowledge Format: every note declares a `type` -----------------------
# OKF names exactly one required frontmatter field. Every shipped template
# declared one except the session log, so a vault in real use accumulates
# hundreds of non-conforming notes.
for tmpl in _Global_Profile.md _Standards.md _projects/_project_template.md \
            _projects/_domain_template.md _lessons/_lesson_template.md _session_logs/_session_template.md; do
  if grep -qm1 '^type: ' "$REPO_ROOT/vault-template/$tmpl"; then
    ok "shipped template declares a type: $tmpl"
  else
    nok "shipped template declares a type: $tmpl (missing)"
  fi
done

OKFVAULT="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$OKFVAULT" "$REPO_ROOT/install.sh" >/dev/null
NEWLOG="$(AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  cd "'"$WORK"'"
  __ai_mem_today_session_log okfproj
')"
has "$(<"$NEWLOG")" "type: ai-session-log" "a freshly created session log declares its type"

# A vault predating the field: lint must report it, --fix must repair it.
LEGACY="$OKFVAULT/_session_logs/okfproj/legacy-2020-01-01_00-00-00.md"
print -rl -- "---" "date: 2020-01-01" 'project: "[[okfproj]]"' "---" "legacy body" > "$LEGACY"
LINT_OUT="$(AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint
' 2>&1 || true)"
has "$LINT_OUT" "missing the \`type:\`" "lint reports session logs with no type field"
has "$LINT_OUT" "ai-mem-lint --fix"      "lint names the command that repairs them"

AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint --fix
' >/dev/null 2>&1 || true
has "$(<"$LEGACY")" "type: ai-session-log" "--fix backfills the type field"
has "$(<"$LEGACY")" "legacy body"          "--fix preserves the note's existing content"
has "$(<"$LEGACY")" "date: 2020-01-01"     "--fix preserves the note's existing frontmatter"
is  "$(grep -c '^type: ' "$LEGACY")" "1"   "--fix adds exactly one type field"

# Idempotent: running it twice must not stack a second field.
AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint --fix
' >/dev/null 2>&1 || true
is "$(grep -c '^type: ' "$LEGACY")" "1" "--fix is idempotent, not additive"

# A log with no frontmatter at all gets a whole block, not a stray line.
BARE="$OKFVAULT/_session_logs/okfproj/bare-2020-01-02_00-00-00.md"
print -r -- "just a body, no frontmatter" > "$BARE"
AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint --fix
' >/dev/null 2>&1 || true
is "$(head -1 "$BARE")" "---" "--fix opens a frontmatter block when a note had none"
has "$(<"$BARE")" "just a body" "--fix keeps the body of a note that had no frontmatter"

# An existing install keeps its own copy of the template forever, so fixing
# the shipped one does not reach anybody who already ran the installer. A
# template without `type:` re-creates the entire backlog one session at a
# time, which makes it the single most important file to repair.
TMPL="$OKFVAULT/_session_logs/_session_template.md"
print -rl -- "---" "date: {{date}}" "---" "# Session Outcome" > "$TMPL"
TMPL_LINT="$(AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint
' 2>&1 || true)"
has "$TMPL_LINT" "every new log will lack one" "lint reports a template that would produce untyped logs"

AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint --fix
' >/dev/null 2>&1 || true
has "$(<"$TMPL")" "type: ai-session-log" "--fix repairs the session log template"

# --fix once printed "pname=<project>" to stdout: zsh prints a set local that
# is declared again. A log whose previous: points into another project's
# folder (a renamed project) resolves in Obsidian, so it is not dangling.
LEAKV="$(mktemp -d)/_Ai_Memory"
mkdir -p "$LEAKV/_projects" "$LEAKV/_session_logs/alpha" "$LEAKV/_session_logs/beta"
echo "# alpha" > "$LEAKV/_projects/alpha.md"
print -rl -- "---" "type: ai-session-log" "project: alpha" "---" "body" \
  > "$LEAKV/_session_logs/alpha/alpha-2026-01-02_00-00-00.md"
print -rl -- "---" "type: ai-session-log" 'project: "[[beta]]"' 'previous: "[[alpha-2026-01-02_00-00-00]]"' "---" "body" \
  > "$LEAKV/_session_logs/beta/beta-2026-01-03_00-00-00.md"
LEAK_OUT="$(AI_MEM_ROOT="$LEAKV" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-lint --fix
' 2>/dev/null)"
hasnt "$LEAK_OUT" "pname=" "lint --fix prints no stray variable assignment"
hasnt "$LEAK_OUT" "dangling previous link" "a previous link into another project's folder is not dangling"

# --fix is the explicit route; this is the one that reaches people who never
# run it. Vault scaffolding only fills in MISSING files -- correctly, since
# these are the user's own notes -- so an existing install keeps whatever
# templates it was created with. `npm update` does not touch them and neither
# does install.sh. Preparing a session repairs this one field in place.
STALE="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$STALE" "$REPO_ROOT/install.sh" >/dev/null
print -rl -- "---" "date: {{date}}" 'project: "[[{{project_name}}]]"' "---" "# Session Outcome" "* custom line I added" \
  > "$STALE/_session_logs/_session_template.md"
AI_MEM_ROOT="$STALE" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  cd "'"$WORK"'"
  __ai_mem_prepare_session healproj >/dev/null
' >/dev/null 2>&1 || true
has "$(<"$STALE/_session_logs/_session_template.md")" "type: ai-session-log" \
    "preparing a session repairs a stale template, without waiting for --fix"
has "$(<"$STALE/_session_logs/_session_template.md")" "custom line I added" \
    "the repair is additive and keeps the user's own edits to the template"
has "$(<"$STALE/_session_logs/_session_template.md")" "{{project_name}}" \
    "the repair leaves the template's placeholders intact"
has "$(<"$TMPL")" "{{date}}"             "--fix leaves the template's placeholders intact"

# The point of repairing it: a log created afterwards must carry the field.
AFTERLOG="$(AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  cd "'"$WORK"'"
  __ai_mem_today_session_log afterproj
')"
has "$(<"$AFTERLOG")" "type: ai-session-log" "a log created after the repair carries the type field"

# --- mirrored notes contribute only what differs ------------------------------
# _Standards.md ships declaring `mirror_of: _Global_Profile.md`. Injecting both
# in full restates text the model just read: measured on a real vault, 72 of
# the mirror's 80 unique lines were already verbatim in the source.
MIRRORVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$MIRRORVAULT"
print -rl -- "---" "type: source" "---" "shared line one" "shared line two" > "$MIRRORVAULT/src.md"
print -rl -- "---" "type: mirror" "mirror_of: src.md" "---" "shared line one" "shared line two" \
  "ONLY-IN-MIRROR" > "$MIRRORVAULT/mirror.md"

MIRROR_OUT="$(AI_MEM_ROOT="$MIRRORVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_note_contents "$AI_MEM_ROOT/mirror.md"
')"
has   "$MIRROR_OUT" "ONLY-IN-MIRROR" "a mirrored note still contributes the lines that differ"
hasnt "$MIRROR_OUT" "shared line one" "a mirrored note drops lines already present in its source"
has   "$MIRROR_OUT" "mirror of src.md" "a mirrored note says what it is a mirror of, so the elision is visible"

# A note with no mirror_of must be untouched -- this is the pre-existing
# behavior every other caller depends on.
PLAIN_OUT="$(AI_MEM_ROOT="$MIRRORVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_note_contents "$AI_MEM_ROOT/src.md"
')"
has "$PLAIN_OUT" "shared line one" "a note without mirror_of is injected in full"
has "$PLAIN_OUT" "shared line two" "a note without mirror_of keeps every line"

# Fail OPEN everywhere: injecting twice costs tokens, dropping a note costs
# the agent context it was promised.
print -rl -- "---" "mirror_of: does-not-exist.md" "---" "content survives" > "$MIRRORVAULT/broken.md"
BROKEN_OUT="$(AI_MEM_ROOT="$MIRRORVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_note_contents "$AI_MEM_ROOT/broken.md"
')"
has "$BROKEN_OUT" "content survives" "a mirror pointing at a missing source is injected in full, not dropped"

print -rl -- "---" "mirror_of: ../../../etc/hosts" "---" "content survives" > "$MIRRORVAULT/escape.md"
ESCAPE_OUT="$(AI_MEM_ROOT="$MIRRORVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_note_contents "$AI_MEM_ROOT/escape.md"
' 2>/dev/null)"
has   "$ESCAPE_OUT" "content survives" "a mirror_of pointing outside the vault is refused and the note injected in full"
hasnt "$ESCAPE_OUT" "mirror of"       "a mirror_of containing a path separator is not honored at all"

# `mirror_of:` written in prose must not be mistaken for a declaration.
print -rl -- "---" "type: note" "---" "we could use mirror_of: src.md here" "real content" \
  > "$MIRRORVAULT/prose.md"
PROSE_OUT="$(AI_MEM_ROOT="$MIRRORVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_note_contents "$AI_MEM_ROOT/prose.md"
')"
has "$PROSE_OUT" "real content" "mirror_of is read from frontmatter only, not from a note's prose"

# --- _about_me: hard "no"s inlined first, the rest indexed with a trigger ------
# One about-me file grows until the note cap cuts it, like a long profile.
# So `inject: always` notes are inlined at the top, and every other note costs
# one index line with its `read_when:` trigger.
ABOUTVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$ABOUTVAULT/_about_me"
print -rl -- "---" "type: ai-global-profile" "---" "PROFILE_SENTINEL" > "$ABOUTVAULT/_Global_Profile.md"
print -rl -- "---" "type: ai-about-me" "inject: always" "---" "# Non-negotiables" \
  "> guidance for the user only" "* NEVER_RULE -- why: reason" "* [placeholder rule]" \
  > "$ABOUTVAULT/_about_me/non-negotiables.md"
print -rl -- "---" "type: ai-about-me" "inject: index" 'read_when: "before you plan work"' "---" \
  "# Wants" "* WANTS_BODY" > "$ABOUTVAULT/_about_me/wants.md"
print -rl -- "---" "type: ai-about-me" "inject: index" "read_when: when judging" "---" \
  "# Values" "> guidance" "* [What good work means to you]" > "$ABOUTVAULT/_about_me/values.md"
print -rl -- "---" "inject: always" "---" "* DRAFT_BODY" > "$ABOUTVAULT/_about_me/_draft.md"

ABOUT_PROMPT="$(AI_MEM_ROOT="$ABOUTVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_context_prompt "/tmp/p.md" "" "/tmp/s.md"
')"
has   "$ABOUT_PROMPT" "NEVER_RULE"              "an inject: always note is inlined in the launch prompt"
[[ "${ABOUT_PROMPT%%NEVER_RULE*}" != *PROFILE_SENTINEL* ]] \
  && ok "an inject: always note comes before the global profile" \
  || nok "an inject: always note comes before the global profile"
hasnt "$ABOUT_PROMPT" "guidance for the user"   "blockquote guidance is not injected"
hasnt "$ABOUT_PROMPT" "placeholder rule"        "placeholder bullets are not injected"
has   "$ABOUT_PROMPT" "wants.md: before you plan work" "an index note is listed with its read_when trigger"
hasnt "$ABOUT_PROMPT" "WANTS_BODY"              "an index note's body is not inlined"
hasnt "$ABOUT_PROMPT" "values.md"               "a note with only placeholders is not listed"
hasnt "$ABOUT_PROMPT" "DRAFT_BODY"              "a _-prefixed note is skipped"

print -rl -- "---" "inject: always" "---" "${(l:3000::x:)${:-}}" "LAST_LINE" > "$ABOUTVAULT/_about_me/long.md"
ABOUT_CAPPED="$(AI_MEM_ROOT="$ABOUTVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  AI_MEM_ABOUT_ME_MAX_CHARS=1500 __ai_mem_about_me always 2>/dev/null
')"
has   "$ABOUT_CAPPED" "truncated at 1500 of"    "an inject: always note is capped at AI_MEM_ABOUT_ME_MAX_CHARS"
hasnt "$ABOUT_CAPPED" "LAST_LINE"               "the capped always note drops its tail"

NOABOUTVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$NOABOUTVAULT"
hasnt "$(AI_MEM_ROOT="$NOABOUTVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_context_prompt "/tmp/p.md" "" "/tmp/s.md"
')" "About me" "a vault with no _about_me/ gets no about-me lines"

# Seeding copies the folder once; a note the user deleted must stay deleted.
SEEDVAULT="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$SEEDVAULT" zsh -c 'source "'"$REPO_ROOT"'/shell/ai-mem.zsh"; __ai_mem_ensure_vault'
exists "$SEEDVAULT/_about_me/non-negotiables.md" "a new vault is seeded with _about_me/"
rm "$SEEDVAULT/_about_me/wants.md"
AI_MEM_ROOT="$SEEDVAULT" zsh -c 'source "'"$REPO_ROOT"'/shell/ai-mem.zsh"; __ai_mem_ensure_vault'
[[ ! -e "$SEEDVAULT/_about_me/wants.md" ]] && ok "a deleted _about_me note is not re-seeded" \
                                            || nok "a deleted _about_me note is not re-seeded"

# --- ai-about-me: the interview is the session's task, only when asked -------
ai-about-me faketest </dev/null >/dev/null 2>&1
has "$(<"$CAPTURE")" "# About-me interview"                        "ai-about-me sends the interview protocol to the agent"
has "$(<"$CAPTURE")" "The notes are in: $AI_MEM_ROOT/_about_me/"   "ai-about-me tells the agent where the notes are"
has "$(<"$CAPTURE")" "Read these notes before doing anything else:" "ai-about-me still sends the memory prompt"
ai-about-me --review faketest </dev/null >/dev/null 2>&1
has "$(<"$CAPTURE")" "# About-me review"                           "ai-about-me --review sends the review protocol"
faketest-start </dev/null >/dev/null 2>&1
hasnt "$(<"$CAPTURE")" "About-me interview"                        "a normal launch carries no interview task"
fails 'ai-about-me --bogus </dev/null'                              "ai-about-me rejects an unknown option"

# The blank-notes hint goes to the human once per vault, never to the agent.
HINTVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$HINTVAULT"
cp -R "$REPO_ROOT/vault-template/_about_me" "$HINTVAULT/"
HINT_CMD='source "'"$REPO_ROOT"'/shell/ai-mem.zsh"; __ai_mem_about_me_hint'
has "$(AI_MEM_ROOT="$HINTVAULT" zsh -c "$HINT_CMD" 2>&1)" "ai-about-me" "a blank _about_me/ prints the interview hint"
is  "$(AI_MEM_ROOT="$HINTVAULT" zsh -c "$HINT_CMD" 2>&1)" ""            "the interview hint is shown only once per vault"
FILLEDVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$FILLEDVAULT"
cp -R "$REPO_ROOT/vault-template/_about_me" "$FILLEDVAULT/"
print -rl -- "---" "inject: index" "read_when: before planning" "---" "* A real want" > "$FILLEDVAULT/_about_me/wants.md"
is "$(AI_MEM_ROOT="$FILLEDVAULT" zsh -c "$HINT_CMD" 2>&1)" ""           "a filled _about_me/ prints no hint"

# --- zsh's `path` is $PATH ----------------------------------------------------
# `local path=...` in a zsh function replaces the special array tied to $PATH
# with a scalar, so every external command inside that function becomes
# "command not found". __ai_mem_guard survived it only by using nothing but
# builtins; adding one grep would have broken it silently.
LOCAL_PATH_DEFS="$(grep -rnE '^[[:space:]]*local path=' "$REPO_ROOT/shell/" || true)"
is "$LOCAL_PATH_DEFS" "" "no function declares 'local path', which would shadow zsh's \$PATH array"

# --- a stale template orphans every log it creates ----------------------------
# The `project:` line has to be a [[wikilink]] or the log is disconnected from
# its project note -- which is exactly what the graph edges and ai-mem-lint key
# on. Scaffolding only fills in MISSING files, so a vault carries its original
# templates forever and produces one orphaned log per session, silently.
ORPHVAULT="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$ORPHVAULT" "$REPO_ROOT/install.sh" >/dev/null
print -rl -- "---" "type: ai-session-log" "date: {{date}}" "project: {{project_name}}" \
  "repo_root: [Insert Repo Root]" "---" "" "# Session Outcome" \
  > "$ORPHVAULT/_session_logs/_session_template.md"

( cd "$WORK" && AI_MEM_ROOT="$ORPHVAULT" zsh -c '
    source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
    __ai_mem_prepare_session' >/dev/null 2>&1 )

ORPH_TMPL="$(<"$ORPHVAULT/_session_logs/_session_template.md")"
has "$ORPH_TMPL" 'project: "[[{{project_name}}]]"' "preparing a session repairs a template whose project link is not a wikilink"
has "$ORPH_TMPL" "previous:" "the repair also restores the previous-session field"
has "$ORPH_TMPL" "{{date}}"  "the repair leaves the template's placeholders intact"

NEWLOG_LINK="$(grep -h '^project:' "$ORPHVAULT/_session_logs"/*/*.md 2>/dev/null | head -1)"
has "$NEWLOG_LINK" "[[" "a log created after the repair links back to its project note"

# Logs already written from the stale template stay orphaned until repaired.
# Reporting them without offering a fix leaves hundreds of files to hand-edit.
mkdir -p "$ORPHVAULT/_session_logs/legacy"
print -rl -- "---" "type: ai-session-log" "project: legacy" "---" "# Session Outcome" \
  > "$ORPHVAULT/_session_logs/legacy/legacy-2020-01-01_00-00-00.md"
BEFORE_ORPH="$(AI_MEM_ROOT="$ORPHVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"; ai-mem-lint' 2>&1 | grep -c orphaned)"
AI_MEM_ROOT="$ORPHVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"; ai-mem-lint --fix' >/dev/null 2>&1 || true
AFTER_ORPH="$(AI_MEM_ROOT="$ORPHVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"; ai-mem-lint' 2>&1 | grep -c orphaned)"
[[ "$BEFORE_ORPH" -gt 0 && "$AFTER_ORPH" -eq 0 ]] \
  && ok  "--fix links already-orphaned logs back to their project ($BEFORE_ORPH -> $AFTER_ORPH)" \
  || nok "--fix links already-orphaned logs back to their project (got $BEFORE_ORPH -> $AFTER_ORPH)"
has "$(<"$ORPHVAULT/_session_logs/legacy/legacy-2020-01-01_00-00-00.md")" "Session Outcome" \
    "--fix preserves the body of a log it relinks"

# --- an unfilled project note announces itself ---------------------------------
# The prompt points at the project note as "Project context". Straight from the
# template it contains "[What problem this repository solves]" -- which reads
# as context and carries none. Present-but-empty is the same failure as a
# search that returns nothing while looking authoritative, and on a new
# install it is every project's first session.
BLANKVAULT="$(mktemp -d)/_Ai_Memory"
AI_MEM_ROOT="$BLANKVAULT" "$REPO_ROOT/install.sh" >/dev/null
BLANK_PROMPT="$(AI_MEM_ROOT="$BLANKVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  cd "'"$WORK"'"
  ai-context
' 2>/dev/null)"
has "$BLANK_PROMPT" "NOT YET FILLED IN" "an unfilled project note is flagged, not passed off as context"
has "$BLANK_PROMPT" "fill it in early"  "the prompt says what to do about it"

# And once it holds real content it must say nothing at all. perl -i, not
# `sed -i ''`: the empty-suffix form is BSD-only, and on GNU sed it misparses
# so the placeholder is never replaced -- which failed this assertion on Linux
# while passing on macOS. perl -i behaves the same on both.
perl -i -pe 's/\Q[What problem this repository solves]\E/Ships widgets./' \
  "$BLANKVAULT/_projects/$(basename "$WORK").md" 2>/dev/null || true
FILLED_PROMPT="$(AI_MEM_ROOT="$BLANKVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  cd "'"$WORK"'"
  ai-context
' 2>/dev/null)"
hasnt "$FILLED_PROMPT" "NOT YET FILLED IN" "a filled project note is not flagged"

# --- a project's domain note (users, words, business rules) --------------------
# Linked only from inside a long project note, it was easy to miss, so the
# launch prompt names it -- and stays silent for a project that has none.
domain_vault() {
  AI_MEM_ROOT="$BLANKVAULT" zsh -c '
    source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
    cd "'"$WORK"'"
    '"$1" 2>&1
}
DOMAIN_NOTE="$BLANKVAULT/_projects/$(basename "$WORK")-domain.md"
exists "$BLANKVAULT/_projects/_domain_template.md" "a new vault gets the domain note template"
hasnt "$FILLED_PROMPT" "Users and domain:" "a project without a domain note gets no domain line"

cp "$BLANKVAULT/_projects/_domain_template.md" "$DOMAIN_NOTE"
has "$(domain_vault ai-context)" "$DOMAIN_NOTE -- NOT YET FILLED IN" "an unfilled domain note is flagged, not passed off as facts"

perl -i -pe 's/\Q[Persona name]\E/Ana/' "$DOMAIN_NOTE"
DOMAIN_PROMPT="$(domain_vault ai-context)"
has "$DOMAIN_PROMPT" "$DOMAIN_NOTE -- read it before" "the launch prompt names the domain note and when to read it"
hasnt "$DOMAIN_PROMPT" "Gets stuck on" "the domain note's text stays out of the launch prompt"
hasnt "$(AI_MEM_GLOBAL_SESSION=1 domain_vault ai-context)" "Users and domain:" "a session with no project gets no domain line"

hasnt "$(domain_vault ai-mem-lint)" "$DOMAIN_NOTE" "ai-mem-lint accepts a domain note that has a project note"
mv "$DOMAIN_NOTE" "$BLANKVAULT/_projects/nobody-domain.md"
has "$(domain_vault ai-mem-lint)" "nobody-domain.md" "ai-mem-lint still reports a domain note with no project note"
hasnt "$(domain_vault 'ai-mem-search "smallest fix"')" "_domain_template.md" "search skips the domain template"

# --- what a new user actually gets ------------------------------------------
# The README documents ai-mem-serve and ai-mem-mcp prominently, and neither
# reached anyone who installed the documented way: both were added to
# package.json's `files` when they were written and never to the installer's
# copy list, so they shipped to npm and stopped there. Asserted against a real
# install rather than against the file list, because the file list was exactly
# what looked correct.
NEWHOME="$(mktemp -d)"
HOME="$NEWHOME" node "$REPO_ROOT/bin/create-ai-memory.js" "$NEWHOME/ai-memory" </dev/null >/dev/null 2>&1

for f in shell/ai-mem.zsh bin/ai-mem-serve.js bin/ai-mem-mcp.js web/viewer.html package.json; do
  exists "$NEWHOME/ai-memory/$f" "a fresh install ships $f"
done

# Flags must never be read as the install directory. `--version` used to
# create ./--version and run the interactive installer inside it.
FLAGCWD="$(mktemp -d)"
FLAGVER="$(cd "$FLAGCWD" && HOME="$FLAGCWD" node "$REPO_ROOT/bin/create-ai-memory.js" --version </dev/null 2>&1)"
is "$FLAGVER" "$(node -p "require('$REPO_ROOT/package.json').version")" "create-ai-memory --version prints the package version"
( cd "$FLAGCWD" && HOME="$FLAGCWD" node "$REPO_ROOT/bin/create-ai-memory.js" --bogus </dev/null >/dev/null 2>&1 )
is "$?" "2" "create-ai-memory rejects an unknown option"
is "$(ls -A "$FLAGCWD")" "" "create-ai-memory flags write nothing to disk"
rm -rf "$FLAGCWD"

# Present on disk is not the same as reachable. npm create copies the tool into
# a folder rather than installing it globally, so nothing puts the bin entries
# on PATH -- they have to be exposed as functions or the documented commands
# simply do not exist for that user.
NEWCMDS="$(HOME="$NEWHOME" zsh -c '
  source "'"$NEWHOME"'/ai-memory/shell/ai-mem.zsh" >/dev/null 2>&1
  for c in claude-start ai-note ai-lesson ai-mem-search ai-mem-lint ai-mem-serve ai-mem-mcp ai-context ai-mem-vault-backup; do
    (( $+functions[$c] )) || print -r -- "$c"
  done')"
is "$NEWCMDS" "" "every command the README documents exists after a fresh install"

# The version the MCP server reports comes from package.json; without it every
# client saw 0.0.0.
MCPVER="$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' \
  | HOME="$NEWHOME" zsh -c '
      source "'"$NEWHOME"'/ai-memory/shell/ai-mem.zsh" >/dev/null 2>&1
      ai-mem-mcp' 2>/dev/null \
  | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{process.stdout.write(JSON.parse(s.trim().split("\n")[0]).result.serverInfo.version)}catch{}})')"
hasnt "$MCPVER" "0.0.0" "a freshly installed MCP server reports its real version, not 0.0.0"

# --- a backup only counts if the remote has it -------------------------------
# "pushed" used to mean "HEAD moved", which is what a COMMIT does. The push is
# best-effort and swallows its errors, so a commit that never left the machine
# still reported success. Observed for real: three commits sat unpushed for an
# hour while every backup said "pushed", because the credential in use had
# lost access to the vault repo.
UNREACHABLE="$(mktemp -d)"
git -C "$UNREACHABLE" init -q
git -C "$UNREACHABLE" config user.email t@t.com
git -C "$UNREACHABLE" config user.name t
print -r -- "first" > "$UNREACHABLE/a.md"
git -C "$UNREACHABLE" add -A && git -C "$UNREACHABLE" commit -qm init
git -C "$UNREACHABLE" remote add origin https://example.invalid/nope.git
git -C "$UNREACHABLE" update-ref refs/remotes/origin/main HEAD
git -C "$UNREACHABLE" branch -u origin/main >/dev/null 2>&1
print -r -- "second" > "$UNREACHABLE/b.md"

UNREACHABLE_OUT="$(AI_MEM_ROOT="$UNREACHABLE" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-vault-backup' 2>&1)"
UNREACHABLE_CODE=$?
has   "$UNREACHABLE_OUT" "NOT PUSHED"  "a backup whose push failed says so instead of claiming success"
hasnt "$UNREACHABLE_OUT" ": pushed"    "a failed push is never reported as pushed"
has   "$UNREACHABLE_OUT" "push"        "the failure names the command to run by hand"
if AI_MEM_ROOT="$UNREACHABLE" zsh -c '
     source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
     ai-mem-vault-backup' >/dev/null 2>&1; then
  nok "a backup whose push failed exits non-zero"
else
  ok "a backup whose push failed exits non-zero"
fi

# A vault that is genuinely in sync must still report plainly, not cry wolf.
SYNCED="$(mktemp -d)"; SYNCED_REMOTE="$(mktemp -d)"
git -C "$SYNCED_REMOTE" init -q --bare
git -C "$SYNCED" init -q
git -C "$SYNCED" config user.email t@t.com
git -C "$SYNCED" config user.name t
print -r -- "x" > "$SYNCED/a.md"
git -C "$SYNCED" add -A && git -C "$SYNCED" commit -qm init
git -C "$SYNCED" remote add origin "$SYNCED_REMOTE"
git -C "$SYNCED" push -q -u origin HEAD >/dev/null 2>&1
print -r -- "y" > "$SYNCED/b.md"
SYNCED_OUT="$(AI_MEM_ROOT="$SYNCED" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-vault-backup' 2>&1)"
has   "$SYNCED_OUT" "pushed"     "a backup that really did reach the remote reports pushed"
hasnt "$SYNCED_OUT" "NOT PUSHED" "a successful backup does not warn"

# --- shipped source files must stay greppable --------------------------------
# The viewer used a NUL byte as its code-fence sentinel. Valid in a JavaScript
# string, but it made the file binary to file(1) and grep: grep matched NOTHING
# in it and exited 1, silently, which is how a search for its own event
# handlers came back empty. A project whose pitch is "plain files you can grep"
# should not ship a source file grep refuses to read.
# Counted with tr rather than grep: this machine's grep is ugrep, whose -U
# does not mean what GNU's does, and a check that silently reports the wrong
# answer is worse than no check -- which is the bug being guarded against.
VIEWER_BYTES="$(wc -c < "$REPO_ROOT/web/viewer.html" | tr -d ' ')"
VIEWER_NONNUL="$(LC_ALL=C tr -d '\000' < "$REPO_ROOT/web/viewer.html" | wc -c | tr -d ' ')"
is "$VIEWER_NONNUL" "$VIEWER_BYTES" "no shipped source file contains a NUL byte"

FENCE_JS="$(mktemp)"
cat > "$FENCE_JS" <<'FENCEEOF'
const html = require("fs").readFileSync(process.argv[2], "utf8");
const mdSrc = html.match(/function md\(src\)[\s\S]*?\n\}/)[0];
const escSrc = html.match(/const esc = [^\n]*\n/)[0];
const md = new Function("nodes", escSrc + mdSrc + "; return md;")([]);
const out = md("before\n\n```js\nconst x = 1;\n```\n\nafter\n");
const say = (k, v) => console.log(k + "=" + (v ? "yes" : "no"));
say("fence", /<pre><code>/.test(out));
say("body", /const x = 1/.test(out));
say("prose", /before/.test(out) && /after/.test(out));
say("leak", /FENCE/.test(out));
FENCEEOF
FENCE_OUT="$(node "$FENCE_JS" "$REPO_ROOT/web/viewer.html" 2>/dev/null)"
has "$FENCE_OUT" "fence=yes" "the viewer renders a fenced code block"
has "$FENCE_OUT" "body=yes"  "the code inside the fence survives"
has "$FENCE_OUT" "prose=yes" "prose either side of a fence survives"
has "$FENCE_OUT" "leak=no"   "the fence sentinel never leaks into the output"

# --- the suite must never hijack a browser -----------------------------------
# ai-mem-serve opens a tab by default, which is right when a person asks to
# see their memory and wrong every other time. One spawn here predated that
# behaviour and popped a window showing the 3-note test fixture on every run.
# Asserted rather than remembered.
# Match an actual invocation (node ... ai-mem-serve.js), not every mention of
# the filename -- a path inside a `for` loop is not a spawn.
SPAWNS_WITHOUT_NOOPEN="$(grep -nE 'node .*ai-mem-serve\.js' "$REPO_ROOT/tests/run.sh" \
    | grep -vE '^[0-9]+:[[:space:]]*#' | grep -v -- '--no-open' || true)"
is "$SPAWNS_WITHOUT_NOOPEN" "" "no test starts ai-mem-serve without --no-open"

# --- lessons outrank session logs --------------------------------------------
# The case that matters most is hitting a blocker you have hit before, and
# recency alone got it exactly wrong: session logs outnumber lessons about
# four to one and are always newer, so they swept the results. On a real vault
# "snapshot" returned 25 session logs and none of the three lessons that
# answer it. The durable answer was in the vault and unreachable.
RANKVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$RANKVAULT/_lessons" "$RANKVAULT/_session_logs/p"
print -rl -- "---" "type: ai-lesson" "---" "the widget always jams" > "$RANKVAULT/_lessons/old-lesson.md"
for i in 1 2 3 4 5 6; do
  print -rl -- "---" "type: ai-session-log" "---" "mentioned the widget in passing" \
    > "$RANKVAULT/_session_logs/p/p-2026-12-0${i}_00-00-00.md"
done

RANK_OUT="$(AI_MEM_ROOT="$RANKVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-search widget
')"
# The lesson is the OLDEST file here, so recency alone would bury it last.
has "$(print -r -- "$RANK_OUT" | sed -n '4p')" "_lessons/" \
    "a lesson outranks newer session logs, even when it is the oldest match"
is  "$(print -r -- "$RANK_OUT" | sed -n '5p' | grep -c '_session_logs/')" "1" \
    "session logs still follow, newest first, after the lessons"

# --- search spreads its budget across files ----------------------------------
# The line budget used to go to whichever note was chattiest. Measured on a
# real vault: 'prisma' matched 82 files, one long log took 9 of the 40 slots,
# and the output reached only 14 of them. Breadth is what decides whether the
# answer is in there at all.
SPREADVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$SPREADVAULT/_session_logs/p"
# one note that mentions the term many times, plus several that mention it once
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
  print -r -- "needle line $i" >> "$SPREADVAULT/_session_logs/p/p-2026-01-01_00-00-01.md"
done
for i in 2 3 4 5 6 7 8; do
  print -r -- "needle once" > "$SPREADVAULT/_session_logs/p/p-2026-01-0${i}_00-00-00.md"
done

SPREAD_OUT="$(AI_MEM_ROOT="$SPREADVAULT" AI_MEM_SEARCH_LIMIT=8 zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-search needle
')"
SPREAD_FILES="$(print -r -- "$SPREAD_OUT" | sed -n '4,11p' | cut -d: -f1 | sort -u | grep -c .)"
[[ "$SPREAD_FILES" -ge 7 ]] \
  && ok  "search spends its budget on distinct files, not on the chattiest note ($SPREAD_FILES files)" \
  || nok "search spends its budget on distinct files (only $SPREAD_FILES reached)"
has "$SPREAD_OUT" "across"        "search says how many files its results came from"
has "$SPREAD_OUT" "line(s) each"  "search says the per-file limit it applied"

# The cap exists to allocate a scarce budget. When everything fits, nothing is
# scarce, and withholding lines from a note that had three would be pure loss.
FITS_OUT="$(AI_MEM_ROOT="$SPREADVAULT" AI_MEM_SEARCH_LIMIT=999 zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  ai-mem-search needle
')"
FITS_FROM_BIG="$(print -r -- "$FITS_OUT" | grep -c 'p-2026-01-01_00-00-01')"
[[ "$FITS_FROM_BIG" -ge 12 ]] \
  && nok_or_ok=ok || nok_or_ok=nok
[[ "$nok_or_ok" == ok ]] \
  && ok  "every line is shown when the whole result set fits, cap or not" \
  || nok "every line is shown when the result set fits (got $FITS_FROM_BIG of 12)"
hasnt "$FITS_OUT" "line(s) each" "no per-file notice when the cap never engaged"

# Blockers are the moment the vault is most likely to hold the answer and
# least likely to be consulted, so both channels have to say so explicitly.
has "$(AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_context_prompt "/tmp/p.md" "" "/tmp/s.md"
')" "hit a blocker" "the launch prompt tells the agent to search when it gets stuck"

# --- lesson index: names at launch, bodies only on request --------------------
# The agent cannot search for what it does not know exists, so the slugs are
# injected; the bodies never are.
LESSONVAULT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$LESSONVAULT/_lessons"
: > "$LESSONVAULT/_lessons/_lesson_template.md"
for slug in alpha-lesson beta-lesson gamma-lesson; do
  print -r -- "body of $slug must not be injected" > "$LESSONVAULT/_lessons/$slug.md"
  sleep 0.01   # distinct mtimes, so "newest first" is actually assertable
done

IDX="$(AI_MEM_ROOT="$LESSONVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_lesson_index
')"
has   "$IDX" "alpha-lesson"  "lesson index lists a recorded lesson slug"
has   "$IDX" "(3)"           "lesson index reports how many lessons exist"
hasnt "$IDX" "_lesson_template" "lesson index excludes the template"
hasnt "$IDX" "must not be injected" "lesson index carries slugs only, never lesson bodies"
[[ "$IDX" == *"alpha-lesson, beta-lesson, gamma-lesson"* ]] \
  && ok  "lesson index is ordered by name, so editing a lesson leaves it unchanged" \
  || nok "lesson index is ordered by name (got [$IDX])"

# Wiring, not just the helper: the slugs are worthless unless they reach the
# prompt the agent is actually launched with.
mkdir -p "$LESSONVAULT/_projects" "$LESSONVAULT/_session_logs"
PROMPT_WITH_IDX="$(AI_MEM_ROOT="$LESSONVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_context_prompt "$AI_MEM_PROJECT_DIR/demo.md" "" "$AI_MEM_SESSION_DIR/demo/today.md"
')"
has   "$PROMPT_WITH_IDX" "beta-lesson"          "the launch prompt carries the lesson index"
hasnt "$PROMPT_WITH_IDX" "must not be injected" "the launch prompt carries no lesson bodies"

# The cap is the whole reason this is safe to grow into: a long tail of
# near-miss titles is a distractor, not context.
CAPPED="$(AI_MEM_ROOT="$LESSONVAULT" AI_MEM_LESSON_INDEX_LIMIT=1 zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_lesson_index
')"
has   "$CAPPED" "gamma-lesson"  "lesson index keeps the newest entry when capped"
hasnt "$CAPPED" "alpha-lesson"  "lesson index drops the stalest entry when capped"
has   "$CAPPED" "+2 older"      "lesson index says how many it withheld"
has   "$CAPPED" "(3)"           "lesson index still reports the true total when capped"

# A vault with no lessons yet must add nothing at all to the prompt -- an
# empty heading is worse than no heading.
EMPTY_IDX="$(AI_MEM_ROOT="$(mktemp -d)" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_lesson_index
')"
is "$EMPTY_IDX" "" "lesson index emits nothing when no lessons exist"
succeeds 'AI_MEM_ROOT="$(mktemp -d)" zsh -c "
  source \"'"$REPO_ROOT"'/shell/ai-mem.zsh\"
  __ai_mem_lesson_index
"' "lesson index succeeds on a vault with no _lessons directory"

# --- private helpers must survive a Claude Code shell snapshot -----------------
# Claude Code snapshots the interactive shell and replays it for every
# agent-run command, dropping every function whose name starts with a single
# underscore (its filter targets zsh's ~1000 `_git`-style completion
# functions). A helper named _ai_mem_x is therefore simply absent in every
# agent shell, and its public caller fails silently rather than loudly.
# Two-underscore names are kept, so assert the naming rather than trusting it.
SINGLE_US_DEFS="$(grep -rhoE '^_[a-zA-Z][a-zA-Z0-9_]*\(\)' "$REPO_ROOT/shell/" || true)"
is "$SINGLE_US_DEFS" "" "no shell/ helper is defined with a single leading underscore (a snapshot would drop it)"

# The guard must convert that absence into a loud failure, because the natural
# behavior is a lie: HEAD does not move, so the old code printed
# "nothing to commit" and exited 0 while backing up nothing.
GUARD_OUT="$(AI_MEM_ROOT="$NOTEVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  unfunction __ai_mem_vault_backup
  ai-mem-vault-backup
' 2>&1 || true)"
has "$GUARD_OUT" "is not defined" "ai-mem-vault-backup fails loudly when its helper was dropped from the shell"
hasnt "$GUARD_OUT" "nothing to commit" "ai-mem-vault-backup does not report a clean tree when it could not run at all"
fails 'AI_MEM_ROOT="'"$NOTEVAULT"'" zsh -c "
  source \"'"$REPO_ROOT"'/shell/ai-mem.zsh\"
  unfunction __ai_mem_vault_backup
  ai-mem-vault-backup
"' "ai-mem-vault-backup exits non-zero when its helper was dropped"

# --- opening the viewer on request -------------------------------------------
# The point is that the user asks, not that they run a command. A terminal
# agent only offers what the prompt told it exists; a GUI only has the tool.
has "$(AI_MEM_ROOT="$OKFVAULT" zsh -c '
  source "'"$REPO_ROOT"'/shell/ai-mem.zsh"
  __ai_mem_context_prompt "/tmp/p.md" "" "/tmp/s.md"
')" "ai-mem-serve" "the launch prompt tells a terminal agent the viewer exists"

# Asked twice, the second call must succeed rather than report a port
# collision -- an agent should not have to check whether it is already up.
IDEM_PORT=7796
AI_MEM_ROOT="$GVAULT" node "$REPO_ROOT/bin/ai-mem-serve.js" "$IDEM_PORT" --no-open >/dev/null 2>&1 &
IDEM_PID=$!
SERVERS+=($!)
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -sf -o /dev/null "http://127.0.0.1:$IDEM_PORT/api/graph" 2>/dev/null && break
  sleep 0.3
done
AGAIN="$(AI_MEM_ROOT="$GVAULT" node "$REPO_ROOT/bin/ai-mem-serve.js" "$IDEM_PORT" --no-open 2>&1)"
AGAIN_CODE=$?
is  "$AGAIN_CODE" "0"              "ai-mem-serve exits clean when it is already running"
has "$AGAIN" "already running"     "ai-mem-serve says it found an existing server rather than erroring"
kill $IDEM_PID 2>/dev/null

# A port held by something that is NOT this server is a real failure and must
# still be reported as one.
node -e 'require("net").createServer().listen(7797,"127.0.0.1",()=>setTimeout(()=>process.exit(0),8000))' >/dev/null 2>&1 &
FOREIGN_PID=$!
SERVERS+=($!)
sleep 1
if AI_MEM_ROOT="$GVAULT" node "$REPO_ROOT/bin/ai-mem-serve.js" 7797 --no-open >/dev/null 2>&1; then
  nok "ai-mem-serve still fails when the port belongs to something else"
else
  ok "ai-mem-serve still fails when the port belongs to something else"
fi
kill $FOREIGN_PID 2>/dev/null


# --- 12. ai-mem-ingest files one distilled note per source_id ----------------
# CM-1: ingest a distilled record of an external artifact (meeting/video/voice)
# as ONE flat _transcripts/<slug(source_id)>.md. Mirrors ai-lesson's
# one-file-per-slug create-or-update shape: pure zsh, no jq, no raw transcript
# stored -- the note only LINKS to the source. A dedicated throwaway vault so
# this never perturbs demoproj's chain that earlier sections rely on.
ING_SAVE_ROOT="$AI_MEM_ROOT"
export AI_MEM_ROOT="$(mktemp -d)/_Ai_Memory"
mkdir -p "$AI_MEM_ROOT"
export AI_MEM_ROOT="$(cd "$AI_MEM_ROOT" && pwd -P)"

# (f) required flags
fails 'ai-mem-ingest --title "no id" --date "2026-09-07"'      "ai-mem-ingest fails without --source-id"
fails 'ai-mem-ingest --source-id id1 --date "2026-09-07"'      "ai-mem-ingest fails without --title"
fails 'ai-mem-ingest --source-id id1 --title "T"'              "ai-mem-ingest fails without --date"
fails 'ai-mem-ingest --source-id id1 --title T --date D --text "raw transcript body"' \
  "ai-mem-ingest rejects --text: there is no raw-transcript input (distill, don't dump)"

# (a) create one note with frontmatter + decisions/actions/person wikilinks
succeeds 'ai-mem-ingest --source-id "MTG-2026-09-07" --title "Q3 Planning" --date "2026-09-07" \
  --kind meeting --source-uri "https://ex/rec/1" --transcript-path "../_raw/q3.txt" \
  --project demoproj --person "Ada Lovelace" --person Bob --summary "Agreed the roadmap." \
  --decision "Ship v2 in October" --action "Ada drafts the PRD"' \
  "ai-mem-ingest accepts distilled metadata as flags"
ING_FILE="$AI_MEM_ROOT/_transcripts/mtg-2026-09-07.md"
exists "$ING_FILE" "ai-mem-ingest creates _transcripts/<slug(source_id)>.md"
ING_BODY="$(<"$ING_FILE")"
has "$ING_BODY" "type: ai-transcript"          "ingest note declares a house-consistent type"
has "$ING_BODY" "source_id: MTG-2026-09-07"    "ingest persists source_id as the dedup key in frontmatter"
has "$ING_BODY" "date: 2026-09-07"             "ingest writes the date frontmatter"
has "$ING_BODY" "title: Q3 Planning"           "ingest writes the title frontmatter"
has "$ING_BODY" "source_uri: https://ex/rec/1" "ingest writes the source_uri frontmatter"
has "$ING_BODY" 'project: "[[demoproj]]"'      "ingest tags the note with a project wikilink when --project is given"
has "$ING_BODY" "## Summary"                   "ingest writes a Summary section when --summary is given"
has "$ING_BODY" "Agreed the roadmap."          "ingest includes the distilled summary text"
has "$ING_BODY" "## Decisions"                 "ingest writes a Decisions section"
has "$ING_BODY" "- Ship v2 in October"         "ingest lists each --decision"
has "$ING_BODY" "## Action items"              "ingest writes an Action items section"
has "$ING_BODY" "- Ada drafts the PRD"         "ingest lists each --action"
has "$ING_BODY" "[[Ada Lovelace]]"             "ingest links each --person as a wikilink"
has "$ING_BODY" "[[Bob]]"                       "ingest links a second --person as a wikilink"

# (d) distill-don't-dump: the transcript LINK is present, the body is NOT
has  "$ING_BODY" "(../_raw/q3.txt)"            "ingest links to the source transcript path"
hasnt "$ING_BODY" "raw transcript body"        "ingest never embeds a raw transcript body"

# no --project + no active project => no project wikilink. Earlier sections
# export AI_MEM_ACTIVE_PROJECT; clear it so this exercises the "neither set" case.
ING_SAVE_PROJECT="${AI_MEM_ACTIVE_PROJECT:-}"
unset AI_MEM_ACTIVE_PROJECT
succeeds 'ai-mem-ingest --source-id "SOLO-1" --title "Solo" --date "2026-09-07"' \
  "ai-mem-ingest works with only the three required flags"
hasnt "$(<"$AI_MEM_ROOT/_transcripts/solo-1.md")" "project:" \
  "ingest omits the project wikilink when neither --project nor \$AI_MEM_ACTIVE_PROJECT is set"
[[ -n "$ING_SAVE_PROJECT" ]] && export AI_MEM_ACTIVE_PROJECT="$ING_SAVE_PROJECT"

# (b) re-ingest the same source_id (case-folded) UPDATES the one file, no dupe
ING_COUNT_BEFORE="$(find "$AI_MEM_ROOT/_transcripts" -type f -name '*.md' | wc -l | tr -d ' ')"
ai-mem-ingest --source-id "mtg-2026-09-07" --title "Q3 Planning (revised)" --date "2026-09-08" \
  --decision "Freeze scope on the 8th" >/dev/null
is "$(find "$AI_MEM_ROOT/_transcripts" -type f -name '*.md' | wc -l | tr -d ' ')" "$ING_COUNT_BEFORE" \
  "re-ingesting the same source_id updates the one file instead of creating a second"
ING_BODY2="$(<"$ING_FILE")"
has "$ING_BODY2" "title: Q3 Planning (revised)" "re-ingest overwrites the note content"
has "$ING_BODY2" "- Freeze scope on the 8th"    "re-ingest reflects the new decisions"
hasnt "$ING_BODY2" "Ship v2 in October"         "re-ingest replaces the note, it does not append a second copy"

# (c) a different source_id makes a second file
ai-mem-ingest --source-id "VID-42" --title "Design walkthrough" --date "2026-09-07" --kind video >/dev/null
is "$(find "$AI_MEM_ROOT/_transcripts" -type f -name '*.md' | wc -l | tr -d ' ')" \
   "$(( ING_COUNT_BEFORE + 1 ))" "a different source_id creates a distinct _transcripts file"
exists "$AI_MEM_ROOT/_transcripts/vid-42.md" "the second source_id slugifies to its own flat file"

# (e) the write path is gated by __ai_mem_guard, and a crafted source_id is
# slugified flat -- it cannot path-traverse out of _transcripts/.
fails    '__ai_mem_guard /etc/evil.md' "the guard ai-mem-ingest reuses refuses a path outside the vault"
ai-mem-ingest --source-id "../../etc/evil" --title "t" --date "d" >/dev/null
exists "$AI_MEM_ROOT/_transcripts/etc-evil.md" \
  "a crafted source_id is slugified flat inside _transcripts/, never treated as a path"

# ai-mem-search already covers the new folder for free -- no extra wiring.
succeeds 'ai-mem-search "Design walkthrough"' "ai-mem-search covers _transcripts/ with no extra path"

export AI_MEM_ROOT="$ING_SAVE_ROOT"

# --- summary ------------------------------------------------------------------
print -r -- "----"
print -r -- "$(( PASS + FAIL )) tests, $PASS passed, $FAIL failed"
(( FAIL == 0 ))
