# === AI CLI + Obsidian memory ===
# Portable, agent-agnostic session memory. Source this from ~/.zshrc after
# exporting AI_MEM_ROOT to point at your vault. Zsh-only (uses print -r, ${(s)},
# and associative arrays). Add a new harness by defining __ai_adapter_<name> in adapters.zsh and
# listing it in AI_MEM_HARNESSES; a matching <name>-start function is generated.
#
# Private helpers are named __ai_* with TWO leading underscores, deliberately.
# Claude Code snapshots the interactive shell and replays that snapshot for
# every agent-run command, and its snapshot drops every function whose name
# starts with a single underscore -- the filter is aimed at zsh's ~1000
# completion functions (_git, _ssh, ...), and single-underscore private
# helpers are collateral. Measured on one real shell: 1018 single-underscore
# functions defined, 0 survived; all 9 double-underscore ones did.
#
# The failure that causes is silent, not loud. A public function survives,
# calls a helper that no longer exists, and carries on: ai-mem-vault-backup
# printed "nothing to commit" and exited 0 while backing up nothing, which
# an agent then reports as success. Do not "tidy" these back to one
# underscore -- tests/run.sh asserts the naming for exactly this reason.

# Directory holding this module, used to source sibling files. Exported so a
# non-interactive child shell can re-source the module by absolute path
# (`zsh -c 'source "$AI_MEM_HOME/ai-mem.zsh"; ...'`) without a hard-coded path
# and without the cost of a full interactive shell (`zsh -ic`).
export AI_MEM_HOME="${0:A:h}"

# Where the shipped example notes and templates live, used to auto-scaffold a
# vault on first use so install.sh is optional (plugin-manager installs work).
AI_MEM_TEMPLATE_SRC="${AI_MEM_HOME:h}/vault-template"

# Fingerprint of the module files, recorded at source time and re-checked at
# launch. A shell keeps whatever function definitions it loaded at startup:
# editing these files, or upgrading the package, changes nothing in a
# terminal that is already open. That is a silent trap rather than an
# obvious one -- the launcher still runs, still reports success, and quietly
# uses whatever behaviour was current whenever this terminal was opened,
# which can be months. Comparing the two makes the staleness visible.
# cksum is POSIX, so this needs no macOS/Linux branch.
__ai_mem_fingerprint() {
    cksum "$AI_MEM_HOME/ai-mem.zsh" "$AI_MEM_HOME/adapters.zsh" 2>/dev/null \
        | awk '{ printf "%s-", $1 }'
}
export AI_MEM_SOURCED_FINGERPRINT="$(__ai_mem_fingerprint)"
# Vault root. Override in ~/.zshrc; defaults to a hidden dir under $HOME.
: "${AI_MEM_ROOT:=$HOME/.ai-memory/_Ai_Memory}"
if [[ -d "$AI_MEM_ROOT" ]]; then
    AI_MEM_ROOT="$(cd "$AI_MEM_ROOT" && pwd -P)"
fi
export AI_MEM_ROOT
# Paths derived from AI_MEM_ROOT. Every function that reads them calls this
# first rather than trusting the exports made at source time: a shell can carry
# the functions without the exports (Claude Code's Bash tool replays a snapshot
# of functions, and only inherited variables survive), and then AI_MEM_SESSION_DIR
# is empty -- ai-mem-sleep reported "no session logs at  -- nothing to do".
# Only empty ones are filled, so a caller that points one of them elsewhere keeps it.
__ai_mem_paths() {
    export AI_MEM_GLOBAL="${AI_MEM_GLOBAL:-$AI_MEM_ROOT/_Global_Profile.md}"
    export AI_MEM_STANDARDS="${AI_MEM_STANDARDS:-$AI_MEM_ROOT/_Standards.md}"
    export AI_MEM_PROJECT_DIR="${AI_MEM_PROJECT_DIR:-$AI_MEM_ROOT/_projects}"
    export AI_MEM_SESSION_DIR="${AI_MEM_SESSION_DIR:-$AI_MEM_ROOT/_session_logs}"
}
export AI_MEM_GLOBAL="$AI_MEM_ROOT/_Global_Profile.md"
export AI_MEM_STANDARDS="$AI_MEM_ROOT/_Standards.md"
export AI_MEM_PROJECT_DIR="$AI_MEM_ROOT/_projects"
export AI_MEM_SESSION_DIR="$AI_MEM_ROOT/_session_logs"

# `note_path`, not `path`: in zsh `path` is the special array tied to $PATH,
# so `local path=...` inside a function replaces command lookup with the
# string being passed in and every external command becomes "command not
# found". This function only uses builtins, so it survived the mistake -- but
# the next editor to add a `grep` here would not.
__ai_mem_guard() {
    local note_path="${1:-}"
    case "$note_path" in
        "$AI_MEM_ROOT"|"$AI_MEM_ROOT"/*) return 0 ;;
        *)
            echo "Refusing to touch non-memory path: $note_path"
            return 1
            ;;
    esac
}

# Best-effort git commit+push for the vault itself (not the project repo being
# worked on) -- shared by ai-note/ai-lesson (so a note is durable the moment
# it's written, not just at session Stop, which can silently never fire) and
# the Stop hook's own copy (hooks/claude/session-summary.sh runs standalone,
# outside this sourced shell, so it can't call this function directly).
# No-ops silently if AI_MEM_ROOT isn't its own git repo; never fails the
# caller on a push error (no network, no remote configured, etc).
__ai_mem_vault_backup() {
    local vault_git_root
    vault_git_root="$(git -C "${AI_MEM_ROOT:-}" rev-parse --show-toplevel 2>/dev/null || true)"
    [[ -n "$vault_git_root" ]] || return 0

    local lock_dir="$vault_git_root/.git/aimem-backup.lock"
    if [[ -d "$lock_dir" ]]; then
        local lock_age=$(( $(date +%s) - $(stat -c %Y "$lock_dir" 2>/dev/null || stat -f %m "$lock_dir" 2>/dev/null || echo 0) ))
        (( lock_age > 60 )) && rmdir "$lock_dir" 2>/dev/null
    fi

    if mkdir "$lock_dir" 2>/dev/null; then
        git -C "$vault_git_root" add -A 2>/dev/null
        if ! git -C "$vault_git_root" diff --cached --quiet 2>/dev/null; then
            git -C "$vault_git_root" commit -q -m "vault backup: $(date '+%Y-%m-%d %H:%M:%S')" 2>/dev/null
            git -C "$vault_git_root" push -q 2>/dev/null
        fi
        rmdir "$lock_dir" 2>/dev/null
    fi
    return 0
}

# Public entry point for anything that writes to the vault outside
# ai-note/ai-lesson -- e.g. the update-session-log skill, which edits the
# Session Outcome section directly and has no other reason to know this
# function exists.
# The graph viewer and the MCP server are Node scripts shipped beside this
# module. They are declared as npm `bin` entries too, but `npm create` copies
# the tool into a folder rather than installing it globally, so nothing puts
# them on PATH -- exposing them as functions is what makes the documented
# commands work for everyone, however they installed.
#
# The bundled copy wins over anything on PATH: it is guaranteed to match the
# module the shell just sourced, which a separately-installed global may not.
__ai_mem_node_bin() {
    local script="$AI_MEM_HOME/../bin/$1"
    shift
    if [[ -f "$script" ]]; then
        command node "$script" "$@"
    elif command -v "${1:-}" >/dev/null 2>&1; then
        command "$@"
    else
        print -r -- "$script is missing -- reinstall with: npm create ai-memory@latest" >&2
        return 1
    fi
}

ai-mem-serve() { __ai_mem_node_bin ai-mem-serve.js "$@" }
ai-mem-mcp()   { __ai_mem_node_bin ai-mem-mcp.js "$@" }

ai-mem-vault-backup() {
    # Fail loudly if the helper is absent. Without this the function still
    # "works": HEAD does not move, so it prints "nothing to commit" and exits
    # 0, and the agent reading that reports a successful backup of a vault
    # nothing was written to. A wrong answer that looks like a right one is
    # the worst outcome for a memory tool, so refuse instead of guessing.
    if (( ! $+functions[__ai_mem_vault_backup] )); then
        print -r -- "ai-mem-vault-backup: helper __ai_mem_vault_backup is not defined -- this shell's function table is incomplete (stale or filtered snapshot). Re-run in a fresh terminal, or commit and push \$AI_MEM_ROOT by hand." >&2
        return 1
    fi

    local before after
    before="$(git -C "${AI_MEM_ROOT:-}" rev-parse HEAD 2>/dev/null || true)"
    __ai_mem_vault_backup
    after="$(git -C "${AI_MEM_ROOT:-}" rev-parse HEAD 2>/dev/null || true)"
    if [[ -z "$before" && -z "$after" ]]; then
        echo "ai-mem-vault-backup: vault isn't git-backed, nothing to do"
        return 0
    fi

    # "pushed" used to mean "HEAD moved", which is what a COMMIT does. The push
    # is best-effort and swallows its own errors, so a commit that never left
    # the machine still reported success -- observed for real: three commits
    # sat unpushed for an hour while every backup said "pushed", because the
    # credential in use had lost access to the vault repo.
    #
    # Ask the only question that matters: does the remote have what we have.
    local upstream local_sha remote_sha
    upstream="$(git -C "$AI_MEM_ROOT" rev-parse --abbrev-ref '@{u}' 2>/dev/null || true)"
    if [[ -z "$upstream" ]]; then
        if [[ "$before" != "$after" ]]; then
            echo "ai-mem-vault-backup: committed, but this branch has no upstream -- nothing was pushed"
            return 1
        fi
        echo "ai-mem-vault-backup: nothing to commit (no upstream configured)"
        return 0
    fi

    git -C "$AI_MEM_ROOT" fetch -q origin 2>/dev/null
    local_sha="$(git -C "$AI_MEM_ROOT" rev-parse HEAD 2>/dev/null || true)"
    remote_sha="$(git -C "$AI_MEM_ROOT" rev-parse '@{u}' 2>/dev/null || true)"

    if [[ -n "$local_sha" && "$local_sha" == "$remote_sha" ]]; then
        if [[ "$before" != "$after" ]]; then
            echo "ai-mem-vault-backup: pushed"
        else
            echo "ai-mem-vault-backup: nothing to commit"
        fi
        return 0
    fi

    local ahead
    ahead="$(git -C "$AI_MEM_ROOT" rev-list --count '@{u}..HEAD' 2>/dev/null || echo '?')"
    print -r -- "ai-mem-vault-backup: NOT PUSHED -- $ahead commit(s) exist only on this machine." >&2
    print -r -- "  The vault is committed locally but the remote does not have it. Check credentials and push by hand:" >&2
    print -r -- "  git -C \"$AI_MEM_ROOT\" push" >&2
    return 1
}
# Read a vault note only when it exists inside the memory root.
#
# A note may declare `mirror_of: <other-note>` in its frontmatter, as the
# shipped _Standards.md does for _Global_Profile.md. The mirror exists so the
# shared rules stay visible wherever only one of the two gets read -- but
# injecting BOTH in full into the SAME prompt restates text the model just
# finished reading. Measured on a real vault: 72 of the mirror's 80 unique
# lines were already verbatim in its source, ~2900 of the launch prompt's
# ~7200 tokens spent saying the same thing twice.
#
# So a mirror contributes only the lines that actually differ. This fails
# OPEN in every uncertain case -- no frontmatter, an unreadable or missing
# target, a target outside the vault, or a diff that would leave nothing --
# because injecting a note twice merely costs tokens, while dropping one
# costs the agent context it was promised.
# Optionally bound what a single note can contribute to the launch prompt.
#
# Off by default: a note the user keeps as standards must reach the agent
# whole. An 8,000-char default once dropped half of a 16,000-char profile for
# months, and the notice inside the prompt was the only sign of it. The cost
# of a long profile is kept down by caching instead (see __ai_adapter_omp).
#
# With a cap set, truncation is said twice: on stderr for the person who
# launched, and in the prompt with the real total and where to read the rest.
# A truncated note the agent cannot tell from a complete one is worse than a
# long one -- it would answer from half a profile believing it had all of it.
#
# The cut lands on a line boundary. Markdown cut mid-line can leave an
# unterminated code fence or half a heading, which reads as content rather
# than as damage.
__ai_mem_cap_note() {
    local text="$1" source_ref="${2:-the note}"
    local cap="${AI_MEM_NOTE_MAX_CHARS:-0}"
    if (( cap <= 0 )) || (( ${#text} <= cap )); then
        print -r -- "$text"
        return 0
    fi
    local head_text="${text[1,$cap]}"
    local trimmed="${head_text%$'\n'*}"
    # A single line longer than the whole cap leaves nothing after trimming;
    # keep the hard cut rather than emitting an empty note.
    [[ -n "${trimmed//[[:space:]]/}" ]] && head_text="$trimmed"
    print -r -- "$head_text"
    print -r -- "[truncated at ${cap} of ${#text} chars -- tell the user this note was cut, and read the rest with: cat \"$source_ref\"]"
    print -r -- "ai-memory: only ${cap} of ${#text} characters of $source_ref reach the agent." >&2
}

__ai_mem_note_contents() {
    local note_path="${1:-}"
    if [[ -z "$note_path" || ! -f "$note_path" ]]; then
        return 0
    fi

    __ai_mem_guard "$note_path" || return 1

    # Read mirror_of from the frontmatter block only (lines 2..next `---`), so
    # the word appearing in a note's prose can never be mistaken for a claim.
    local mirror
    mirror="$(sed -n '2,/^---$/p' "$note_path" 2>/dev/null | sed -n 's/^mirror_of:[[:space:]]*//p' | head -1)"
    if [[ -z "$mirror" ]]; then
        __ai_mem_cap_note "$(<"$note_path")" "$note_path"
        return 0
    fi

    # A mirror names a sibling note, never a path. __ai_mem_guard matches on
    # the string, so "$AI_MEM_ROOT/../../etc/passwd" would satisfy it -- and
    # this value comes out of a file's frontmatter, so accepting a path here
    # would turn any note into a request to read an arbitrary file. Rejecting
    # every separator outright is both the safer rule and the simpler one.
    local target="$AI_MEM_ROOT/$mirror"
    if [[ "$mirror" == */* || ! -f "$target" ]]; then
        __ai_mem_cap_note "$(<"$note_path")" "$note_path"
        return 0
    fi

    # -x -F: drop only lines that are byte-for-byte identical to one in the
    # source. Anything reworded stays, because a near-match is a real edit.
    local unique
    unique="$(grep -vxF -f "$target" -- "$note_path" 2>/dev/null)"
    if [[ -z "${unique//[[:space:]]/}" ]]; then
        print -r -- "(identical to ${mirror}; nothing further)"
        return 0
    fi

    print -r -- "(mirror of ${mirror}, shown above -- only the lines that differ from it are repeated here)"
    __ai_mem_cap_note "$unique" "$note_path"
}

# Print the project whose note lists one of the given repo names under `repos:`
# in its frontmatter, or nothing. A product split over several repos has one
# project note; without this, each repo folder is a project of its own and its
# sessions never see that note. The first name wins over the second.
__ai_mem_repo_owner() {
    __ai_mem_paths
    local -a notes=("$AI_MEM_PROJECT_DIR"/*.md(N))
    (( $#notes )) || return 0
    # Obsidian rewrites an inline list as one "- name" line per item, so both
    # forms count.
    awk -v first="${1:-}" -v second="${2:-}" '
        function check(list,    items, n, i) {
            gsub(/[]["\047]/, "", list)
            n = split(list, items, ",")
            for (i = 1; i <= n; i++) {
                gsub(/^[ \t]+|[ \t\r]+$/, "", items[i])
                if (items[i] == "") continue
                if (items[i] == first && by_first == "") by_first = FILENAME
                if (items[i] == second && by_second == "") by_second = FILENAME
            }
        }
        FNR == 1 { front = ($0 ~ /^---[ \t\r]*$/); in_repos = 0; next }
        !front { next }
        /^---[ \t\r]*$/ { front = 0; next }
        /^repos:/ { sub(/^repos:/, ""); check($0); in_repos = 1; next }
        in_repos && /^[ \t]*-[ \t]/ { sub(/^[ \t]*-/, ""); check($0); next }
        { in_repos = 0 }
        END {
            owner = by_first != "" ? by_first : by_second
            sub(/.*\//, "", owner)
            sub(/\.md$/, "", owner)
            if (owner != "") print owner
        }
    ' "${notes[@]}"
}

__ai_mem_resolve_project() {
    # GUI/MCP clients have no repository context, so callers may force a
    # memory bucket explicitly. Normal terminal launchers leave this unset.
    if [[ -n "${AI_MEM_FORCE_PROJECT:-}" ]]; then
        print -r -- "$AI_MEM_FORCE_PROJECT"
        return 0
    fi

    # Prefer the git repo we are actually standing in. Otherwise `cd`-ing between
    # projects in one shell keeps a stale AI_MEM_ACTIVE_PROJECT pinned, so a later
    # claude-start writes its log under the wrong project's folder.
    local git_root=""
    git_root="$(git rev-parse --show-toplevel 2>/dev/null)" || true
    if [[ -n "$git_root" ]]; then
        # A worktree has its own folder name, so also ask for the repo it
        # belongs to.
        local common_dir="" main_repo="" owner
        common_dir="$(git rev-parse --git-common-dir 2>/dev/null)" || true
        [[ "${common_dir:t}" == .git ]] && main_repo="${common_dir:A:h:t}"
        owner="$(__ai_mem_repo_owner "${git_root:t}" "$main_repo")"
        print -r -- "${owner:-${git_root:t}}"
        return 0
    fi

    # Outside any repo, fall back to the active session's project, then the cwd.
    if [[ -n "${AI_MEM_ACTIVE_PROJECT:-}" ]]; then
        print -r -- "$AI_MEM_ACTIVE_PROJECT"
        return 0
    fi

    basename "$PWD"
}

__ai_mem_project_session_dir() {
    __ai_mem_paths
    local project_name="${1:-}"
    if [[ -z "$project_name" ]]; then
        project_name="$(__ai_mem_resolve_project)"
    fi

    # GUI/MCP global memory should appear as its own top-level subtree in
    # Obsidian, not as one more child under project-scoped session logs.
    if [[ -n "${AI_MEM_GLOBALIZE_ROOT:-}" && "$project_name" == "${AI_MEM_FORCE_PROJECT:-}" ]]; then
        print -r -- "$AI_MEM_GLOBALIZE_ROOT/_session_logs"
        return 0
    fi

    print -r -- "$AI_MEM_SESSION_DIR/$project_name"
}

# Returns the newest saved session log for the current project.
# The active run gets a fresh log, so this only feeds carryover context.
__ai_mem_latest_session_log() {
    __ai_mem_paths
    local project_name="${1:-}"
    if [[ -z "$project_name" ]]; then
        project_name="$(__ai_mem_resolve_project)"
    fi

    local logs="" latest=""
    local project_session_dir
    project_session_dir="$(__ai_mem_project_session_dir "$project_name")"

    logs="$(find "$project_session_dir" -maxdepth 1 -type f -name "${project_name}-*.md" 2>/dev/null | sort -r)" || true
    if [[ -z "$logs" ]]; then
        logs="$(find "$AI_MEM_SESSION_DIR" -maxdepth 1 -type f -name "${project_name}-*.md" 2>/dev/null | sort -r)" || true
    fi
    [[ -n "$logs" ]] || return 0

    # The newest file is often an untouched template: a session that was
    # opened and closed, or one still running in another terminal. Pointing
    # the next session at it hands over nothing, while real context sits one
    # file back. So take the newest log with any line that is not template
    # scaffolding (frontmatter, blanks, the heading, [placeholder] bullets).
    # One awk pass over newest-first files, stopping at the first hit. When
    # every log is unfilled, keep the newest, as before.
    latest="$(awk '
        FNR == 1 { fm = ($0 == "---"); if (fm) next }
        fm { if ($0 == "---") fm = 0; next }
        /^[[:space:]]*$/ || $0 == "# Session Outcome" || $0 == "# Global Session Notes" || /^\* \*\*[^*]+:\*\*[[:space:]]*\[.*\]$/ { next }
        { print FILENAME; exit }
    ' "${(@f)logs}" 2>/dev/null)" || true
    [[ -n "$latest" ]] || latest="${logs%%$'\n'*}"
    if [[ -n "$latest" ]]; then
        __ai_mem_guard "$latest" || return 1
        print -r -- "$latest"
    fi
}

# Copy the shipped profile, standards, and templates into the vault on first use.
# Idempotent and additive: it never overwrites a file the user already has, so a
# plugin-manager install (source only, no install.sh) still gets a working vault.
__ai_mem_ensure_vault() {
    __ai_mem_paths
    [[ -d "$AI_MEM_TEMPLATE_SRC" ]] || return 0
    mkdir -p "$AI_MEM_PROJECT_DIR" "$AI_MEM_SESSION_DIR" "$AI_MEM_ROOT/_lessons"
    local rel
    for rel in _Global_Profile.md _Standards.md \
               _projects/_project_template.md _projects/_domain_template.md \
               _session_logs/_session_template.md _lessons/_lesson_template.md; do
        local src="$AI_MEM_TEMPLATE_SRC/$rel" dst="$AI_MEM_ROOT/$rel"
        if [[ -f "$src" && ! -f "$dst" ]]; then
            __ai_mem_guard "$dst" || return 1
            cp "$src" "$dst"
        fi
    done

    # _about_me/ is seeded as a whole, only when the folder does not exist.
    # Seeding per file would bring back a note the user deleted on purpose,
    # at every launch.
    local about_src="$AI_MEM_TEMPLATE_SRC/_about_me" about_dst="$AI_MEM_ROOT/_about_me"
    if [[ -d "$about_src" && ! -e "$about_dst" ]]; then
        __ai_mem_guard "$about_dst" || return 1
        cp -R "$about_src" "$about_dst"
    fi

    # Seeding only fills in a MISSING file, which is right -- these are the
    # user's notes and templates, and an upgrade must not overwrite edits they
    # made. But that leaves an existing vault on whatever templates it had
    # when it was created: `npm update` never touches them, and neither does
    # install.sh. The session log template is the one where that silently
    # matters, because every future log is copied from it -- a template with
    # no `type:` rebuilds a backlog of non-conforming notes one session at a
    # time, and nothing surfaces it.
    #
    # So repair exactly that one field, additively, and leave everything else
    # in the file alone. This runs on session prep, so an existing install
    # heals on its next launch rather than waiting for someone to think to run
    # ai-mem-lint --fix.
    # The `project:` line must be a [[wikilink]] or every log created from this
    # template is orphaned from its project note -- which is what the graph
    # edges and ai-mem-lint both key on. A vault whose template predates that
    # produced disconnected logs silently, one per session.
    local tmpl="$AI_MEM_SESSION_DIR/_session_template.md"
    if [[ -f "$tmpl" ]] && grep -qm1 '^project: {{project_name}}$' "$tmpl"; then
        __ai_mem_guard "$tmpl" || return 1
        local ptmp="$tmpl.aimem-upgrade"
        sed 's|^project: {{project_name}}$|project: "[[{{project_name}}]]"|' "$tmpl" > "$ptmp" && mv "$ptmp" "$tmpl"
    fi
    if [[ -f "$tmpl" ]] && ! grep -qm1 '^previous:' "$tmpl"; then
        __ai_mem_guard "$tmpl" || return 1
        local vtmp="$tmpl.aimem-upgrade"
        awk '/^project:/ { print; print "previous: \"{{previous_session_link}}\""; next } { print }' "$tmpl" > "$vtmp" && mv "$vtmp" "$tmpl"
    fi

    if [[ -f "$tmpl" ]] && ! grep -qm1 '^type: ' "$tmpl"; then
        __ai_mem_guard "$tmpl" || return 1
        local tmp="$tmpl.aimem-upgrade"
        if [[ "$(head -1 "$tmpl")" == "---" ]]; then
            { head -1 "$tmpl"; print -r -- "type: ai-session-log"; tail -n +2 "$tmpl"; } > "$tmp"
        else
            { print -rl -- "---" "type: ai-session-log" "---" ""; cat "$tmpl"; } > "$tmp"
        fi
        mv "$tmp" "$tmpl"
    fi
}

__ai_mem_prepare_session() {
    __ai_mem_paths
    local project_name="${1:-}"
    if [[ -z "$project_name" ]]; then
        project_name="$(__ai_mem_resolve_project)"
    else
        # An agent often passes the repo folder name.
        local owner="$(__ai_mem_repo_owner "$project_name")"
        project_name="${owner:-$project_name}"
    fi

    __ai_mem_ensure_vault || return 1

    # GUI/MCP memory has no repository project. Keep its session records
    # lightweight instead of copying repository-oriented templates.
    local global_session=0
    [[ "${AI_MEM_GLOBAL_SESSION:-}" == "1" ]] && global_session=1

    local project_note=""
    if (( ! global_session )); then
        project_note="$AI_MEM_PROJECT_DIR/${project_name}.md"
    fi

    local project_session_dir
    project_session_dir="$(__ai_mem_project_session_dir "$project_name")"
    local previous_session_note=""
    previous_session_note="$(__ai_mem_latest_session_log "$project_name")" || return 1
    local session_stamp="$(date +%Y-%m-%d_%H-%M-%S)"
    local session_note="$project_session_dir/${project_name}-${session_stamp}.md"

    if (( ! global_session )); then
        __ai_mem_guard "$project_note" || return 1
    fi
    __ai_mem_guard "$session_note" || return 1

    mkdir -p "$AI_MEM_PROJECT_DIR" "$AI_MEM_SESSION_DIR" "$project_session_dir"

    if (( ! global_session )) && [[ ! -f "$project_note" ]]; then
        PROJECT_NAME="$project_name" perl -0pe 's/\[Insert Project Name\]/$ENV{PROJECT_NAME}/g' \
            "$AI_MEM_PROJECT_DIR/_project_template.md" > "$project_note"
    fi

    local prev_link=""
    if [[ -n "$previous_session_note" ]]; then
        prev_link="[[${previous_session_note:t:r}]]"
    fi

    if (( global_session )); then
        # GUI clients start the MCP server (initialize reads context) and then
        # call get_context before almost every answer. Writing a skeleton on
        # each read left ~290 empty notes in a week, chained into a strand of
        # junk in the graph. So a global log is only a PATH here: the MCP
        # server pins it in AI_MEM_ACTIVE_SESSION_LOG for its lifetime, and
        # the file is created by the first write (ai-note, or an agent that
        # writes the session outcome). A read-only conversation leaves nothing.
        local active="${AI_MEM_ACTIVE_SESSION_LOG:-}"
        if [[ "$active" == "$project_session_dir/${project_name}-$(date +%Y-%m-%d)_"*.md ]]; then
            session_note="$active"
        fi
    else
        # A blank note with this second's timestamp belongs to a separate
        # session. Wait for the next timestamp instead of overwriting its
        # previous-session link. A note with Live Notes is the active CLI
        # session and must be reused.
        if [[ -f "$session_note" ]] && ! grep -q '^### Live Notes' "$session_note" 2>/dev/null; then
            while [[ -f "$session_note" ]]; do
                sleep 1
                session_stamp="$(date +%Y-%m-%d_%H-%M-%S)"
                session_note="$project_session_dir/${project_name}-${session_stamp}.md"
            done
        fi
        # Context reads can follow a write in the same second. Reusing an
        # existing timestamped note preserves Live Notes and any other append.
        if [[ ! -f "$session_note" ]]; then
            SESSION_DATE="$(date +%Y-%m-%d)" PROJECT_NAME="$project_name" PREV_LINK="$prev_link" perl -0pe 's/\{\{date\}\}/$ENV{SESSION_DATE}/g; s/\{\{project_name\}\}/$ENV{PROJECT_NAME}/g; s/\{\{previous_session_link\}\}/$ENV{PREV_LINK}/g' \
                "$AI_MEM_SESSION_DIR/_session_template.md" > "$session_note"
        fi
    fi

    export AI_MEM_ACTIVE_PROJECT="$project_name"
    export AI_MEM_PREVIOUS_SESSION_LOG="$previous_session_note"
    export AI_MEM_ACTIVE_SESSION_LOG="$session_note"

    print -r -- "$project_name|$project_note|$previous_session_note|$session_note"
}

# Pull one "* **Label:** value" bullet out of a session log's fixed
# "# Session Outcome" section. Reads the log directly — no separate file is
# ever written, so there is nothing extra sitting in the vault.
#
# Indented lines under the bullet belong to it and are joined with "; ".
# Agents often write a field as a bare label with nested bullets; reading
# only the label line returned "", the digest showed "—", and the next agent
# was told there were no decisions when the log held a list of them (140 of
# 407 logs on a real vault). Blank lines inside the list are skipped; the
# first non-blank, non-indented line (next bullet or heading) ends the field.
__ai_mem_session_field() {
    local file="$1" label="$2" value
    [[ -f "$file" ]] || return 0
    value="$(awk -v prefix="* **${label}:**" '
        !found {
            if (index($0, prefix) == 1) {
                found = 1
                v = substr($0, length(prefix) + 1)
                sub(/^[[:space:]]+/, "", v)
            }
            next
        }
        /^[[:space:]]*$/ { next }
        /^[[:space:]]/ {
            item = $0
            sub(/^[[:space:]]+([-*+][[:space:]]+)?/, "", item)
            # An item that already ends a sentence needs no extra "; ".
            if (v == "") v = item
            else if (v ~ /[.;:!?]$/) v = v " " item
            else v = v "; " item
            next
        }
        { exit }
        END { if (found) print v }
    ' "$file")"
    # An untouched template still has its literal [bracket] placeholder — that
    # is not real content, so treat it the same as an empty field.
    [[ "$value" == \[*\] ]] && return 0
    print -r -- "$value"
}

# Defensive cap so one unusually long freeform bullet can't blow up the
# prompt. Never triggers for the template's intended single-line bullets.
__ai_mem_cap_field() {
    local text="$1" cap="${2:-500}" source_ref="$3"
    if (( ${#text} > cap )); then
        print -r -- "${text[1,$cap]}… (truncated, ${#text} chars total — see $source_ref)"
    else
        print -r -- "$text"
    fi
}

# An agent cannot search for knowledge it does not know exists, and the
# lesson bodies are far too large to inject -- but a slug like
# prisma-connection-pool-exhaustion is already the lesson compressed to a
# handful of tokens. Listing the names turns a blind guess into a precise
# ai-mem-search, at roughly 4 tokens per lesson. Recognition is the point;
# recall is what the agent is bad at.
#
# Names only, never bodies. The cap exists because this stops paying for
# itself once most entries are irrelevant to the session at hand: a long
# tail of near-miss titles is the most damaging kind of distractor for a
# model, which is the same reason ai-mem-search bounds its own output.
# Newest first, so the cap drops the stalest rather than the alphabetically
# unlucky.
__ai_mem_lesson_index() {
    local dir="$AI_MEM_ROOT/_lessons"
    [[ -d "$dir" ]] || return 0

    # (N) tolerate an empty dir, (.) files only, (om) newest mtime first,
    # (:t:r) basename without the extension. Then drop _lesson_template.
    local -a slugs
    slugs=("$dir"/*.md(N.om:t:r))
    slugs=(${slugs:#_*})
    (( $#slugs )) || return 0

    local limit="${AI_MEM_LESSON_INDEX_LIMIT:-0}"
    local total=$#slugs extra=0
    if (( limit > 0 && total > limit )); then
        extra=$(( total - limit ))
        slugs=(${slugs[1,$limit]})
    fi
    # Listed by name, so an edited lesson does not reorder the list and cost
    # the next session its cached prompt.
    slugs=(${(o)slugs})

    print -r -- "- Lessons already recorded ($total), listed by topic slug only -- the bodies are NOT included here. If one looks relevant to the task at hand, read it with \`ai-mem-search <slug>\` before solving the problem again from scratch."
    print -r -- "  ${(j:, :)slugs}"
    (( extra )) && print -r -- "  (+$extra older, not listed; \`ls \$AI_MEM_ROOT/_lessons\` for the rest)"
    return 0
}

# The human side of the profile: who the user is, what they want, and what
# they refuse. It lives in _about_me/ as several small notes rather than one
# file, because one file grows until the note cap truncates it -- which is
# exactly what happens to a long _Global_Profile.md.
#
# Each note says in frontmatter how it reaches the agent:
#   inject: always     -> body inlined at the TOP of the prompt. For hard
#                         "no"s: a rule the agent must open a file to see is
#                         a rule it will often never see.
#   anything else      -> one index line naming the file and `read_when:`,
#                         the trigger that tells the agent WHEN to open it.
#                         A bare link with no trigger is routinely ignored.
# AI_MEM_ABOUT_ME_MAX_CHARS caps an `always` note separately. Off by default,
# like AI_MEM_NOTE_MAX_CHARS: a hard "no" that is cut is not in force.
#
# A note that is still only template scaffolding (headings, blockquotes,
# [bracketed] placeholder bullets) is skipped: pointing the agent at a blank
# template reads as context and carries none. Blockquotes and placeholder
# bullets are also dropped from an injected body -- they are notes to the
# user, and every character there is paid for in every session. Notes whose
# name starts with `_` are skipped, matching every other folder's templates.
#
# Usage: __ai_mem_about_me always|index
__ai_mem_about_me() {
    local mode="${1:-}" dir="$AI_MEM_ROOT/_about_me"
    [[ -d "$dir" ]] || return 0

    local -a notes
    notes=("$dir"/*.md(N.on))
    (( $#notes )) || return 0

    local f fm inject read_when body cap="${AI_MEM_ABOUT_ME_MAX_CHARS:-0}"
    local -a index_lines
    for f in $notes; do
        [[ "${f:t}" == _* ]] && continue
        __ai_mem_guard "$f" || return 1

        # Frontmatter only when line 1 opens it, so prose can never pose as
        # a declaration (same rule as mirror_of).
        fm=""
        [[ "$(head -1 "$f")" == "---" ]] && fm="$(sed -n '2,/^---$/p' "$f")"
        # Values may be YAML-quoted; sed strips the key, surrounding space,
        # and one pair of quotes.
        inject="$(print -r -- "$fm" | sed -n "s/^inject:[[:space:]]*[\"']\{0,1\}\([^\"']*\)[\"']\{0,1\}[[:space:]]*\$/\1/p" | head -1)"
        read_when="$(print -r -- "$fm" | sed -n "s/^read_when:[[:space:]]*[\"']\{0,1\}\([^\"']*\)[\"']\{0,1\}[[:space:]]*\$/\1/p" | head -1)"

        # Body without frontmatter, blockquotes, or placeholder bullets; empty
        # when nothing but scaffolding is left.
        body="$(awk '
            NR == 1 && $0 == "---" { fm = 1; next }
            fm { if ($0 == "---") fm = 0; next }
            /^>/ || /^[*-][[:space:]]+\[[^]]*\][[:space:]]*$/ { next }
            /^[[:space:]]*$/ { if (n && lines[n] != "") lines[++n] = ""; next }
            { lines[++n] = $0 }
            !/^#/ { filled = 1 }
            END { if (filled) for (i = 1; i <= n; i++) print lines[i] }
        ' "$f")"
        [[ -n "${body//[[:space:]]/}" ]] || continue

        if [[ "$inject" == always ]]; then
            [[ "$mode" == always ]] || continue
            print -r -- "- About me -- ${f:t} (always in force):"
            AI_MEM_NOTE_MAX_CHARS="$cap" __ai_mem_cap_note "$body" "$f"
            print
        else
            [[ "$mode" == index ]] || continue
            index_lines+=("  * ${f:t}: ${read_when:-read when relevant to the task} -- $f")
        fi
    done

    if [[ "$mode" == index ]] && (( $#index_lines )); then
        print -r -- "- About me -- more notes, NOT included here. Read a file with \`cat\` when its trigger applies:"
        print -rl -- $index_lines
    fi
    return 0
}

# Tell the HUMAN, once per vault, that _about_me/ is still blank. It goes to
# stderr and never into the prompt: an agent told "this is empty" at every
# launch would nag the user about it in every session. The marker lives in
# the vault, so each vault (and each test fixture) is hinted independently.
__ai_mem_about_me_hint() {
    local dir="$AI_MEM_ROOT/_about_me"
    local marker="$dir/.about-me-hinted"
    [[ -d "$dir" && ! -e "$marker" ]] || return 0
    [[ -z "$(__ai_mem_about_me index 2>/dev/null)" ]] || return 0
    print -r -- "ai-memory: _about_me/ has only placeholders. Run 'ai-about-me' to fill it by interview. (Shown once.)" >&2
    __ai_mem_guard "$marker" && : > "$marker"
    return 0
}

# Fill _about_me/ by interview, or review it against the vault's evidence.
#
#   ai-about-me [harness]            interview: one question at a time
#   ai-about-me --review [harness]   propose rules from lessons and session logs
#
# The agent is started like <harness>-start, with the protocol from
# about-me-interview.md or about-me-review.md as the session's task. The
# protocols are written for the agent: ask before writing, draft for approval,
# never add a rule the user did not state. A self-edited profile stops being
# the user's own view of themselves.
ai-about-me() {
    __ai_mem_paths
    local mode=interview
    case "${1:-}" in
        --review) mode=review; shift ;;
        -h|--help)
            print -r -- "usage: ai-about-me [--review] [harness]"
            print -r -- "  Interview: the agent asks one question at a time and fills _about_me/ after you approve each draft."
            print -r -- "  --review:  the agent proposes rules from your lessons and session logs; you accept or reject each one."
            return 0 ;;
        -*) print -r -- "ai-about-me: unknown option '$1' (see ai-about-me --help)" >&2; return 1 ;;
    esac

    local protocol="$AI_MEM_HOME/about-me-$mode.md"
    if [[ ! -f "$protocol" ]]; then
        print -r -- "ai-about-me: protocol file not found: $protocol" >&2
        return 1
    fi
    local launcher="${1:-${${(z)AI_MEM_HARNESSES}[1]}}"
    (( $# )) && shift

    __ai_mem_ensure_vault || return 1
    local task
    task="$(<"$protocol")"$'\n\n'"The notes are in: $AI_MEM_ROOT/_about_me/"
    AI_MEM_SESSION_TASK="$task" __ai_session_start "$launcher" "$@"
}

# AI_MEM_CONTEXT_LOAD names the top-level entries of the vault that go into the
# prompt, "|" separated; "none" loads none. Unset keeps the built-in set.
# True when entry $1 loads; $2 says whether it loads when the variable is unset.
__ai_mem_loads() {
    local list="${AI_MEM_CONTEXT_LOAD:-}"
    [[ -n "$list" ]] || return $(( ! ${2:-0} ))
    [[ "|$list|" == *"|$1|"* ]]
}

# Prompt blocks for entries in AI_MEM_CONTEXT_LOAD that the built-in pieces do
# not cover: a file's text, or a folder's note names.
__ai_mem_extra_entries() {
    local list="${AI_MEM_CONTEXT_LOAD:-}" name entry
    local -a covered=("${AI_MEM_GLOBAL:t}" "${AI_MEM_STANDARDS:t}" _about_me _lessons)
    for name in ${(s:|:)list}; do
        [[ "$name" == none || "$name" == */* || "$name" == .* ]] && continue
        (( ${covered[(Ie)$name]} )) && continue
        entry="$AI_MEM_ROOT/$name"
        if [[ -f "$entry" ]]; then
            print -r -- "- ${name}:"
            __ai_mem_note_contents "$entry"
            print
        elif [[ -d "$entry" ]]; then
            local -a notes=("$entry"/*.md(N.on:t:r))
            (( $#notes )) || continue
            print -r -- "- ${name}/ (folder, ${#notes} notes, bodies not included; read one with \`ai-mem-search <name>\`): ${(j:, :)notes}"
            print
        fi
    done
}

# The launch prompt is two parts, stable text first. Providers cache a prompt
# by its unchanged beginning, so one session-specific line placed early makes
# every new session pay full price for everything after it.
__ai_mem_context_prompt() {
    __ai_mem_context_shared || return 1
    print
    __ai_mem_context_session "$@"
}

# What is the same in every session of every project: notes, note names, and
# how to use the vault. Nothing here may depend on the project or the time.
__ai_mem_context_shared() {
    __ai_mem_paths
    # Hard "no"s go first: models follow early instructions most reliably.
    # Each block carries its own trailing newline so an absent _about_me/
    # leaves no gap.
    # AI_MEM_CONTEXT_LOAD picks which vault entries go into the prompt (see
    # __ai_mem_loads). Unset keeps the built-in set; a name outside it adds a note.
    local about_always="" about_index="" global_block="" standards_block="" lessons_block=""
    local extra_block
    if __ai_mem_loads _about_me 1; then
        about_always="$(__ai_mem_about_me always)" || return 1
        about_index="$(__ai_mem_about_me index)" || return 1
    fi
    [[ -n "$about_always" ]] && about_always+=$'\n\n'
    [[ -n "$about_index" ]] && about_index+=$'\n'
    __ai_mem_loads "${AI_MEM_GLOBAL:t}" 1 && global_block="- Global profile:"$'\n'"$(__ai_mem_note_contents "$AI_MEM_GLOBAL")"$'\n\n'
    __ai_mem_loads "${AI_MEM_STANDARDS:t}" 1 && standards_block="- Standards:"$'\n'"$(__ai_mem_note_contents "$AI_MEM_STANDARDS")"$'\n\n'
    __ai_mem_loads _lessons 1 && lessons_block="$(__ai_mem_lesson_index)"
    extra_block="$(__ai_mem_extra_entries)"
    [[ -n "$extra_block" ]] && extra_block+=$'\n\n'

    cat <<EOF
Read these notes before doing anything else:
${about_always}${global_block}${standards_block}${extra_block}${about_index}$lessons_block

Use the Obsidian vault as the persistent memory layer.
Treat the global profile and standards note as the shared baseline for every run.
Keep durable preferences and project facts in the vault, and keep the active session log updated with decisions, blockers, and next steps.
For anything not covered in your notes -- a decision from further back, a different project, a health check on the vault's links -- run \`ai-mem-search <term> [project]\` or \`ai-mem-lint\` yourself. Search is case-insensitive and matches literally, and its output is capped: if it reports results hidden, narrow with a project argument or a more specific term rather than assuming you have seen everything. Start broad and narrow from there -- a first query that is too specific is the usual way to miss what you were looking for.
When you hit a blocker -- an error you do not immediately understand, a test failing for an unclear reason, a decision you cannot settle from the code in front of you, or a second failed attempt at the same thing -- search the vault BEFORE guessing again. You have likely been here before, and \`_lessons/\` exists because the answer usually was written down; lessons are ranked above session logs in the results, so a hit under \`_lessons/\` is the recorded fix.
Search a few distinctive words, not a whole sentence. The exact phrase is tried first. If it has no hits, each word is tried, and notes that hold more of the words rank first. A bare tool name alone ('sed', 'git') returns hundreds of irrelevant lines, so add a word from the symptom.
If the user asks to see, open or browse their memory rather than search it, run \`ai-mem-serve\` -- it opens the vault as a graph in their browser, and is safe to run again if it is already up.
When you hit a mistake, decision, or solution worth remembering across projects (not just this one), run \`ai-lesson <topic-slug> <problem> <solution>\` -- e.g. \`ai-lesson rate-limiting "a fixed-window limiter kept losing bursts of legitimate traffic" "switched to a token bucket, which absorbs bursts correctly"\`. It appends a dated Problem/Solution entry to a cross-project note at _lessons/<topic-slug>.md; ai-mem-search already covers it.
EOF
}

# What belongs to this session alone: its project, the session before it, and
# its log.
__ai_mem_context_session() {
    __ai_mem_paths
    local project_note="${1:-}"
    local previous_session_note="${2:-}"
    local session_note="${3:-}"
    local previous_session_label="(none yet)"
    local previous_session_block="- Latest prior session log: (none yet)"

    if [[ -n "$previous_session_note" ]]; then
        previous_session_label="$previous_session_note"

        local summary decisions blockers next
        summary="$(__ai_mem_session_field "$previous_session_note" 'High-Level Summary')"
        decisions="$(__ai_mem_session_field "$previous_session_note" 'Important Decisions')"
        blockers="$(__ai_mem_session_field "$previous_session_note" 'Constraints / Blockers')"
        next="$(__ai_mem_session_field "$previous_session_note" 'Next Step')"

        if [[ -z "${AI_MEM_NO_DIGEST:-}" && ( -n "$summary" || -n "$decisions" || -n "$blockers" || -n "$next" ) ]]; then
            [[ -n "$summary" ]] || summary="—"
            [[ -n "$decisions" ]] || decisions="—"
            [[ -n "$blockers" ]] || blockers="—"
            [[ -n "$next" ]] || next="—"

            previous_session_block="- Latest prior session ($previous_session_note), summarized below:"
            previous_session_block+=$'\n'"* **Summary:** $(__ai_mem_cap_field "$summary" 500 "$previous_session_note")"
            previous_session_block+=$'\n'"* **Decisions:** $(__ai_mem_cap_field "$decisions" 500 "$previous_session_note")"
            previous_session_block+=$'\n'"* **Blockers:** $(__ai_mem_cap_field "$blockers" 500 "$previous_session_note")"
            previous_session_block+=$'\n'"* **Next:** $(__ai_mem_cap_field "$next" 500 "$previous_session_note")"
        else
            previous_session_block="- Latest prior session log: $previous_session_label"
            previous_session_block+=$'\n'
            previous_session_block+="Read the latest prior session log for continuity before acting. Do not load the full session history unless the user asks for it."
        fi
    fi

    # A project note straight from the template is worse than no note: the
    # prompt points at it as "Project context", the agent opens it, and finds
    # "[What problem this repository solves]". That reads as context and
    # carries none -- the same present-but-empty failure as a search that
    # returns nothing while looking authoritative. Say so, and say what to do.
    local project_state=""
    if [[ -f "$project_note" ]] && grep -q '\[What problem this repository solves\]' "$project_note" 2>/dev/null; then
        project_state=" -- NOT YET FILLED IN: it is still the blank template, so it holds no context. Read the repo (README, package manifest, AGENTS.md/CLAUDE.md, recent git log) and fill it in early in this session; every future session on this repo starts from it."
    fi
    local project_label="$project_note"
    [[ -n "$project_label" ]] || project_label="none (GUI/MCP global memory; no repository context)"

    # Who uses the project and its business rules, when the project has such a
    # note. It gets its own line because a link inside the project note is easy
    # to miss. Only the path: the note is read when the task needs it.
    local domain_block="" domain_note="${project_note:r}-domain.md"
    if [[ -n "$project_note" && -f "$domain_note" ]]; then
        domain_block=$'\n'"- Users and domain: $domain_note"
        if grep -qF '[Persona name]' "$domain_note" 2>/dev/null; then
            domain_block+=" -- NOT YET FILLED IN: ask the user who uses this project before relying on it."
        else
            domain_block+=" -- read it before you design, change or review a screen, a message or a business rule. For a screen, do the task as the persona it affects, using the questions in the note."
        fi
    fi
    # A global (GUI/MCP) log is created on the first write, so its path may
    # not exist yet. Say so; an agent that tries to read it would otherwise
    # take "not found" for an error.
    local session_state=""
    if [[ -n "$session_note" && ! -e "$session_note" ]]; then
        session_state=" -- not created yet; the first ai-note or session-log write creates it at this path"
    fi
    cat <<EOF
This session:
- Project context: $project_label$project_state$domain_block
$previous_session_block
- Active session log: $session_note$session_state
EOF
}

# Mark the current shell as having loaded AI vault context for the active repo.
__ai_mem_mark_commit_ready() {
    __ai_mem_paths
    local project_name="${1:-}"
    local source="${2:-ai-context}"
    local ready_dir="$AI_MEM_SESSION_DIR/.context-ready"
    local ready_file
    local token

    if [[ -z "$project_name" ]]; then
        project_name="$(__ai_mem_resolve_project)"
    fi

    ready_file="$ready_dir/${project_name}.token"
    __ai_mem_guard "$ready_file" || return 1

    mkdir -p "$ready_dir"

    token="${EPOCHSECONDS:-$(date +%s)}-$$-$RANDOM"
    {
        printf '%s\n' "$token"
        printf 'source=%s\n' "$source"
        printf 'project=%s\n' "$project_name"
        printf 'loaded_at=%s\n' "$(date +%Y-%m-%dT%H:%M:%S%z)"
    } > "$ready_file"

    export AI_MEM_CONTEXT_READY=1
    export AI_MEM_CONTEXT_TOKEN="$token"
    export AI_MEM_CONTEXT_SOURCE="$source"
    export AI_MEM_CONTEXT_READY_FILE="$ready_file"
    export AI_MEM_CONTEXT_PROJECT="$project_name"
}

# Re-export the active-session vars in the CALLER's shell. __ai_mem_prepare_session
# exports them too, but it is always invoked inside $(...) command substitution, so
# those exports die in the subshell and never reach the launched client or its hooks
# (Claude's SessionStart/Stop hooks gate on AI_MEM_ACTIVE_SESSION_LOG).
__ai_mem_export_active() {
    export AI_MEM_ACTIVE_PROJECT="${1:-}"
    export AI_MEM_PREVIOUS_SESSION_LOG="${2:-}"
    export AI_MEM_ACTIVE_SESSION_LOG="${3:-}"
    # These exports outlive the agent in the user's shell. The Claude hooks
    # compare this against the repo they run in, so a later plain `claude` in a
    # different repo does not write that repo's commits into this project's log.
    # The common dir, not the toplevel, so every worktree of one repo matches.
    local git_dir
    git_dir="$(git rev-parse --git-common-dir 2>/dev/null)" || git_dir=""
    export AI_MEM_ACTIVE_GIT_DIR="${git_dir:+${git_dir:A}}"
}

ai-start() {
    __ai_mem_paths
    local project_name="${1:-}"
    shift || true

    local resolved
    resolved="$(__ai_mem_prepare_session "$project_name")" || return 1

    local active_project project_note previous_session_note session_note
    IFS='|' read -r active_project project_note previous_session_note session_note <<< "$resolved"
    __ai_mem_export_active "$active_project" "$previous_session_note" "$session_note"

    local previous_session_label="(none yet)"
    if [[ -n "$previous_session_note" ]]; then
        previous_session_label="$previous_session_note"
    fi

    cat <<EOF
AI memory prepared
- Project: $active_project
- Global: $AI_MEM_GLOBAL
- Project note: $project_note
- Latest prior session log: $previous_session_label
- Active session log: $session_note
EOF
}

ai-context() {
    local project_name="${1:-}"
    local resolved project_note previous_session_note session_note
    resolved="$(__ai_mem_prepare_session "$project_name")" || return 1

    local active_project
    IFS='|' read -r active_project project_note previous_session_note session_note <<< "$resolved"
    __ai_mem_export_active "$active_project" "$previous_session_note" "$session_note"

    __ai_mem_mark_commit_ready "$active_project" "ai-context" || return 1
    __ai_mem_context_prompt "$project_note" "$previous_session_note" "$session_note"
}

# Yes/no helper used by the session-mode prompts. Empty answer counts as no.
__ai_yesno() {
    local prompt="$1" reply
    while true; do
        read -r "reply?${prompt} [y/N] "
        case "$reply" in
            [Yy]*) return 0 ;;
            [Nn]*|"") return 1 ;;
            *) echo "Answer y or n." ;;
        esac
    done
}

# Optional per-session skills, defined by you. Each entry maps a short key to
#   "yes/no prompt::instruction block injected when the skill is enabled"
# and AI_MEM_SKILL_ORDER sets the ask order. Both are empty by default, so a
# stock install asks nothing and injects nothing. Define your own in ~/.zshrc
# BEFORE sourcing this file, e.g.:
#   typeset -gA AI_MEM_SKILLS
#   AI_MEM_SKILLS[terse]='Use terse output this session?::Respond tersely; drop filler and hedging.'
#   AI_MEM_SKILLS[design]='Use strict UI design discipline this session?::Apply careful frontend/UI design review to any design work.'
#   AI_MEM_SKILL_ORDER=(terse design)
# The chosen block is injected into every launched agent, so a session's skills
# persist as instructions for that whole run.
typeset -gA AI_MEM_SKILLS
typeset -ga AI_MEM_SKILL_ORDER

# When OMP is the preferred harness, preserve the requested *-start provider.
# Override these maps before sourcing this file when a provider uses a custom
# OMP name or model. An unmapped launcher falls back to its own name.
typeset -gA AI_MEM_OMP_PROVIDERS
typeset -gA AI_MEM_OMP_MODELS
[[ -n "${AI_MEM_OMP_PROVIDERS[codex]:-}" ]] || AI_MEM_OMP_PROVIDERS[codex]=openai-codex
[[ -n "${AI_MEM_OMP_PROVIDERS[claude]:-}" ]] || AI_MEM_OMP_PROVIDERS[claude]=anthropic
[[ -n "${AI_MEM_OMP_PROVIDERS[gemini]:-}" ]] || AI_MEM_OMP_PROVIDERS[gemini]=google
[[ -n "${AI_MEM_OMP_PROVIDERS[agy]:-}" ]] || AI_MEM_OMP_PROVIDERS[agy]=google
[[ -n "${AI_MEM_OMP_PROVIDERS[opencode]:-}" ]] || AI_MEM_OMP_PROVIDERS[opencode]=opencode
[[ -n "${AI_MEM_OMP_PROVIDERS[cursor]:-}" ]] || AI_MEM_OMP_PROVIDERS[cursor]=cursor

# Ask which optional skills to enable. Each is independent; answer y/n per skill.
# Echoes a pipe-joined list of chosen keys; empty means a plain session.
__ai_session_modes_pick() {
    local modes=() key prompt
    for key in "${AI_MEM_SKILL_ORDER[@]}"; do
        prompt="${AI_MEM_SKILLS[$key]%%::*}"
        [[ -n "$prompt" ]] || continue
        __ai_yesno "$prompt" && modes+=("$key")
    done
    print -r -- "${(j:|:)modes}"
}

# Build the instruction block to inject from the chosen skill keys.
__ai_session_modes_instructions() {
    local modes="$1" block="" m text
    for m in ${(s:|:)modes}; do
        text="${AI_MEM_SKILLS[$m]#*::}"
        [[ -n "$text" ]] && block+="$text"$'\n\n'
    done
    print -r -- "${block%$'\n\n'}"
}

# Start an AI client with the shared memory block and the chosen session mode.
__ai_session_start() {
    local requested_launcher="${1:-}"
    local launcher="${AI_MEM_PREFERRED_HARNESS:-$requested_launcher}"
    if (( $# > 0 )); then
        shift
    fi

    if [[ -n "${AI_MEM_PREFERRED_HARNESS:-}" && "$requested_launcher" != "$launcher" ]]; then
        echo "ai-memory: $requested_launcher-start is using preferred harness $launcher" >&2
    fi
    # Keep the user's requested launcher visible to a preferred harness. This
    # lets one OMP harness route codex-start and claude-start to different
    # providers instead of silently using OMP's default provider for both.
    export AI_MEM_REQUESTED_LAUNCHER="$requested_launcher"

    # Warn (never block) if this shell is running a stale copy. Everything
    # below would otherwise succeed quietly using the old behaviour, and the
    # only symptom is a fix that appears not to have worked.
    local _fp_now
    _fp_now="$(__ai_mem_fingerprint)"
    if [[ -n "$AI_MEM_SOURCED_FINGERPRINT" && -n "$_fp_now" \
          && "$_fp_now" != "$AI_MEM_SOURCED_FINGERPRINT" ]]; then
        echo "ai-memory: this shell loaded an older copy of ai-mem; the files on disk have changed since." >&2
        echo "           Run 'source ~/.zshrc' or open a new terminal to pick up the current version." >&2
    fi
    # Interactive launchers treat remaining args as the opening task. GUI RPC
    # args configure the transport and must never leak into vault context.
    local session_prompt=""
    [[ -z "${AI_MEM_NONINTERACTIVE:-}" ]] && session_prompt="${*:-}"

    # Fail fast with a clear message if the agent's CLI is missing, before a
    # session log is created. Cursor is exempt: its adapter falls back to opening
    # the app when the `cursor` CLI is absent.
    if [[ "$launcher" != cursor ]] && ! command -v "$launcher" >/dev/null 2>&1; then
        echo "ai-memory: '$launcher' CLI not found on PATH. Install it, or remove it from AI_MEM_HARNESSES." >&2
        return 1
    fi

    local resolved
    resolved="$(__ai_mem_prepare_session)" || return 1

    local active_project project_note previous_session_note session_note
    IFS='|' read -r active_project project_note previous_session_note session_note <<< "$resolved"
    __ai_mem_export_active "$active_project" "$previous_session_note" "$session_note"

    local session_modes mode_block
    if [[ -n "${AI_MEM_NONINTERACTIVE:-}" ]]; then
        # GUI/RPC launchers have no terminal for the skill picker. They still
        # use the same *-start pipeline, with optional explicit skill keys.
        session_modes="${AI_MEM_MANUAL_SKILLS:-}"
    elif [[ -n "${AI_MEM_MANUAL_SKILLS:-}" ]]; then
        # One-off opt-in for skills that should not appear in the startup picker.
        session_modes="$AI_MEM_MANUAL_SKILLS"
    else
        session_modes="$(__ai_session_modes_pick)" || return 1
    fi
    mode_block="$(__ai_session_modes_instructions "$session_modes")"

    # AI_SESSION_MODES carries the chosen skill keys; AI_SESSION_STYLE_LABEL
    # carries the assembled instruction block for launchers to inject.
    export AI_SESSION_MODES="$session_modes"
    export AI_SESSION_STYLE_LABEL="$mode_block"

    # The omp adapter sends the shared part where OMP caches it across
    # sessions, so it gets that part separately. zsh scopes locals
    # dynamically: the adapter called below sees shared_prompt.
    local memory_prompt shared_prompt=""
    if [[ "$launcher" == omp ]]; then
        shared_prompt="$(__ai_mem_context_shared)" || return 1
        memory_prompt="$(__ai_mem_context_session "$project_note" "$previous_session_note" "$session_note")"
    else
        memory_prompt="$(__ai_mem_context_prompt "$project_note" "$previous_session_note" "$session_note")"
    fi

    # OMP receives the selected skill files through its system-prompt channel;
    # do not duplicate the short picker blocks in its opening user message,
    # where OMP can mistake names such as "caveman skill" for skill:// refs.
    if [[ -n "$mode_block" && "$launcher" != omp ]]; then
        memory_prompt+=$'\n\n'
        memory_prompt+="$mode_block"
    fi
    if [[ -n "$session_prompt" ]]; then
        memory_prompt+=$'\n\n'
        memory_prompt+="$session_prompt"
    fi
    # A task for the whole session (e.g. the ai-about-me interview). It rides
    # in the opening message only: adapters also forward "$@" as CLI args,
    # so passing it as an argument would send it twice to some harnesses.
    if [[ -n "${AI_MEM_SESSION_TASK:-}" ]]; then
        memory_prompt+=$'\n\n'
        memory_prompt+="$AI_MEM_SESSION_TASK"
    else
        __ai_mem_about_me_hint
    fi

    __ai_mem_mark_commit_ready "$active_project" "$launcher-start" || return 1

    # Dispatch to the agent adapter. Each adapter is passed the assembled
    # memory prompt, the mode block, and any remaining CLI args (e.g. files to
    # open). Adapters live in adapters.zsh; add one to support a new agent.
    if ! typeset -f "__ai_adapter_$launcher" >/dev/null; then
        echo "Unknown AI launcher: $launcher (define __ai_adapter_$launcher in adapters.zsh)" >&2
        return 1
    fi
    "__ai_adapter_$launcher" "$memory_prompt" "$mode_block" "$@"
}

# Load the harness adapters, then generate a <name>-start launcher for every
# registered harness that has a matching adapter. AI_MEM_HARNESSES is preferred;
# AI_MEM_AGENTS remains a compatibility alias for existing installs.
source "$AI_MEM_HOME/adapters.zsh"
: "${AI_MEM_HARNESSES:=${AI_MEM_AGENTS:-claude codex agy gemini cursor opencode omp}}"
export AI_MEM_HARNESSES
export AI_MEM_AGENTS="$AI_MEM_HARNESSES"
for _ai_agent in ${(z)AI_MEM_HARNESSES}; do
    if typeset -f "__ai_adapter_$_ai_agent" >/dev/null; then
        # A same-named alias (e.g. from another plugin) makes zsh refuse to
        # `eval` a function definition of that name at all -- "defining
        # function based on alias", parse error near '()'. Clear it first;
        # the function this defines is what should win.
        unalias "${_ai_agent}-start" 2>/dev/null
        eval "${_ai_agent}-start() { __ai_session_start ${_ai_agent} \"\$@\"; }"
    fi
done
unset _ai_agent

__ai_mem_current_project() {
    __ai_mem_resolve_project
}

# Create a global (GUI/MCP) session log at $1 if it does not exist yet. Global
# logs are created lazily, on the first write, so a read-only conversation
# leaves no empty note behind. `previous:` links the newest log with content.
# `project:` links the project note, as in a terminal session log: without it
# ai-mem-lint reports the log as orphaned and the graph shows it unconnected.
__ai_mem_create_global_log() {
    local session_note="$1" project_name="$2" previous prev_link=""
    [[ -f "$session_note" ]] && return 0
    __ai_mem_guard "$session_note" || return 1
    previous="$(__ai_mem_latest_session_log "$project_name")" || return 1
    [[ -n "$previous" ]] && prev_link="[[${previous:t:r}]]"
    mkdir -p "${session_note:h}"
    print -rl -- "---" "type: ai-global-session" "date: $(date +%Y-%m-%d)" "project: \"[[$project_name]]\"" \
        "previous: \"$prev_link\"" "---" "" "# Global Session Notes" > "$session_note"
}

__ai_mem_today_session_log() {
    __ai_mem_paths
    local project_name="${1:-}"
    if [[ -z "$project_name" ]]; then
        project_name="$(__ai_mem_resolve_project)"
    fi

    __ai_mem_ensure_vault || return 1

    local today
    today="$(date +%Y-%m-%d)"
    local project_session_dir
    project_session_dir="$(__ai_mem_project_session_dir "$project_name")"

    local global_session=0
    [[ "${AI_MEM_GLOBAL_SESSION:-}" == "1" ]] && global_session=1

    # A global session's path is pinned by the MCP server before the file
    # exists; the first write creates it there.
    if [[ -n "${AI_MEM_ACTIVE_SESSION_LOG:-}" ]] && { (( global_session )) || [[ -f "$AI_MEM_ACTIVE_SESSION_LOG" ]]; }; then
        case "$AI_MEM_ACTIVE_SESSION_LOG" in
            "$AI_MEM_ROOT"|"$AI_MEM_ROOT"/*)
                if [[ "$AI_MEM_ACTIVE_SESSION_LOG" == "$project_session_dir/${project_name}-${today}_"*.md ]]; then
                    if (( global_session )); then
                        __ai_mem_create_global_log "$AI_MEM_ACTIVE_SESSION_LOG" "$project_name" || return 1
                    fi
                    print -r -- "$AI_MEM_ACTIVE_SESSION_LOG"
                    return 0
                fi
                ;;
        esac
    fi

    local latest=""
    latest="$(find "$project_session_dir" -maxdepth 1 -type f -name "${project_name}-${today}_*.md" 2>/dev/null | sort | tail -n 1)" || true
    if [[ -z "$latest" ]]; then
        latest="$(find "$AI_MEM_SESSION_DIR" -maxdepth 1 -type f -name "${project_name}-${today}_*.md" 2>/dev/null | sort | tail -n 1)" || true
    fi
    if [[ -n "$latest" ]]; then
        __ai_mem_guard "$latest" || return 1
        print -r -- "$latest"
        return 0
    fi

    local session_note="$project_session_dir/${project_name}-${today}_$(date +%H-%M-%S).md"
    __ai_mem_guard "$session_note" || return 1
    if (( global_session )); then
        __ai_mem_create_global_log "$session_note" "$project_name" || return 1
        print -r -- "$session_note"
        return 0
    fi
    mkdir -p "$project_session_dir"
    SESSION_DATE="$today" PROJECT_NAME="$project_name" perl -0pe 's/\{\{date\}\}/$ENV{SESSION_DATE}/g; s/\{\{project_name\}\}/$ENV{PROJECT_NAME}/g' \
        "$AI_MEM_SESSION_DIR/_session_template.md" > "$session_note"
    print -r -- "$session_note"
}

codex-note() {
    ai-note "$@"
}

ai-note() {
    local note_text="${*:-}"
    if [[ -z "$note_text" ]]; then
        echo "Usage: ai-note <note text>"
        return 1
    fi

    local project_name session_note timestamp
    project_name="$(__ai_mem_current_project)" || return 1
    session_note="$(__ai_mem_today_session_log "$project_name")" || return 1
    timestamp="$(date +%H:%M)"

    __ai_mem_guard "$session_note" || return 1

    if ! grep -q '^### Live Notes' "$session_note" 2>/dev/null; then
        printf '\n### Live Notes\n' >> "$session_note"
    fi

    printf '\n- %s %s\n' "$timestamp" "$note_text" >> "$session_note"
    __ai_mem_vault_backup
    printf 'Appended to %s\n' "$session_note"
}

codex-lesson() {
    ai-lesson "$@"
}

# Cross-project memory: a mistake, decision, or reusable solution, filed under
# a topic instead of a single project's session log. One flat file per topic
# (ADR/postmortem shape, not a full wiki) so ai-mem-search already covers it
# for free -- no new search path, no taxonomy to maintain.
ai-lesson() {
    local topic="${1:-}" problem="${2:-}" solution="${3:-}"
    if [[ -z "$topic" || -z "$problem" || -z "$solution" ]]; then
        echo "Usage: ai-lesson <topic-slug> <problem> <solution>"
        return 1
    fi

    local slug
    slug="$(print -r -- "$topic" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')"
    if [[ -z "$slug" ]]; then
        echo "ai-lesson: topic slug must contain at least one letter or digit"
        return 1
    fi

    local project_name lesson_file timestamp
    project_name="$(__ai_mem_current_project)" || return 1
    # Run from inside the vault, the project resolves to the vault's own repo
    # or folder name: on a real vault 36 lesson entries were tagged with the
    # vault repo's name, a project that does not exist. Inside the vault, use
    # the active session's project, or refuse rather than guess.
    if [[ -z "${AI_MEM_FORCE_PROJECT:-}" ]]; then
        local here_root vault_root
        here_root="$(git rev-parse --show-toplevel 2>/dev/null)"
        vault_root="$(git -C "$AI_MEM_ROOT" rev-parse --show-toplevel 2>/dev/null)"
        if [[ "${PWD:A}/" == "${AI_MEM_ROOT:A}/"* || ( -n "$here_root" && "$here_root" == "$vault_root" ) ]]; then
            if [[ -z "${AI_MEM_ACTIVE_PROJECT:-}" ]]; then
                echo "ai-lesson: run from inside the memory vault, so the project is unknown. Run it from the project's repo, or set AI_MEM_ACTIVE_PROJECT=<project>." >&2
                return 1
            fi
            project_name="$AI_MEM_ACTIVE_PROJECT"
        fi
    fi
    lesson_file="$AI_MEM_ROOT/_lessons/${slug}.md"
    timestamp="$(date '+%Y-%m-%d %H:%M')"

    __ai_mem_guard "$lesson_file" || return 1

    if [[ ! -f "$lesson_file" ]]; then
        mkdir -p "$AI_MEM_ROOT/_lessons"
        local lesson_template="$AI_MEM_ROOT/_lessons/_lesson_template.md"
        if [[ -f "$lesson_template" ]]; then
            TOPIC="$slug" perl -0pe 's/\{\{topic\}\}/$ENV{TOPIC}/g' "$lesson_template" \
                | awk '/^# /{print; exit} {print}' > "$lesson_file"
        else
            printf -- '---\ntype: ai-lesson\ntopic: %s\n---\n\n# %s\n' "$slug" "$slug" > "$lesson_file"
        fi
    fi

    printf -- '\n## %s [[%s]]\n\n### Problem\n%s\n\n### Solution\n%s\n' \
        "$timestamp" "$project_name" "$problem" "$solution" >> "$lesson_file"
    __ai_mem_vault_backup
    # Make the reinforcement visible: a second-or-later entry is the same
    # lesson firing again, which ai-mem-search now ranks higher. Derived from
    # the entries themselves, so nothing is stored twice.
    local recalls
    recalls="$(grep -c '^## [0-9]' "$lesson_file" 2>/dev/null)"
    if (( recalls > 1 )); then
        printf 'Reinforced %s -- %d recalls now, so it ranks higher in ai-mem-search\n' "$lesson_file" "$recalls"
    else
        printf 'Appended to %s\n' "$lesson_file"
    fi
}

# Ingests a distilled record of an external artifact (meeting, video, voice
# note, ...) into the vault as ONE flat note per source_id under _transcripts/.
# The heavy lifting -- transcription and distillation -- happens upstream
# (fimbria); this only takes the already-distilled metadata as flags and files
# it in reversible Markdown. Deliberately NOT a raw-transcript store: there is
# no --text flag, the note LINKS to --transcript-path instead of embedding it
# (distill, don't dump). Mirrors ai-lesson's one-file-per-slug create-or-update
# shape so ai-mem-search covers it for free -- no new search path.
#
# Metadata arrives as flags, not JSON: parsing arbitrary JSON in pure zsh would
# need jq, and a new external dependency is exactly what this project refuses.
ai-mem-ingest() {
    local source_id="" title="" date="" kind="" source_uri="" transcript_path=""
    local project="" summary=""
    local -a persons decisions actions
    persons=(); decisions=(); actions=()

    while (( $# )); do
        case "$1" in
            --source-id)       source_id="${2:-}"; shift 2 ;;
            --title)           title="${2:-}"; shift 2 ;;
            --date)            date="${2:-}"; shift 2 ;;
            --kind)            kind="${2:-}"; shift 2 ;;
            --source-uri)      source_uri="${2:-}"; shift 2 ;;
            --transcript-path) transcript_path="${2:-}"; shift 2 ;;
            --project)         project="${2:-}"; shift 2 ;;
            --summary)         summary="${2:-}"; shift 2 ;;
            --person)          persons+=("${2:-}"); shift 2 ;;
            --decision)        decisions+=("${2:-}"); shift 2 ;;
            --action)          actions+=("${2:-}"); shift 2 ;;
            *) print -r -- "ai-mem-ingest: unknown flag: $1" >&2; return 1 ;;
        esac
    done

    if [[ -z "$source_id" || -z "$title" || -z "$date" ]]; then
        print -r -- "Usage: ai-mem-ingest --source-id <id> --title <t> --date <ISO> [--kind <meeting|video|voice-note|other>] [--source-uri <path/url>] [--transcript-path <path>] [--project <name>] [--person <name> ...] [--summary <text>] [--decision <text> ...] [--action <text> ...]" >&2
        print -r -- "ai-mem-ingest: --source-id, --title, and --date are required" >&2
        return 1
    fi

    # Dedup key: the filename is slug(source_id), slugified flat exactly like
    # ai-lesson so a crafted source_id cannot path-traverse out of _transcripts/,
    # and a re-ingest of the same source_id lands on the same file (update, not
    # a duplicate).
    local slug
    slug="$(print -r -- "$source_id" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g')"
    if [[ -z "$slug" ]]; then
        print -r -- "ai-mem-ingest: --source-id must contain at least one letter or digit" >&2
        return 1
    fi

    local transcript_file="$AI_MEM_ROOT/_transcripts/${slug}.md"
    __ai_mem_guard "$transcript_file" || return 1

    # Optional project wikilink: an explicit --project wins, else the pinned
    # active session's project. Unlike ai-lesson this does NOT fall back to the
    # cwd basename -- an ingested artifact may belong to no project at all.
    local project_name="$project"
    [[ -z "$project_name" && -n "${AI_MEM_ACTIVE_PROJECT:-}" ]] && project_name="$AI_MEM_ACTIVE_PROJECT"

    mkdir -p "$AI_MEM_ROOT/_transcripts"

    # Build the whole note in a temp file and mv it into place, so a re-ingest
    # OVERWRITES (updates) the one file rather than appending a second copy.
    local tmp
    tmp="$(mktemp)"
    {
        print -r -- "---"
        print -r -- "type: ai-transcript"
        print -r -- "date: $date"
        print -r -- "title: $title"
        [[ -n "$kind" ]]       && print -r -- "kind: $kind"
        print -r -- "source_uri: $source_uri"
        print -r -- "source_id: $source_id"
        [[ -n "$project_name" ]] && print -r -- "project: \"[[$project_name]]\""
        print -r -- "---"
        print -r -- ""
        print -r -- "# $title"

        if (( ${#persons} )); then
            local -a plinks; plinks=()
            local p
            for p in "${persons[@]}"; do plinks+=("[[$p]]"); done
            print -r -- ""
            print -r -- "Attendees: ${(j: :)plinks}"
        fi

        if [[ -n "$summary" ]]; then
            print -r -- ""
            print -r -- "## Summary"
            print -r -- ""
            print -r -- "$summary"
        fi

        print -r -- ""
        print -r -- "## Decisions"
        print -r -- ""
        if (( ${#decisions} )); then
            local d
            for d in "${decisions[@]}"; do print -r -- "- $d"; done
        fi

        print -r -- ""
        print -r -- "## Action items"
        print -r -- ""
        if (( ${#actions} )); then
            local a
            for a in "${actions[@]}"; do print -r -- "- $a"; done
        fi

        # Distill, don't dump: only a relative link to the source transcript,
        # never its body. There is no flag that could carry the body.
        if [[ -n "$transcript_path" ]]; then
            print -r -- ""
            print -r -- "## Source"
            print -r -- ""
            print -r -- "- Transcript: [$transcript_path]($transcript_path)"
        fi
    } > "$tmp"

    local existed=0
    [[ -f "$transcript_file" ]] && existed=1
    mv "$tmp" "$transcript_file"

    __ai_mem_vault_backup

    if (( existed )); then
        printf 'Updated %s\n' "$transcript_file"
    else
        printf 'Ingested %s\n' "$transcript_file"
    fi
}
# Lints the vault's links: session logs missing a project wikilink, previous
# links pointing at a note that no longer exists, and project notes nothing
# links back to. Pure grep/find -- no new dependency, catches exactly the
# "isolated dots in Graph View" class of problem before you have to notice it
# by eye.
ai-mem-lint() {
    __ai_mem_paths
    local fix=0
    [[ "${1:-}" == "--fix" ]] && fix=1
    # Declared once here: re-declaring a set local (`local pname` inside a
    # loop or a later block) makes zsh print "pname=value" to stdout.
    local issues=0 f label target pname otmp
    # Open Knowledge Format names exactly one required frontmatter field:
    # `type`. Every note the vault ships already declares one except session
    # logs, which predate the field -- so a vault that has been in use carries
    # a backlog of them. Counted rather than listed: one actionable line beats
    # several hundred identical ones, and the fix is a single pass anyway.
    local -a untyped_files

    while IFS= read -r -d '' f; do
        [[ "${f:t}" == "_session_template.md" ]] && continue

        grep -qm1 '^type: ' "$f" 2>/dev/null || untyped_files+=("$f")

        if ! grep -qm1 -E '^project:.*\[\[.*\]\]' "$f" 2>/dev/null; then
            print -r -- "orphaned session log (no project link): $f"
            (( issues++ ))
        fi

        label="$(grep -m1 '^previous:' "$f" 2>/dev/null)"
        if [[ "$label" == *'[['* ]]; then
            target="${label#*\[\[}"
            target="${target%%\]\]*}"
            # ai-mem-sleep moves older logs into the project's _archive/, and
            # Obsidian resolves a link by basename anywhere in the vault. A
            # link to an archived log still opens, so it is not dangling.
            # A project renamed mid-history links its first log to a log in
            # the old project's folder; Obsidian resolves that by basename,
            # so look vault-wide before calling it dangling (rare, so cheap).
            if [[ ! -f "${f:h}/${target}.md" && ! -f "${f:h}/_archive/${target}.md" \
                  && -z "$(find "$AI_MEM_SESSION_DIR" -name "${target}.md" -print -quit 2>/dev/null)" ]]; then
                print -r -- "dangling previous link: $f -> [[${target}]] (not found)"
                (( issues++ ))
            fi
        fi
    done < <(find "$AI_MEM_SESSION_DIR" -maxdepth 2 -name "*.md" -print0 2>/dev/null)

    while IFS= read -r -d '' f; do
        [[ "${f:t}" == _*_template.md ]] && continue
        # A domain note belongs to its project note, not to a session log.
        [[ "$f" == *-domain.md && -f "${f%-domain.md}.md" ]] && continue
        pname="${f:t:r}"
        if ! grep -rq -- "\[\[${pname}\]\]" "$AI_MEM_SESSION_DIR" 2>/dev/null; then
            print -r -- "unreferenced project note (no session log links to it): $f"
            (( issues++ ))
        fi
    done < <(find "$AI_MEM_PROJECT_DIR" -maxdepth 1 -name "*.md" -print0 2>/dev/null)

    # The template is skipped by the loop above, and rightly -- it is not a
    # note. But it is what every future log is copied from, so a template
    # without `type:` quietly re-creates the whole backlog one session at a
    # time. An existing install keeps its own copy of the template and never
    # picks up a newer one, so fixing the shipped file is not enough.
    local tmpl="$AI_MEM_SESSION_DIR/_session_template.md"
    if [[ -f "$tmpl" ]] && ! grep -qm1 '^type: ' "$tmpl"; then
        if (( fix )); then
            __ai_mem_guard "$tmpl" >/dev/null && {
                local ttmp="$tmpl.aimem-backfill"
                if [[ "$(head -1 "$tmpl")" == "---" ]]; then
                    { head -1 "$tmpl"; print -r -- "type: ai-session-log"; tail -n +2 "$tmpl"; } > "$ttmp"
                else
                    { print -rl -- "---" "type: ai-session-log" "---" ""; cat "$tmpl"; } > "$ttmp"
                fi
                mv "$ttmp" "$tmpl"
                print -r -- "added \`type:\` to the session log template, so new logs carry it"
            }
        else
            print -r -- "the session log template has no \`type:\` field, so every new log will lack one. Fix with: ai-mem-lint --fix"
            (( issues++ ))
        fi
    fi

    # Logs already written from a stale template stay orphaned until repaired.
    # Reporting them without offering the fix leaves the user to hand-edit
    # hundreds of files, which nobody does.
    local -a orphan_files
    while IFS= read -r -d '' f; do
        [[ "${f:t}" == "_session_template.md" ]] && continue
        grep -qm1 -E '^project:.*\[\[.*\]\]' "$f" 2>/dev/null && continue
        grep -qm1 -E '^project: .+' "$f" 2>/dev/null && orphan_files+=("$f")
    done < <(find "$AI_MEM_SESSION_DIR" -maxdepth 2 -name "*.md" -print0 2>/dev/null)

    if (( $#orphan_files && fix )); then
        for f in $orphan_files; do
            __ai_mem_guard "$f" >/dev/null || continue
            pname="$(grep -m1 '^project: ' "$f" | sed 's/^project: *//; s/^"//; s/"$//')"
            [[ -n "$pname" ]] || continue
            otmp="$f.aimem-link"
            sed "s|^project: .*$|project: \"[[${pname}]]\"|" "$f" > "$otmp" && mv "$otmp" "$f"
        done
        print -r -- "linked $#orphan_files session log(s) back to their project note"
    fi

    if (( $#untyped_files )); then
        if (( fix )); then
            # Written by hand rather than with `sed -i`, whose in-place flag
            # takes an argument on BSD and not on GNU -- a portability trap
            # for a one-liner a user would otherwise paste from the README.
            local tmp
            for f in $untyped_files; do
                __ai_mem_guard "$f" >/dev/null || continue
                tmp="$f.aimem-backfill"
                if [[ "$(head -1 "$f")" == "---" ]]; then
                    { head -1 "$f"; print -r -- "type: ai-session-log"; tail -n +2 "$f"; } > "$tmp"
                else
                    { print -rl -- "---" "type: ai-session-log" "---" ""; cat "$f"; } > "$tmp"
                fi
                mv "$tmp" "$f"
            done
            print -r -- "backfilled \`type: ai-session-log\` into $#untyped_files session log(s)"
        else
            print -r -- "$#untyped_files session log(s) missing the \`type:\` frontmatter field (Open Knowledge Format requires it). Fix with: ai-mem-lint --fix"
            (( issues++ ))
        fi
    fi


    # Links to notes not written yet: a [[target]] with no note of that name.
    # Obsidian treats these as intentional -- clicking one creates the note --
    # so they are reported as a ranked summary, NOT counted as issues. A target
    # linked from many notes is a missing hub worth writing; a target linked
    # once is a breadcrumb. On a real vault 206 of 220 lint issues were these
    # (people in meeting transcripts, projects without a note), and listing
    # each one as an error buried the 14 that were real. Wikilinks resolve by
    # basename (the same way ai-mem-serve draws them); a folder path
    # ([[_idea/x]], [[../dir/x]]) resolves by its last segment.
    #
    # Not links, so never counted: text inside `inline code` or a fenced code
    # block, where a shell test such as [[ -n $X ]] looks like a wikilink, and
    # {{placeholder}} targets in the note templates.
    #
    # One awk pass over the vault, never a process per file -- a per-file scan
    # is the 25s antipattern ai-mem-search documents. Scope is the vault root
    # derived from AI_MEM_SESSION_DIR (its parent), the same subtree the rest
    # of this linter walks, so a caller that redirects the session dir
    # redirects this too.
    local vault="${AI_MEM_SESSION_DIR:h}"
    local known_file
    known_file="$(mktemp)"
    find "$vault" -name '*.md' -not -path '*/.git/*' 2>/dev/null \
        | awk '{ sub(/.*\//, ""); sub(/\.md$/, ""); print }' > "$known_file"
    local unwritten
    unwritten="$(find "$vault" -name '*.md' -not -path '*/.git/*' -exec awk -v kf="$known_file" '
        FILENAME == kf { known[$0] = 1; next }
        FNR == 1 { fence = 0 }
        /^[ \t]*(```|~~~)/ { fence = !fence; next }
        fence { next }
        {
            line = $0
            gsub(/`[^`]*`/, "", line)
            while (match(line, /\[\[[^\]]+\]\]/)) {
                t = substr(line, RSTART + 2, RLENGTH - 4)
                line = substr(line, RSTART + RLENGTH)
                sub(/\|.*/, "", t); sub(/#.*/, "", t)
                sub(/^ +/, "", t); sub(/ +$/, "", t)
                if (t == "" || index(t, "{{")) continue
                b = t; sub(/.*\//, "", b)
                if ((t in known) || (b in known)) continue
                print t
            }
        }' "$known_file" {} + 2>/dev/null)"
    rm -f "$known_file"
    if [[ -n "$unwritten" ]]; then
        # Most-linked first, ties by name; the top 10 only, with the total.
        local n_links n_targets top
        n_links="$(print -r -- "$unwritten" | wc -l | tr -d ' ')"
        n_targets="$(print -r -- "$unwritten" | sort -u | wc -l | tr -d ' ')"
        top="$(print -r -- "$unwritten" | sort | uniq -c | sort -k1,1nr -k2 | head -10 \
            | awk '{ c = $1; sub(/^ *[0-9]+ /, ""); printf "%s[[%s]] %s", (NR > 1 ? ", " : ""), $0, c }')"
        print -r -- "note: $n_links link(s) to $n_targets note(s) not written yet. Not errors -- Obsidian creates a note when its link is clicked. Write the most-linked first; find where one is used with: ai-mem-search '[[name]]'"
        print -r -- "  most linked: $top"
    fi
    if (( issues == 0 )); then
        print -r -- "ok: vault links are clean"
    else
        print -r -- "$issues issue(s) found"
    fi
    return $(( issues > 0 ? 1 : 0 ))
}

# Prints each given session log that holds nothing a later session can use:
# frontmatter, the template heading, [placeholder] bullets, and at most an
# Auto Session Log block that recorded no commits and a clean tree. These are
# sessions that were opened and closed with nothing written. One awk pass over
# all files. A 0-byte file is never printed, so it is never archived.
__ai_mem_unfilled_logs() {
    (( $# )) || return 0
    awk '
        function flush() { if (cur != "" && !content) print cur }
        FNR == 1 { flush(); cur = FILENAME; content = 0; fm = ($0 == "---"); if (fm) next }
        content { next }
        # Frontmatter holds only "key: value" lines. A fence that never closes
        # must not hide the body, so the first other line ends frontmatter and
        # is read as body: a broken log is kept, never called unfilled.
        fm { if ($0 == "---") { fm = 0; next } if ($0 ~ /^[A-Za-z_][A-Za-z0-9_-]*:/) next; fm = 0 }
        /^[[:space:]]*$/ || $0 == "# Session Outcome" || $0 == "# Global Session Notes" { next }
        /^\* \*\*[^*]+:\*\*[[:space:]]*\[.*\]$/ && !/\[\[/ { next }
        $0 == "## Auto Session Log" || /^_Auto-generated .*_$/ || /^\* \*\*(Repo|Branch):\*\* / { next }
        $0 == "* **Commits this session:**" || $0 == "- (no commits this session)" { next }
        $0 == "* **Uncommitted changes at last checkpoint:**" || $0 == "- (working tree clean)" { next }
        { content = 1 }
        END { flush() }
    ' "$@" 2>/dev/null
}

# ai-mem-sleep: the vault's "bedtime" pass -- consolidation, decay and lint in
# one run, modelled on how a brain sleeps. It NEVER prunes a lesson: the
# failure->fix records in _lessons/ are the durable knowledge that must survive,
# and reinforcement already strengthens them. Only ephemeral SESSION LOGS decay,
# and even they are ARCHIVED (moved under the project's _archive/, which
# ai-mem-search skips), never deleted -- git keeps every move reversible.
#
# Unfilled logs (see __ai_mem_unfilled_logs) are archived once they are dated
# before yesterday, whatever KEEP says, and they do not count toward KEEP. Most
# sessions are opened and closed without a note, so counting them let empty
# templates push every real log out of the hot set.
#
# Dry run by default: it reports what would move and nothing changes on disk.
# --apply performs the archive moves and backs the vault up. Tunables:
#   AI_MEM_SLEEP_KEEP        newest filled logs per project kept hot  (default 5)
#   AI_MEM_SLEEP_DAYS        archive logs older than this many days   (default 90)
#   AI_MEM_SLEEP_CONSOLIDATE flag a project with this many hot logs   (default 8)
ai-mem-sleep() {
    __ai_mem_paths
    local apply=0
    [[ "${1:-}" == "--apply" ]] && apply=1

    zmodload zsh/datetime 2>/dev/null
    local keep="${AI_MEM_SLEEP_KEEP:-5}"
    local days="${AI_MEM_SLEEP_DAYS:-90}"
    local ripe="${AI_MEM_SLEEP_CONSOLIDATE:-8}"
    # Cut-off date as a string. Filenames carry YYYY-MM-DD, which sorts and
    # compares chronologically as text, so no BSD-vs-GNU `date` parsing is
    # needed -- strftime on an epoch offset is portable and dependency-free.
    local cutoff empty_cutoff
    cutoff="$(strftime '%Y-%m-%d' $(( EPOCHSECONDS - days * 86400 )))"
    # ponytail: dated before yesterday = at least 24h old. A session still
    # running after that long loses its log to the archive; the Stop hook then
    # skips the missing file. Raise this if multi-day sessions become normal.
    empty_cutoff="$(strftime '%Y-%m-%d' $(( EPOCHSECONDS - 86400 )))"

    if (( apply )); then
        print -r -- "ai-mem-sleep: applying. Keep newest $keep filled logs per project; archive session logs dated before $cutoff, and unfilled logs dated before $empty_cutoff."
    else
        print -r -- "ai-mem-sleep: dry run (nothing moves). Keep newest $keep filled logs per project; would archive logs dated before $cutoff, and unfilled logs dated before $empty_cutoff."
    fi
    print -r -- "Lessons are never touched -- only ephemeral session logs, and they are archived, not deleted."
    print -r -- "--"

    local sessions_root="$AI_MEM_SESSION_DIR"
    if [[ ! -d "$sessions_root" ]]; then
        print -r -- "no session logs at $sessions_root -- nothing to do"
        return 0
    fi

    local -i total_archived=0
    local project pdir log sidecar stem logdate
    local -a logs filled unfilled stale empty
    local -i i hot remaining
    for pdir in "$sessions_root"/*(/N); do
        project="${pdir:t}"
        # Skip the archive dir itself and any bookkeeping dir (leading _ or .).
        [[ "$project" == [_.]* ]] && continue

        # Newest first: a log's name starts with the project slug, so name order
        # is date order within one project. (On) sorts by name, descending.
        logs=( "$pdir"/*.md(N.On) )
        (( ${#logs} )) || continue
        unfilled=( ${(f)"$(__ai_mem_unfilled_logs "${logs[@]}")"} )
        filled=( ${logs:|unfilled} )

        empty=()
        for log in "${unfilled[@]}"; do
            stem="${${log:t:r}%%_*}"; logdate="${stem: -10}"
            [[ "$logdate" =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' ]] || continue   # not a dated log
            [[ "$logdate" < "$empty_cutoff" ]] && empty+=( "$log" )
        done

        # The newest KEEP filled logs stay hot however old they are, so a
        # dormant project keeps a readable recent history instead of emptying out.
        hot=$(( keep < ${#filled} ? keep : ${#filled} ))
        stale=()
        for (( i = hot + 1; i <= ${#filled}; i++ )); do
            log="${filled[i]}"
            stem="${${log:t:r}%%_*}"      # "proj-2026-08-20_10-00-00.md" -> "proj-2026-08-20"
            logdate="${stem: -10}"          # -> "2026-08-20"
            [[ "$logdate" =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' ]] || continue   # not a dated log
            [[ "$logdate" < "$cutoff" ]] || continue                          # not old enough
            stale+=( "$log" )
        done
        remaining=$(( ${#filled} - ${#stale} ))

        (( ${#empty} )) && print -r -- "$project: ${#empty} unfilled log(s) to archive (nothing was recorded in them)"
        (( ${#stale} )) && print -r -- "$project: ${#stale} log(s) to archive (of ${#filled} filled, keeping newest $hot)"
        if (( apply && ${#stale} + ${#empty} )); then
            mkdir -p "$pdir/_archive"
            for log in "${stale[@]}" "${empty[@]}"; do
                mv -- "$log" "$pdir/_archive/"
                sidecar="${log:r}.startsha"
                [[ -f "$sidecar" ]] && mv -- "$sidecar" "$pdir/_archive/"
            done
        fi
        (( total_archived += ${#stale} + ${#empty} ))

        # Consolidation candidate: many still-hot logs are unconsolidated
        # knowledge -- a nudge to distil them into a durable lesson.
        if (( remaining >= ripe )); then
            print -r -- "$project: $remaining hot logs -- consolidation candidate (distil into a _lessons/ note)"
        fi
    done

    print -r -- "--"
    if (( apply && total_archived > 0 )); then
        __ai_mem_vault_backup
        print -r -- "Archived $total_archived session log(s) -- reversible: in each project's _archive/ and in git history."
    elif (( total_archived > 0 )); then
        print -r -- "Would archive $total_archived session log(s). Re-run with --apply to move them."
    else
        print -r -- "No session logs old enough to archive."
    fi

    print -r -- "--"
    print -r -- "lint:"
    ai-mem-lint
}

# ai-mem-sleep-schedule: run the bedtime pass on its own, nightly. A scheduled
# shell does not source ~/.zshrc, so the job sources the module directly
# ($AI_MEM_HOME/ai-mem.zsh) before calling ai-mem-sleep --apply. macOS uses a
# launchd LaunchAgent; every other platform uses crontab.
#
#   ai-mem-sleep-schedule                        print what it would install
#   ai-mem-sleep-schedule --install [--at HH:MM]  install it (default 03:00)
#   ai-mem-sleep-schedule --uninstall             remove it
#
# Dry run by default -- nothing is scheduled until --install. AI_MEM_LAUNCHAGENTS
# overrides where the plist is written (used by the tests).
ai-mem-sleep-schedule() {
    local action="print" at="03:00"
    while (( $# )); do
        case "$1" in
            --install)   action="install" ;;
            --uninstall) action="uninstall" ;;
            --at)        at="${2:-}"; shift ;;
            *) print -r -- "usage: ai-mem-sleep-schedule [--install|--uninstall] [--at HH:MM]"; return 2 ;;
        esac
        shift
    done
    if [[ ! "$at" =~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' ]]; then
        print -r -- "ai-mem-sleep-schedule: --at wants HH:MM (24-hour), got '$at'"
        return 2
    fi
    local hh="${at%%:*}" mm="${at##*:}"
    local module="$AI_MEM_HOME/ai-mem.zsh"
    # A scheduled shell does not read ~/.zshrc, so carry the vault path in the
    # job. Without it the job scans the default root, not the user's vault.
    local cmd="export AI_MEM_ROOT=${(q)AI_MEM_ROOT}; source ${(q)module}; ai-mem-sleep --apply"
    local label="app.ai-mem.sleep"
    local log="${AI_MEM_ROOT:h}/ai-mem-sleep.log"

    if [[ "$OSTYPE" == darwin* ]]; then
        # macOS can deny a launchd job read access to these folders ("Operation
        # not permitted"). The pass then finds no logs and does nothing.
        case "${AI_MEM_ROOT:A}/" in
            "$HOME"/(Documents|Desktop|Downloads)/*|"$HOME/Library/Mobile Documents/"*)
                print -r -- "warning: $AI_MEM_ROOT is in a folder that macOS protects. A launchd job can be denied read access there, and then the pass does nothing. Check the job log after its first run, or run 'ai-mem-sleep --apply' from an app that has access." ;;
        esac
        local plist="${AI_MEM_LAUNCHAGENTS:-$HOME/Library/LaunchAgents}/${label}.plist"
        local body='<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>'"$label"'</string>
  <key>ProgramArguments</key>
  <array><string>/bin/zsh</string><string>-c</string><string>'"$cmd"'</string></array>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>'"${hh#0}"'</integer><key>Minute</key><integer>'"${mm#0}"'</integer></dict>
  <key>StandardOutPath</key><string>'"$log"'</string>
  <key>StandardErrorPath</key><string>'"$log"'</string>
</dict></plist>'
        case "$action" in
            print)
                print -r -- "would install a launchd agent (daily at $at):"
                print -r -- "  $plist"
                print -r -- "$body"
                print -r -- "--"
                print -r -- "install with: ai-mem-sleep-schedule --install --at $at" ;;
            install)
                mkdir -p "${plist:h}"
                print -r -- "$body" > "$plist" || { print -r -- "could not write $plist"; return 1 }
                if [[ -z "${AI_MEM_SLEEP_NO_LAUNCHCTL-}" ]] && command -v launchctl >/dev/null 2>&1; then
                    launchctl unload "$plist" 2>/dev/null
                    if launchctl load "$plist" 2>/dev/null; then
                        print -r -- "scheduled: $label runs daily at $at"
                    else
                        print -r -- "wrote $plist, but launchctl load failed -- it will load at next login"
                    fi
                else
                    print -r -- "wrote $plist (launchctl not found; loads at next login)"
                fi ;;
            uninstall)
                [[ -z "${AI_MEM_SLEEP_NO_LAUNCHCTL-}" ]] && command -v launchctl >/dev/null 2>&1 && launchctl unload "$plist" 2>/dev/null
                if [[ -f "$plist" ]]; then
                    rm -f "$plist" && print -r -- "removed $label"
                else
                    print -r -- "no schedule at $plist"
                fi ;;
        esac
        return 0
    fi

    # Linux and other: crontab. The comment marker lets --uninstall find its own
    # line without disturbing anything else the user has scheduled.
    local cronline="${mm#0} ${hh#0} * * * /bin/zsh -c '${cmd}' >> ${log} 2>&1  # ${label}"
    case "$action" in
        print)
            print -r -- "would add this crontab line (daily at $at):"
            print -r -- "  $cronline"
            print -r -- "--"
            print -r -- "install with: ai-mem-sleep-schedule --install --at $at" ;;
        install)
            if ! command -v crontab >/dev/null 2>&1; then
                print -r -- "crontab not found -- add this to your scheduler yourself:"
                print -r -- "  $cronline"
                return 1
            fi
            if { crontab -l 2>/dev/null | grep -v "# ${label}\$"; print -r -- "$cronline"; } | crontab -; then
                print -r -- "scheduled: crontab entry $label runs daily at $at"
            else
                print -r -- "crontab update failed"; return 1
            fi ;;
        uninstall)
            if ! command -v crontab >/dev/null 2>&1; then print -r -- "crontab not found"; return 1; fi
            crontab -l 2>/dev/null | grep -v "# ${label}\$" | crontab - && print -r -- "removed $label from crontab" ;;
    esac
}
# Full-text search across the vault. Plain grep -- no new dependency, and at
# vault scale (a personal notes collection, not a codebase) there is no real
# performance reason to reach for anything faster. Always resolves one hop
# out along any [[wikilinks]] on a matched line (see below) -- not a flag,
# because a flag only helps if whoever's calling this remembers it exists,
# and the whole point is not depending on that.
ai-mem-search() {
    __ai_mem_paths
    local term="${1:-}"
    local project="${2:-}"
    if [[ -z "$term" ]]; then
        echo "Usage: ai-mem-search <term> [project]"
        return 1
    fi

    local search_root="$AI_MEM_ROOT"
    if [[ -n "$project" ]]; then
        local owner="$(__ai_mem_repo_owner "$project")"
        project="${owner:-$project}"
        search_root="$(__ai_mem_project_session_dir "$project")"
        if [[ ! -d "$search_root" ]]; then
            print -r -- "ai-mem-search: no session logs for project '$project'"
            return 1
        fi
    fi

    # -i: a case-sensitive default silently returns a confident "no matches"
    # for a term the vault genuinely holds under different casing. Measured on
    # a real vault: `precompact` found 0 case-sensitively and 3 with -i;
    # `Postgres` 56 vs 90. A false empty state is the worst possible answer
    # from a memory tool, because it is indistinguishable from the truth --
    # and the explicit empty-state message below is exactly what makes it
    # look authoritative.
    # -F: the caller is usually an agent passing a free-text term, where a
    # stray . ( | must match literally rather than as a regex metacharacter.
    local raw
    # --exclude-dir=_archive: session logs that ai-mem-sleep has retired are out
    # of the hot search path (their durable content lives on in a lesson). They
    # stay in git and on disk, just not in a default search. .ai-mem holds the
    # recall log (see __ai_mem_log_recall), whose queries must not match.
    raw="$(grep -rniF --exclude-dir=.git --exclude-dir=_archive --exclude-dir=.ai-mem --exclude='_session_template.md' --exclude='_project_template.md' --exclude='_domain_template.md' --exclude='_lesson_template.md' -- "$term" "$search_root" 2>/dev/null)"

    # Exact phrase first, then each word. A multi-word term used to be one
    # literal phrase, so word order decided whether anything came back:
    # measured on a real vault, 'prisma migration' found 11 lines and
    # 'migration prisma' found 0, and 30 three-word queries built from real
    # lessons found their lesson 0 times out of 30. An agent cannot tell that
    # empty result from "never written down", so it solves the problem again.
    # Only a phrase with NO hits is widened, so every query that worked before
    # returns exactly what it returned before.
    local -a words
    if [[ -z "$raw" ]]; then
        words=(${(f)"$(__ai_mem_search_words "$term")"})
        if (( $#words >= 2 )); then
            local -a patterns
            local w
            for w in $words; do patterns+=(-e "$w"); done
            raw="$(grep -rniF --exclude-dir=.git --exclude-dir=_archive --exclude-dir=.ai-mem --exclude='_session_template.md' --exclude='_project_template.md' --exclude='_domain_template.md' --exclude='_lesson_template.md' "${patterns[@]}" "$search_root" 2>/dev/null)"
        else
            words=()
        fi
    fi

    if [[ -z "$raw" ]]; then
        if (( $#words )); then
            print -r -- "no matches for '$term' in $search_root (also tried each word: ${(j:, :)words})"
        else
            print -r -- "no matches for '$term' in $search_root"
        fi
        return 1
    fi

    # Newest-first: for a time-series log the most recent match is usually the
    # relevant one, so a large result set stays usable at a glance even without
    # ranking. Sort key is the YYYY-MM-DD_HH-MM-SS embedded in the filename;
    # lines with no such timestamp (e.g. _Global_Profile.md) sort last.
    #
    # One awk pass, not a shell loop. This used to spawn `grep -oE` AND `head`
    # per matched line, which cost 25s for a common term on a 486-file vault
    # -- while the grep that actually searched it took 0.16s. Measuring grep
    # alone said this command was fast; measuring the command said otherwise.
    # Interval syntax like {4} is avoided so this works on a stock BSD awk.
    # Lessons outrank everything else, then newest-first within each group.
    #
    # Recency alone was wrong for the case that matters most: hitting a blocker
    # you have hit before. Session logs outnumber lessons roughly four to one
    # and are always newer, so they swept the result set -- searching
    # "snapshot" on a real vault returned 25 session logs and none of the
    # THREE lessons that answer it exactly. The durable answer was in the
    # vault and unreachable.
    #
    # Sort key is rank + reinforcement + timestamp. "1" for _lessons/, "0"
    # for everything else, so a lesson with an old date still beats today's
    # chatter. Within the lessons tier, a lesson RECALLED more often ranks
    # above a once-seen one -- long-term potentiation for the vault: a pathway
    # that keeps firing is strengthened. Timestamp breaks ties below that.
    #
    # Reinforcement is the count of dated entries the lesson already carries.
    # ai-lesson appends one every time the same problem is hit again, so the
    # count is already in the data -- no separate counter to keep in sync (a
    # shadowed derived field is its own class of bug), and it is read in ONE
    # grep over the lesson headers, never a per-file scan. Only whole-vault
    # searches consult it; a project-scoped search sees no lessons anyway.
    local strengths=""
    [[ -z "$project" ]] && strengths="$(grep -rc '^## [0-9]' "$AI_MEM_ROOT/_lessons" 2>/dev/null)"

    local sorted
    if (( $#words )); then
        sorted="$(__ai_mem_search_rank_words "$search_root" "${(j: :)words}" "$strengths" "$raw")"
    else
        sorted="$(awk -v root="$search_root/" '
            # First input: <lesson-file-path>:<entry-count>. Build the strength map.
            FNR == NR {
                if (match($0, /:[0-9]+$/)) {
                    str[substr($0, 1, RSTART - 1)] = substr($0, RSTART + 1) + 0
                }
                next
            }
            {
                ts = "0000-00-00_00-00-00"
                if (match($0, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9]/))
                    ts = substr($0, RSTART, RLENGTH)
                rel = $0
                sub(root, "", rel)
                is_lesson = (rel ~ /^_lessons\//)
                rank = is_lesson ? "1" : "0"
                # The file this match came from, to look up its reinforcement count.
                path = $0
                sub(/:[0-9]+:.*$/, "", path)
                strength = is_lesson ? sprintf("%03d", str[path] + 0) : "000"
                print rank "|" strength "|" ts "|" $0
            }' <(print -r -- "$strengths") <(print -r -- "$raw") | sort -r | cut -d'|' -f4-)"
    fi

    # Bound the output. The consumer is normally an agent with a finite
    # context window, and an unbounded dump is actively harmful there in a
    # way it is not for a human who skims: a common term produced ~29k
    # tokens on a real vault, overflowing the host's tool-response cap and
    # getting silently truncated, so the agent could not tell "hidden" from
    # "absent". Near-miss padding is also the most damaging kind of
    # distractor for a model, so fewer, cleaner hits beat more of them.
    # Count goes FIRST -- the reader needs the size of the result set before
    # the result set, not after it.
    local total limit per_file
    total="$(print -r -- "$sorted" | wc -l | tr -d ' ')"
    limit="${AI_MEM_SEARCH_LIMIT:-25}"
    per_file="${AI_MEM_SEARCH_PER_FILE:-1}"

    # Spend the line budget on distinct sources rather than on whichever note
    # happens to be chattiest. Measured on a real vault: 'prisma' matched 82
    # files, but one long session log took 9 of the 40 slots and the output
    # reached only 14 of them. Capping lines per file reaches roughly three
    # times as many notes for the same tokens, which is the number that
    # actually decides whether the answer is in there.
    #
    # Applied after the sort, so the lines kept from each file are its newest.
    # Only engage when the budget actually binds. If every match fits, showing
    # all of them beats withholding lines from a note that had three -- the
    # cap exists to allocate a scarce budget, and nothing is scarce here.
    local spread
    if (( total > limit )); then
        spread="$(print -r -- "$sorted" | awk -v cap="$per_file" '
            { f = $0; sub(/:[0-9]+:.*$/, "", f); if (++seen[f] <= cap) print }')"
    else
        spread="$sorted"
    fi
    local files_shown
    files_shown="$(print -r -- "$spread" | head -n "$limit" | awk '
        { f = $0; sub(/:[0-9]+:.*$/, "", f); seen[f] = 1 } END { print length(seen) }')"

    if (( $#words )); then
        print -r -- "$total match(es) for any of: ${(j: :)words} (no exact match for '$term'; notes matching more of the words rank first)"
    else
        print -r -- "$total match(es) for '$term'"
    fi
    print -r -- "paths below $search_root"
    print -r -- "--"
    # Strip the repeated vault root (a third to a half of all output bytes on
    # a real vault, with zero information lost -- it is printed once above)
    # and clamp very long lines, which are common in prose notes.
    local shown
    shown="$(print -r -- "$spread" | head -n "$limit")"
    print -r -- "$shown" \
        | sed "s|^${search_root}/||" \
        | awk '{ if (length($0) > 200) print substr($0, 1, 200) " [...]"; else print }'
    [[ -z "$project" ]] && __ai_mem_log_recall "$term" "$shown"

    local shown_n
    shown_n="$(print -r -- "$shown" | wc -l | tr -d ' ')"
    if (( total > shown_n )); then
        print -r -- "--"
        # The withheld count stays explicit. "showing 25 of 240" implies it,
        # but the reader has to be able to tell "hidden" from "absent" without
        # doing arithmetic -- that distinction is the whole reason this line
        # exists.
        print -r -- "showing $shown_n of $total ($(( total - shown_n )) hidden), across $files_shown file(s), at most $per_file line(s) each -- for more lines per file raise AI_MEM_SEARCH_PER_FILE, or narrow with: ai-mem-search '$term' <project>"
    fi
    # One hop out: resolve [[wikilinks]] found on matched lines to their
    # target note (currently: project notes only -- the confirmed use case
    # is a _lessons entry linking the project(s) it hit) and show a short
    # excerpt, so a match doesn't leave you to manually chase the link
    # yourself.
    local links link target excerpt
    links="$(print -r -- "$sorted" | grep -oE '\[\[[^]]+\]\]' | sed -E 's/^\[\[|\]\]$//g' | sort -u)"
    [[ -n "$links" ]] || return 0

    print -r -- "--"
    print -r -- "one hop out:"
    while IFS= read -r link; do
        [[ -n "$link" ]] || continue
        target="$AI_MEM_PROJECT_DIR/${link}.md"
        [[ -f "$target" ]] || continue
        excerpt="$(grep -m1 -A1 '^\* \*\*Purpose:\*\*' "$target" 2>/dev/null | tail -1)"
        [[ -n "$excerpt" ]] || excerpt="$(sed -n '/^---$/,/^---$/!p' "$target" | grep -m1 -v '^$')"
        print -r -- "  [[$link]] -> $target"
        [[ -n "$excerpt" ]] && print -r -- "    $excerpt"
    done <<< "$links"
}

# Content words of a search term, lowercased, deduplicated, one per line.
# Edge punctuation is stripped ("found:" -> "found") but inner punctuation
# stays, so "app.module.ts" and "ai-mem-search" remain single words. Filler
# words are dropped: they match nearly every note and would outvote the
# words that carry the question.
__ai_mem_search_words() {
    local -a stop out
    stop=(a an and are as at be but by can do does did for from has have how i
          if in is it its me my no not of on or our so that the their then there
          this to was we were what when where which who why will with you your)
    local w
    for w in ${=1}; do
        w="${(L)w}"
        while [[ -n "$w" && "$w" == [^[:alnum:]]* ]]; do w="${w#?}"; done
        while [[ -n "$w" && "$w" == *[^[:alnum:]] ]]; do w="${w%?}"; done
        [[ -n "$w" ]] || continue
        (( ${stop[(Ie)$w]} )) && continue
        (( ${out[(Ie)$w]} )) && continue
        out+=("$w")
    done
    print -rl -- $out
}

# Rank grep lines that match ANY of the words, for ai-mem-search's widened
# pass. Prints the same <path>:<line>:<text> lines, best first:
#   1. how many of the words the note contains (coverage, per note),
#   2. lessons above everything else (same tier rule as the phrase search),
#   3. the summed rarity (IDF) of the words the note contains, so a note
#      holding one rare word beats one holding a word every note has,
#   4. lesson reinforcement, then recency, then words on the line itself.
# Notes matching fewer than half of the words are dropped, unless no note
# reaches half, so a long question still returns its best partial match.
# Args: <search-root> <space-separated words> <strength lines> <grep lines>.
__ai_mem_search_rank_words() {
    local root="$1" words="$2" strengths="$3" raw="$4"
    local notes
    notes="$(find "$root" -name '*.md' -not -path '*/.git/*' -not -path '*/_archive/*' 2>/dev/null | wc -l | tr -d ' ')"
    awk -v root="$root/" -v words="$words" -v N="$notes" '
        BEGIN { nw = split(words, W, " ") }
        FNR == NR {
            if (match($0, /:[0-9]+$/)) str[substr($0, 1, RSTART - 1)] = substr($0, RSTART + 1) + 0
            next
        }
        {
            if (!match($0, /:[0-9]+:/)) next
            path = substr($0, 1, RSTART - 1)
            text = tolower(substr($0, RSTART + RLENGTH))
            c = 0
            for (i = 1; i <= nw; i++) {
                if (!index(text, W[i])) continue
                c++
                if (!((path, i) in has)) { has[path, i] = 1; df[i]++; cov[path]++ }
            }
            if (!c) next
            n++; L[n] = $0; LP[n] = path; LC[n] = c
        }
        END {
            best = 0
            for (p in cov) if (cov[p] > best) best = cov[p]
            need = int((nw + 1) / 2)
            if (need > best) need = best
            for (i = 1; i <= nw; i++) idf[i] = log(1 + N / (df[i] ? df[i] : 1))
            for (p in cov) {
                s = 0
                for (i = 1; i <= nw; i++) if ((p, i) in has) s += idf[i]
                score[p] = s
            }
            for (k = 1; k <= n; k++) {
                p = LP[k]
                if (cov[p] < need) continue
                rel = p; sub(root, "", rel)
                lesson = (rel ~ /^_lessons\//) ? 1 : 0
                ts = "0000-00-00_00-00-00"
                if (match(p, /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9]/))
                    ts = substr(p, RSTART, RLENGTH)
                printf "%02d|%d|%09.4f|%03d|%s|%02d|%s\n", cov[p], lesson, score[p], lesson ? str[p] + 0 : 0, ts, LC[k], L[k]
            }
        }' <(print -r -- "$strengths") <(print -r -- "$raw") | sort -r | cut -d'|' -f7-
}

# Append one line per lesson that a whole-vault search SHOWED to the caller
# (not every match: a hidden hit was not recalled). ai-mem-recall reads this to
# answer the question the vault could not answer before: when a problem came
# back, had the agent found the lesson for it? Columns, tab-separated:
#   local time (YYYY-MM-DD HH:MM), epoch seconds, active project, slug, query.
# Best-effort: a write failure never fails the search. The file lives in
# .ai-mem/, which search, lint and the graph viewer all skip.
# Args: <query> <shown result lines, absolute paths>.
__ai_mem_log_recall() {
    local query="$1" shown="$2" slugs
    slugs="$(print -r -- "$shown" | awk -v pre="$AI_MEM_ROOT/_lessons/" '
        index($0, pre) == 1 { s = substr($0, length(pre) + 1); sub(/\.md:[0-9]+:.*/, "", s)
                              if (s !~ /\// && !(s in seen)) { seen[s] = 1; print s } }')"
    [[ -n "$slugs" ]] || return 0
    zmodload zsh/datetime 2>/dev/null
    local dir="$AI_MEM_ROOT/.ai-mem" now epoch slug
    now="$(strftime '%Y-%m-%d %H:%M' "$EPOCHSECONDS")"; epoch="$EPOCHSECONDS"
    query="${${query//$'\t'/ }//$'\n'/ }"
    mkdir -p "$dir" 2>/dev/null || return 0
    for slug in ${(f)slugs}; do
        print -r -- "$now"$'\t'"$epoch"$'\t'"${AI_MEM_ACTIVE_PROJECT:-}"$'\t'"$slug"$'\t'"$query"
    done >> "$dir/recall.tsv" 2>/dev/null
    return 0
}

# ai-mem-recall: does the memory get used? Reads the recall log written by
# ai-mem-search and the dated entries in _lessons/, from the first logged
# search onward, and reports:
#   - how many lessons searches surfaced, of how many exist;
#   - each REPEAT entry (a second or later entry in an existing lesson, i.e.
#     the same problem came back): was that lesson shown by a search in the
#     24 hours before the entry was written? "found" means the memory did its
#     job of surfacing the answer. "not found" means the answer was in the
#     vault but the agent never saw it -- a recall miss, the number to drive
#     down. Whether a found lesson then helped cannot be read from files.
# ponytail: a fixed 24h window stands in for "the same session"; a session
# id in both the log and the lesson entry is the upgrade if the window misleads.
ai-mem-recall() {
    __ai_mem_paths
    zmodload zsh/datetime 2>/dev/null
    local log="$AI_MEM_ROOT/.ai-mem/recall.tsv"
    if [[ ! -s "$log" ]]; then
        print -r -- "ai-mem-recall: no searches logged yet. ai-mem-search records each lesson it shows; run this again after some sessions."
        return 0
    fi
    local start
    start="$(head -1 "$log" | cut -f1)"
    # Dated entries since logging began: <slug> <entry index> <YYYY-MM-DD HH:MM>.
    local -a rows
    rows=( ${(f)"$(find "$AI_MEM_ROOT/_lessons" -maxdepth 1 -name '*.md' ! -name '_lesson_template.md' -exec awk -v start="$start" '
        FNR == 1 { n = 0; s = FILENAME; sub(/.*\//, "", s); sub(/\.md$/, "", s) }
        /^## [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]/ {
            n++; t = substr($0, 4, 16); if (t >= start) print s "\t" n "\t" t; next }
        /^## [0-9]/ { n++ }
        ' {} + 2>/dev/null)"} )
    local row t
    local entries=""
    for row in $rows; do
        t="${row##*$'\t'}"
        entries+="$row"$'\t'"$(strftime -r '%Y-%m-%d %H:%M' "$t" 2>/dev/null || print 0)"$'\n'
    done
    local total
    total="$(find "$AI_MEM_ROOT/_lessons" -maxdepth 1 -name '*.md' ! -name '_lesson_template.md' | wc -l | tr -d ' ')"
    awk -F'\t' -v total="$total" -v start="$start" '
        FNR == NR { if ($4 != "") { surfaced[$4] = 1; at[$4, ++k[$4]] = $2; searches[$2 "\t" $5] = 1 } next }
        $1 == "" { next }
        $2 == 1 { new++; next }
        {
            rep++; hit = 0
            # +60: entry times are whole minutes, so a search in the same
            # minute can carry a later epoch than the entry heading.
            for (i = 1; i <= k[$1]; i++) if (at[$1, i] <= $4 + 60 && at[$1, i] >= $4 - 86400) { hit = 1; break }
            if (hit) found++; else { missed++; miss = miss "\n  " $1 " (" $3 ")" }
        }
        END {
            ns = 0; for (s in searches) ns++
            nl = 0; for (s in surfaced) nl++
            print "recall since " start " (first logged search)"
            print "  searches that showed a lesson: " ns "; lessons shown: " nl " of " total
            print "  lesson entries written since: " new + rep " (" new + 0 " new lesson(s), " rep + 0 " repeat(s) of an existing lesson)"
            if (rep) print "  repeats found by a search in the 24h before: " found + 0 " of " rep "; not found (recall misses): " missed + 0
            if (missed) print "recall misses -- the lesson existed but no search showed it:" miss
        }' "$log" <(print -rn -- "$entries")
}
