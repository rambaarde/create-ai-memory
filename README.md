<div align="center">

# create-ai-memory

**The persistent memory layer for AI coding agents. One Markdown vault, every CLI.**

Your agent forgets everything the moment a session ends. create-ai-memory gives Claude
Code, Codex, Gemini, Cursor, and opencode a shared second brain: a plain-Markdown
vault that carries your profile, each project's context, and where you left off
into every new session, on its own.

No daemon. No database. No API key. Just zsh and Markdown you can read.

```sh
npm create ai-memory@latest
```

[![npm](https://img.shields.io/npm/v/create-ai-memory?color=cb3837&label=npm)](https://www.npmjs.com/package/create-ai-memory)
[![ci](https://img.shields.io/github/actions/workflow/status/rambaarde/create-ai-memory/ci.yml?label=ci)](https://github.com/rambaarde/create-ai-memory/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/actions/workflow/status/rambaarde/create-ai-memory/publish.yml?label=release)](https://github.com/rambaarde/create-ai-memory/actions/workflows/publish.yml)
![zsh](https://img.shields.io/badge/shell-zsh-89e051)
![deps](https://img.shields.io/badge/runtime%20deps-0-blue)
![license](https://img.shields.io/badge/license-MIT-blue)
![PRs](https://img.shields.io/badge/PRs-welcome-orange)

<br>

<img src="https://raw.githubusercontent.com/rambaarde/create-ai-memory/main/assets/demo.gif" alt="Installing create-ai-memory with npm create ai-memory@latest" width="820">

</div>

---

## The problem

Every AI coding session starts from zero. The moment a thread ends, the agent
forgets what was built, why each choice was made, and where you left off.

You pay it again on the next run: re-explaining the stack, re-litigating
settled decisions, losing "where I was". Switching agents makes it worse —
each CLI is its own island, so what Claude learned never reaches Codex.

## How it works

Keep the memory outside the chat, in plain Markdown on disk, and inject it
into whichever agent you launch. A thread is disposable; the vault is
permanent. Because it is just files, the same vault opens in
[Obsidian](https://obsidian.md) with graph view and backlinks — though
nothing here requires it.

Three layers, each injected at the right scope:

| Layer | Lives in | Injected | Holds |
|---|---|---|---|
| **Global** | `_Global_Profile.md`, `_Standards.md` | every session | your rules, commit policy |
| **About me** | `_about_me/*.md` | every session: hard "no"s in full, the rest as an index | non-negotiables, wants, interests, values, expertise |
| **Project** | `_projects/<repo>.md` | sessions in that repo | purpose, architecture, constraints, decisions |
| **Domain** | `_projects/<repo>-domain.md` (optional) | sessions in that repo, as a path | who uses it, their words, the business rules |
| **Session** | `_session_logs/<repo>/<timestamp>.md` | next session as carryover | what changed, blockers, next steps |

The prior session's outcome is **inlined into the opening prompt**, not left
as a path the agent is told to go read. One environment variable,
`AI_MEM_ROOT`, points at the vault, so the whole system moves between
machines by pointing at the same folder.

## The full loop

Agents read the vault through `ai-mem.zsh` at launch and write to it through a Stop
hook at close. You read the same files in Obsidian, or through `ai-mem-search` and
`ai-mem-lint`. Overnight, `ai-mem-sleep` tidies the same folder. Neither side gets a
privileged interface — it's the same folder either way.

```mermaid
sequenceDiagram
    autonumber
    actor You
    participant Shell as claude-start
    participant Agent as Claude Code
    participant Vault as _Ai_Memory
    participant Sleep as ai-mem-sleep
    participant Backup as git backup (optional)

    You->>Shell: claude-start
    Shell->>Vault: read _Global_Profile.md + _Standards.md
    Vault-->>Shell: full text
    Shell->>Vault: read prior session's Session Outcome
    Vault-->>Shell: Summary / Decisions / Blockers / Next
    Shell->>Vault: create session log (project + previous wikilinks)
    Shell->>Agent: launch, all of it as the first message
    Note over You,Agent: the session's work happens here
    You->>Agent: ai-note "..." (optional, mid-session)
    Agent->>Vault: append to Live Notes
    Note over Agent: session ends -- Stop hook fires
    Agent->>Vault: rewrite Auto Session Log (branch, commits, changes)
    Agent->>Backup: commit + push, if the vault is git-backed
    Note over Vault: nothing overwritten -- a fresh file every session
    Note over Sleep: overnight, unattended -- installed by ai-mem-sleep-schedule
    Sleep->>Vault: archive unfilled logs after a day, logs older than 90d (newest 5 filled kept)
    Sleep->>Vault: lint links, rank links to unwritten notes, flag consolidation candidates
    Sleep->>Backup: commit + push the archive move, if the vault is git-backed
    Note over Vault,Sleep: _lessons/ are never archived and never pruned
    You->>Shell: claude-start (next time)
    Shell->>Vault: read prior session again
    Note over Shell,Vault: now includes what just happened
```

Everything through step 10 touches only files on your machine. Step 11 and
step 14 are the only network calls in the whole loop, and both only exist if
you set up a git-backed vault yourself; skip that and everything stays local,
always. The overnight pass (steps 12-14) is the pruning half of the loop --
what decays, what is consolidated, and what is never touched is set out in
[Memory hygiene](#memory-hygiene).

## See a full session

```console
$ cd ~/code/checkout-api
$ claude-start
  Use terse output this session? [y/N] n

  # Claude launches pre-loaded with:
  #   • your profile + coding standards + commit policy   (global)
  #   • checkout-api: purpose, architecture, decisions    (project)
  #   • "Next: wire the refund webhook"                   (last session's carryover)

… you build the refund webhook, make a few commits …

$ ai-note "refund webhook live; still need idempotency keys"   # jot mid-session

# On exit, a hook stamps the session log with the branch, the commits you made,
# and anything uncommitted. Tomorrow's claude-start picks up exactly there.
```

No copy-pasting context. No re-explaining the stack. No "where were we."

## Quickstart

```sh
npm create ai-memory@latest     # copies the tool in and runs the setup, no git clone
exec zsh
```

Then, from inside any git repo:

```sh
claude-start                    # or codex-start / agy-start / cursor-start / opencode-start
```

The agent opens already knowing your standards, this project, and where you left
off last time.

## Table of contents

<table>
<tr>
<td valign="top" width="33%">

**Overview**

- [The problem](#the-problem)
- [How it works](#how-it-works)
- [See a full session](#see-a-full-session)
- [What you get](#what-you-get)

**Getting started**

- [Quickstart](#quickstart)
- [Benchmarks](#benchmarks)
- [Install](#install)
- [Commands](#commands)
- [How search works](#how-search-works)
- [What it costs](#what-it-costs-and-what-it-cannot-do)
- [Memory hygiene](#memory-hygiene)

</td>
<td valign="top" width="33%">

**Reference**

- [Session skills](#session-skills-optional)
- [Your vault](#your-vault)
- [Open Knowledge Format](#open-knowledge-format)
- [Add another agent](#add-another-agent)
- [Integrations](#integrations)
- [Graph view](#graph-view)
- [GUI clients (MCP)](#gui-clients-mcp)
- [Configuration](#configuration)

</td>
<td valign="top" width="33%">

**Project**

- [Why not just CLAUDE.md?](#why-not-just-claudemd)
- [Troubleshooting](#troubleshooting)
- [Why plain files](#why-plain-files)
- [Tests](#tests)
- [FAQ](#faq)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [License](#license)

</td>
</tr>
</table>

## What you get

| | |
|---|---|
| **Cross-agent memory** | One vault serves Claude Code, Codex, Gemini, Cursor, and opencode — and GUI clients like Claude Desktop through an MCP server. Context earned in one reaches the next. |
| **Automatic carryover** | A Stop hook writes the branch, the commits you made, and uncommitted changes into the session log, so tomorrow's run resumes where today's ended. |
| **Per-project context** | Each git repo gets its own note for purpose, architecture, and decisions, injected only for that project. |
| **Your rules, everywhere** | A global profile and standards note ride along in every session, on every project. |
| **Session skills you define** | Register your own y/n launch options (terse output, design review, minimal-code). create-ai-memory ships none; they are yours. |
| **Open agent model** | Adapters are three lines. Add opencode, aider, or anything with a CLI without touching the core. |
| **Obsidian-native** | The vault is plain Markdown, so it opens as an Obsidian second brain with graph view and backlinks, or as plain files with grep. |
| **Guardrails built in** | Every write is checked to stay inside the vault, and a commit hook refuses commits made without the vault context loaded. |
| **Zero runtime deps** | No daemon, no database, no API key, no server. It runs in your shell. |

## Benchmarks

Measured on a real 495-note vault (4.9 MB of Markdown), macOS, warm cache.
Every number below is reproducible with the command beside it.

**Tokens** — what the agent pays, every session

| | before | after | |
|---|---|---|---|
| Launch prompt | 7,207 | **4,046** | −44%, mirrored notes injected once ([why](#mirrored-notes-are-not-injected-twice)); measured with an 8,000-character note cap, which is now off by default ([why](#your-notes-arrive-whole)) |
| Search result, common term | 10,234 | **1,752** | −83%, bounded output ([why](#how-search-works)) |
| Lesson index, 96 lessons | — | **+829** | ~8 tokens per lesson, names only ([why](#lessons-are-indexed-not-injected)) |

```sh
# launch prompt
ai-context | wc -c            # chars; divide by ~4 for tokens
# search output, bounded vs not
ai-mem-search postgres | wc -c
AI_MEM_SEARCH_LIMIT=999999 ai-mem-search postgres | wc -c
```

**Speed**

| | |
|---|---|
| Search, common term, 501-note vault | **0.07 s** |
| Search at 2,000 / 10,000 notes | 1.3 s / 7.2 s — linear, see [limits](#what-it-costs-and-what-it-cannot-do) |
| Shell startup cost of the module | **< 0.01 s** |
| Recency sort, v0.11.0 regression fix | 25.4 s → **0.54 s** (47×) |

```sh
time ai-mem-search postgres >/dev/null
time zsh -c 'source shell/ai-mem.zsh'
```

The 47× is worth stating plainly because it was self-inflicted. The sort
spawned two subprocesses per matched line -- about 18,000 processes for one
query -- while the `grep` underneath it took 0.16 s. Benchmarking `grep`
alone said the command was fast; benchmarking the command said otherwise.
A regression guard now bounds it, with the bound set by measuring both
implementations rather than guessing.

**Footprint**

| | |
|---|---|
| Runtime dependencies | **0** |
| Package | **35 kB** (99.7 kB unpacked, 19 files) |
| Index, daemon, database, embeddings | **none** — a note is searchable the moment it is written |
| Tests | **305**, no network, no framework |

```sh
npm pack --dry-run && zsh tests/run.sh
```

## Install

Pick whichever fits how you manage your shell. All paths end at the same place.

**npm** (no git clone; the tool is bundled in the package):

```sh
npm create ai-memory@latest         # into ~/ai-memory, then runs the setup
npx create-ai-memory ~/code/ai-memory   # or a directory you choose
```

Package: [npmjs.com/package/create-ai-memory](https://www.npmjs.com/package/create-ai-memory)

**zsh plugin manager:**

```zsh
# zinit
zinit light rambaarde/create-ai-memory

# antidote (in your plugins file)
rambaarde/create-ai-memory

# oh-my-zsh: clone into custom/plugins, then add create-ai-memory to plugins=(...)
```

Plugin-manager installs only source the module. That is fine: the vault
auto-scaffolds from the shipped templates on first use, so `install.sh` is
optional. Set `AI_MEM_ROOT` in `~/.zshrc` first if you do not want the default
`~/.ai-memory/_Ai_Memory`.

> **zsh only.** The module uses `print -r`, `${(s:|:)}`, and associative arrays. A bash
> port is welcome as a PR; see [Roadmap](#roadmap).

## Commands

| Command | What it does |
|---|---|
| `claude-start` · `codex-start` · `agy-start` · `gemini-start` · `cursor-start` · `opencode-start` · `omp-start` | Launch a harness with full vault context and the session-skill picker |
| `ai-start [project]` | Prepare the session (project note and fresh log) without launching an agent |
| `ai-context [project]` | Print the vault context block for the current repo, and arm the git commit guard |
| `ai-note <text>` | Append a timestamped note to today's session log while you work |
| `ai-lesson <topic-slug> <problem> <solution>` | Append a dated Problem/Solution entry to a cross-project `_lessons/<topic-slug>.md` -- decisions, mistakes, solutions worth recalling outside the current project |
| `ai-about-me [--review] [harness]` | Fill `_about_me/` by interview. The agent asks one question at a time, asks about real past events before hypotheticals, asks "why does that matter?" to find the reason behind each rule, and writes a note only after you approve its draft. `--review` proposes rules found in 2 or more of your lessons and session logs; you accept, change or reject each one. The harness defaults to the first in `AI_MEM_HARNESSES`. When `_about_me/` holds only placeholders, the next launch tells you once, on stderr, never the agent |
| `ai-mem-ingest --source-id <id> --title <t> --date <ISO> [...]` | File a distilled external artifact -- a meeting, a recorded call, a video, a voice note -- as one note in `_transcripts/`. Writes the summary, decisions, action items, attendee `[[wikilinks]]` and a link to the source; it never embeds the raw transcript body, because a full transcript is bulk the agent pays for and rarely needs. Re-ingesting the same `--source-id` updates that one note instead of filing a second copy. `ai-mem-search` covers `_transcripts/` with no extra path |
| `ai-mem-lint [--fix]` | Check the vault's links: orphaned session logs, dangling `previous` links (a link to a log in the project's `_archive/` resolves, as it does in Obsidian), unreferenced project notes, and notes missing the `type:` field. Links to notes not written yet (`[[Name]]` with no `Name.md`) are **not** errors -- Obsidian creates the note when the link is clicked -- so they get one ranked line instead: `most linked: [[checkout-api]] 17, ...`. A target many notes link to is a missing note worth writing. `[[...]]` in code and `{{placeholders}}` are ignored. `--fix` backfills `type:` into session logs written before the field existed |
| `ai-mem-recall` | Does the memory get used? Every whole-vault `ai-mem-search` appends the lessons it showed (time, project, slug, query) to `.ai-mem/recall.tsv` in the vault. `ai-mem-recall` reads that log and the dated entries in `_lessons/`: how many lessons searches showed, and for each **repeat** entry (the same problem came back) whether a search showed that lesson in the 24 hours before. A repeat no search showed is a **recall miss**: the answer was in the vault and the agent never saw it. The log holds your search queries and is backed up with the vault |
| `ai-mem-search <term> [project]` | Case-insensitive literal search across the vault (or one project's logs). Lessons rank first, and within them by *reinforcement* -- a lesson recalled more often (more dated entries) ranks above a once-seen one -- then by date; archived logs (see `ai-mem-sleep`) are skipped. Paths print relative to a root stated once in the header. Output is capped (`AI_MEM_SEARCH_LIMIT`, default 25) with an explicit `N hidden` notice, because the usual caller is an agent with a finite context window. Also resolves any `[[wikilink]]` on a matched line to its project note -- one hop out along the graph, always on, not a flag to remember |
| `ai-mem-sleep [--apply]` | The vault's "bedtime" pass: archive stale session logs, flag consolidation candidates, and lint, in one run. Session logs older than `AI_MEM_SLEEP_DAYS` (default 90) move out of the hot search path -- always keeping the newest `AI_MEM_SLEEP_KEEP` (default 5) filled logs per project -- while `_lessons/` are never touched, because durable failure->fix knowledge is exactly what must survive. An **unfilled** log -- the template with nothing written, plus at most an Auto Session Log that saw no commits and a clean tree -- is archived once it is dated before yesterday, and never takes a KEEP slot: most sessions close without a note, and counting them pushed every real log out of the hot set. Dry-run by default; `--apply` moves logs into each project's `_archive/` (reversible via git) and backs up |
| `ai-mem-sleep-schedule [--install\|--uninstall] [--at HH:MM]` | Run the bedtime pass on its own, nightly (default 03:00). macOS installs a launchd agent; other platforms a crontab entry. The scheduled job sets `AI_MEM_ROOT` and sources the module first, since a cron/launchd shell does not read `~/.zshrc`. On macOS, a vault in `~/Documents`, `~/Desktop`, `~/Downloads` or iCloud Drive gets a warning: macOS can deny a launchd job read access there, and the pass then does nothing. Check the job log after its first run. Dry-run by default -- prints exactly what it would install; `--install` schedules it, `--uninstall` removes it |
| `ai-mem-serve [port] [--no-open]` | Open the vault as a browsable graph on `127.0.0.1`. Agents run this for you when you ask to see your memory (see [Graph view](#graph-view)) |
| `ai-mem-vault-backup` | Commit and push the vault if it's git-backed. `ai-note`/`ai-lesson` already call this; use it directly after editing a session log or project note by hand |

`codex-note` and `codex-lesson` are aliases of `ai-note` and `ai-lesson`, for
muscle memory inside a Codex session; they behave identically.

Project is auto-resolved from the current git repo; pass a name to override.

## How search works

Reads your notes directly, every time. No index, no daemon, no embeddings —
nothing to rebuild and nothing that can go stale. A note is findable the
second you write it.

```mermaid
flowchart TD
    A(["You look for a word"]) --> B{"Did you name<br/>a project?"}
    B -->|"no"| C["Look through every note<br/>outside _archive/"]
    B -->|"yes"| D["Look only inside<br/>that project"]
    C --> E["Read them all.<br/>Capitals don't matter.<br/>Punctuation means itself."]
    D --> E
    E -->|"found nothing"| F["<b>Says so, plainly.</b><br/>Never a blank screen you<br/>could mistake for 'none exist'"]
    E -->|"found something"| G["Newest first"]
    G --> H["Show a few from each note<br/>and say how many more there are"]
    H --> I["Follow any linked note one step,<br/>with a one-line summary of it"]
    I --> J(["What you read"])

    classDef ask fill:#0d9488,stroke:#0f766e,color:#fff
    classDef care fill:#b45309,stroke:#92400e,color:#fff
    classDef done fill:#1e3a8a,stroke:#1e40af,color:#fff
    class A ask
    class F care
    class J done
```

The shaded boxes are the two that matter: an empty result that **says** it is
empty, and an output short enough to read to the end.

```console
$ ai-mem-search prisma
240 match(es) for 'prisma'
paths below /Users/you/_Ai_Memory
--
_session_logs/checkout-api/checkout-api-2026-08-31_00-00-00.md:56:  - **A green deploy log is not evidence a migration ran.** Verify against `_prisma_migrations`.
...
--
showing 25 of 240 (215 hidden), across 25 file(s), at most 1 line(s) each -- for more lines per file raise AI_MEM_SEARCH_PER_FILE, or narrow with: ai-mem-search 'prisma' <project>
```

Under the hood it is one `grep -rniF`, a sort, and a cap. Each choice exists
because the alternative gave a wrong answer on a real vault:

| choice | why |
|---|---|
| **Case-insensitive** | A false empty is the worst answer a memory tool can give. `precompact` found 0 case-sensitively and 3 with `-i`; `Postgres` 56 vs 90. |
| **Literal, not regex** | The caller is usually an agent passing free text, where a stray `.` or `(` must match itself. |
| **Lessons first, then newest** | Session logs outnumber lessons ~4:1 and are always newer, so recency alone buried them — searching `snapshot` returned 25 logs and none of the 3 lessons answering it. A lesson now outranks newer chatter. |
| **Bounded output** | Unbounded, a common term ran ~29k tokens and was silently truncated by the host — leaving the agent unable to tell *hidden* from *absent*. |
| **One line per file** | Until the budget binds. Spends it on distinct notes rather than the chattiest one. |
| **Compact lines** | Vault root printed once and stripped from every path; lines over 200 chars clamped. |
| **One hop out** | Any `[[wikilink]]` on a hit resolves to its project note with a one-line excerpt, so a lesson tells you where it happened without a second search. |

### What it costs, and what it cannot do

Measured, not estimated. Reproduce with `ai-mem-search <term>`.

**Matching is substring, case-insensitive, literal** — not word matching, not
stemming, not fuzzy:

| query | matches | |
|---|---|---|
| `git` | 765 | substring — also hits `github` |
| `github` | 255 | a subset of the above |
| `Postgres` / `POSTGRES` / `postgre` | 93 each | case ignored, prefix matches |
| `.env` | 131 | the dot is literal |
| `env` | 307 | more — `.env` is narrower |
| `postgress` *(typo)* | **0** | **no fuzzy matching** |

That last row is the limit: a misspelling finds nothing.

**Search a few distinctive words.** The exact phrase is tried first. If it
has no hits, each word is tried on its own, and notes that hold more of the
words rank first, so word order does not decide the result: on a real vault
`migration prisma` found **nothing** as a phrase, and now returns the Prisma
migration lessons first. Filler words (`the`, `how`, `not`…) are ignored. A
bare tool name like `sed` alone returns over 2,000 lines, so add a word from
the symptom.

**Token cost is bounded and flat:**

| matches | tokens |
|---|---|
| 0 | ~23 |
| 240 | ~1,224 |
| 10,198 | ~1,270 |

Forty times the matches for the same cost.

**Speed is linear in vault size**, dominated by how many lines match:

| vault | rare term | common term |
|---|---|---|
| 501 notes *(real)* | — | **0.07 s** |
| 2,000 *(synthetic)* | 0.35 s | 1.29 s |
| 10,000 | 1.74 s | 7.20 s |

Comfortable to a few thousand notes — years of daily logs. Past ~10k, scope
it: `ai-mem-search <term> <project>`. If that is not enough, this is the wrong
tool and you want a real index.

### Is it used while you code, or only at launch?

**Pushed once at launch** (~4,300 tokens): your profile, standards, the
project note's path, a digest of the last session, and the lesson topics.
The last session is the newest log with content. A log that is still the
unfilled template (a session opened and closed without notes) is skipped.

**Pulled on demand after that.** Nothing re-injects. The agent reaches the
vault mid-session only by running `ai-mem-search` itself — which the launch
prompt tells it to do before solving anything, and again whenever it hits a
blocker.

So: a reference library the agent is told to consult, not a memory it thinks
with. Two consequences — launch a bare `claude` instead of `claude-start` and
you get **no vault context at all**, and whether it helps mid-build depends on
the agent actually searching.

### Mirrored notes are not injected twice

`_Standards.md` ships declaring `mirror_of: _Global_Profile.md`. The launch
prompt reads both, so injecting both in full restates text the model just
read.

When a note declares `mirror_of:`, only the differing lines are injected,
under a marker naming what was elided. On a real vault, 72 of the mirror's 80
unique lines were verbatim duplicates: **launch prompt 7,200 → 4,300 tokens,
nothing lost.**

Matching is exact and line-by-line, so anything reworded survives. It fails
**open** — no frontmatter, a missing source, or an empty diff all inject the
note in full. Injecting twice costs tokens; dropping a note costs the agent
context it was promised.

### About me: hard "no"s in full, the rest on demand

`_about_me/` holds the human side of the profile as several small notes, not
one file. One file grows until the note cap cuts it off, like a long profile.
Each note sets `inject:` in its frontmatter:

| `inject:` | What reaches the prompt | Use it for |
|---|---|---|
| `always` | the body, at the **top** of the prompt | non-negotiables |
| anything else | one index line: the file name and its `read_when:` trigger | wants, interests, values, expertise, modes |

Hard "no"s are never behind a link: an agent that must open a file to see a
rule often does not open it. The other notes cost one line each, however long
they grow, and the `read_when:` trigger tells the agent when to open them.

Blockquotes and `[bracketed]` placeholder bullets are notes to you and are
never injected. A note that holds only those is not listed. A note whose name
starts with `_` is skipped. Write these notes yourself, or run `ai-about-me`
to fill them by interview. An agent may propose a change, but a profile the
agent edits is no longer your own view of yourself.

### Your notes arrive whole

The launch prompt is paid **every session, in every project**, so anything
that can grow without limit is a cost that compounds silently.

| what reaches the prompt | bound |
|---|---|
| Profile and standards | whole; optional cap with `AI_MEM_NOTE_MAX_CHARS` |
| `_about_me/` | `inject: always` notes whole; optional cap with `AI_MEM_ABOUT_ME_MAX_CHARS`; every other note one index line |
| Previous session outcome | 4 fields, 500 chars each |
| Lesson index | every slug, names only; optional cap with `AI_MEM_LESSON_INDEX_LIMIT` |
| Project note | **a path, not its contents** |
| Domain note | one line with its path, only when the project has one |
| `ai-mem-search` output | flat: 765 matches cost the same as 240 |

The profile and standards are the exception, because they are rules you wrote
to be followed. They used to be cut at 8,000 characters, which dropped half of
a 16,000-character profile, and nobody noticed for months.

What keeps a long profile cheap is the order of the prompt. Text that is the
same in every session comes first, and the project, prior session and session
log come last. Providers that cache prompts charge much less for a beginning
they have seen recently. `omp-start` goes one step further and sends the shared
text as an always-on OMP rule, which is the part OMP reuses between sessions.

If you do set a cap, a cut note is reported in the terminal, and the prompt
states the real total and where to read the rest:

```text
[truncated at 8000 of 12405 chars -- tell the user this note was cut, and read the rest with: cat "…/_Global_Profile.md"]
```

That line matters more than the saving. A truncated note the agent cannot
distinguish from a complete one is worse than a long one: it would answer
from half a profile believing it had all of it. The cut also lands on a line
boundary, because Markdown severed mid-line can leave half a heading or an
unterminated code fence, which reads as content rather than as damage.

### Who uses it: domain notes

An agent can read your code. It cannot read who opens the app, what they call
things, or which rule the client agreed to on a call. Put that in one note per
project:

```bash
cd "$AI_MEM_ROOT/_projects"
cp _domain_template.md checkout-api-domain.md
```

Once the file exists, every session in that repo is told where it is and to
read it before it touches a screen, a message or a business rule. Projects
without one see no change.

The template has five parts: who uses it, words, rules, how the work flows,
and what is not known yet. It also carries the four questions of a
[cognitive walkthrough](https://www.nngroup.com/articles/cognitive-walkthroughs),
a method for finding what stops a first-time user. Ask your agent: *"Do this
task as Ana and tell me where she gets stuck."*

Two limits, so you can trust it the right amount:

- **Keep it to what the code cannot show.** General repository overviews did
  not help agents finish tasks, and raised cost by over 20%
  ([study](https://arxiv.org/abs/2602.11988)).
- **A persona finds problems to check, not proof.** In a study of
  [27 datasets](https://arxiv.org/abs/2612.39256), personas helped models catch
  more real problems, and also raised more false alarms. A real user decides.

### One project, several repos

A project is named after its repo folder. When a product has more than one
repo, list them in the project note, and they all share it:

```yaml
---
type: ai-project-context
project_name: checkout
repos: [checkout-api, checkout-web]
---
```

A session started in `checkout-web`, or in any git worktree of it, now gets
`checkout`'s project note, domain note, last session and session log. A repo
that no note lists is still its own project. If you use the
[commit guard](#git-commit-guard), copy `commit-msg` into those repos again.

### Lessons are indexed, not injected

`_lessons/` entries are the only notes true across projects, and the hardest
to find — searching for one means guessing a term for knowledge you don't
know you have. So the launch prompt lists **every lesson slug and no bodies**:

```text
- Lessons already recorded (96), listed by topic slug only. If one looks
  relevant, read it with `ai-mem-search <slug>` before solving again.
  prisma-connection-pool-exhaustion, decimal-money-precision-js, ...
```

A slug is the lesson compressed: `prisma-connection-pool-exhaustion` tells
you whether to open it without opening it. ~8-10 tokens each, so the index
grows slowly: 96 lessons cost ~830, and a vault grown to 182 lessons costs
~1,740 (`ai-context | grep -A3 'Lessons already recorded' | wc -c`, chars divided
by ~4).

Every lesson is listed, by name, so editing one does not change the list. Set
`AI_MEM_LESSON_INDEX_LIMIT` to list only the newest ones: in a very large vault
most titles are irrelevant to any given session.

Returns non-zero on no matches, a missing term, or an unknown project, so
it composes in a script.

## Memory hygiene

A second brain that only grows, rots. Old session logs bury the recent ones,
near-duplicate lessons pile up, and a dead `[[link]]` points at a note that is
no longer there. Search then spends more tokens to return worse results.

create-ai-memory keeps the vault healthy with the two-sided strategy a brain
uses: it strengthens what gets used and lets the rest fade, but it never throws
away what was hard to learn.

| move | what it does | command |
|---|---|---|
| **Strengthen** | A lesson recalled again ranks higher, not just newer -- long-term potentiation for the vault. | `ai-mem-search` ranking |
| **Consolidate** | Many session logs about one thing distil into a single durable lesson. | `ai-lesson` |
| **Decay** | Old session logs move out of the hot search path into `_archive/`, still on disk and in git. Unfilled logs go after a day. | `ai-mem-sleep` |
| **Prune (detect)** | Links to notes not written yet are ranked by how many notes link to them, never auto-removed. | `ai-mem-lint` |
| **Schedule** | Run the whole pass nightly on its own. | `ai-mem-sleep-schedule` |

**One rule is inviolable: a lesson is never pruned.** The failure-to-fix records
in `_lessons/` are the durable knowledge -- the answer you may need once every
six months when an old blocker returns -- and pruning by disuse would delete
exactly those. Only the ephemeral layer (session logs) decays, and even it is
archived, not deleted. Reinforcement acts on lessons; decay acts on logs; the
two never cross.

### Where the model comes from

The design is modeled on how a brain manages memory. It is a design analogy,
not a claim to reproduce the biology. Two ideas guided it:

- **Synaptic pruning and homeostasis.** An infant brain overproduces neural
  connections, then removes the weak or unused ones from experience -- "use it
  or lose it" -- which is what keeps it efficient. A vault that only appends is
  the brain that never prunes.
- **Long-term potentiation (LTP).** A pathway that fires repeatedly is
  strengthened. That is the half a naive "drop the old" policy forgets, and the
  half `ai-mem-search`'s reinforcement adds.

Framing these as one scheduled maintenance pass -- consolidation, decay,
garbage collection, and graph pruning, run while the agent "sleeps" -- follows
Andrew Orobator, ["Your Agent Needs a Bedtime"][bedtime], and the wider NeuroAI
work that applies synaptic pruning to artificial networks. Its rule that error
recoveries are never pruned is the same rule stated above.

[bedtime]: https://medium.com/@andreworobator/your-agent-needs-a-bedtime-cc594be3f993

## Session skills (optional)

You define your own per-session skills; create-ai-memory ships none. At launch it asks
y/n for each skill you registered, then injects the chosen instruction blocks into
the agent (and for Cursor, writes them as a managed always-apply rule). Register
nothing and every session is plain.

Add skills in `~/.zshrc` before sourcing the module. Each entry maps a `key` to
`prompt::instruction block`, and `AI_MEM_SKILL_ORDER` sets the ask order:

```zsh
typeset -gA AI_MEM_SKILLS
AI_MEM_SKILLS[terse]='Use terse output this session?::Respond tersely; drop filler and hedging.'
AI_MEM_SKILLS[design]='Use strict UI design discipline?::Apply careful frontend/UI design review to any design work.'
AI_MEM_SKILL_ORDER=(terse design)

source "$HOME/ai-memory/shell/ai-mem.zsh"
```

The injected block applies for the whole run, so a session's chosen skills persist
as instructions across every change the agent makes.

### Recommended skills to wire in

These are the session skills worth having on the picker. Each maps to a working
Claude Code skill; if you have the skill installed, the block below tells the agent
to use it, and the behavior still applies to agents that do not have the skill
because the instruction is inlined. Drop them into `AI_MEM_SKILLS` and reorder to
taste.

```zsh
typeset -gA AI_MEM_SKILLS

# caveman: terse, no-filler output
AI_MEM_SKILLS[caveman]='Terse output (caveman) this session?::Respond terse like a smart caveman. Keep technical substance exact; drop filler, pleasantries, and hedging.'

# ponytail: the laziest solution that actually works (stdlib > deps, one line > fifty)
AI_MEM_SKILLS[ponytail]='Minimal-code (ponytail) this session?::Use the ponytail approach. Prefer the standard library before new code, native platform features before dependencies, and one line before fifty. Question whether the task needs to exist at all (YAGNI).'

# hallmark: anti-AI-slop UI and frontend design
AI_MEM_SKILLS[hallmark]='Strict UI design (hallmark) this session?::Use the hallmark approach for any frontend, UI, or design work. Avoid generic AI-slop layouts; make type, spacing, color, and hierarchy intentional.'

AI_MEM_SKILL_ORDER=(caveman ponytail hallmark)

source "$HOME/ai-memory/shell/ai-mem.zsh"
```

| Skill | What it does | Reach for it when | Source |
|---|---|---|---|
| **caveman** | Strips output to terse, no-filler answers | You want signal over prose | [caveman.so](https://caveman.so/) |
| **ponytail** | Pushes the smallest change that works; stdlib and native features over dependencies | Building features or reviewing for over-engineering | [DietrichGebert/ponytail](https://github.com/DietrichGebert/ponytail) |
| **hallmark** | Anti-AI-slop design discipline for UI and frontend work | Any visual or frontend task | [usehallmark.com](https://www.usehallmark.com/) |

Skills are per session and independent, so you can turn on `ponytail` for a
refactor and add `hallmark` only when you touch the UI. These are separate,
installable Claude Code skills; the blocks above inline their behavior so a
session still benefits even on an agent that does not have the skill installed.

## Your vault

The vault is a folder of Markdown. Point `AI_MEM_ROOT` at a new directory or at an
existing Obsidian vault; either way you get graph view, backlinks, and full-text
search over your own AI memory, plus plain `grep` when you want it.

```
$AI_MEM_ROOT/
  _Global_Profile.md          your cross-project rules      (injected every session)
  _Standards.md               extra shared standards        (injected every session)
  _about_me/
    non-negotiables.md         hard "no"s                    (injected every session)
    wants.md, interests.md,    who you are                   (one index line each;
    values.md, expertise.md,                                  read on demand)
    modes.md
  _projects/
    _project_template.md       scaffold for new project notes
    <repo>.md                  per-project durable context
    _domain_template.md        scaffold for domain notes
    <repo>-domain.md           users, words and business rules (optional)
  _session_logs/
    _session_template.md       scaffold for new session logs
    <repo>/
      <repo>-<timestamp>.md    one file per session
  _lessons/
    _lesson_template.md       scaffold for new lesson topics
    <topic-slug>.md            cross-project decisions/mistakes, filed by ai-lesson
  _transcripts/
    <source-id>.md             distilled meetings, calls, videos and voice notes,
                               filed by ai-mem-ingest
```

Notes are created from templates on first use and never overwritten. Edit
`_Global_Profile.md`, `_Standards.md` and the notes in `_about_me/` to make them
yours; the shipped versions are sanitized placeholders. `_about_me/` is seeded
only when the folder does not exist, so a note you delete stays deleted.

## Open Knowledge Format

[OKF](https://github.com/GoogleCloudPlatform/open-knowledge-format) is
Google's vendor-neutral spec for portable, agent-readable knowledge. A bundle
is just a directory tree of markdown files — shippable as a repo, tarball or
zip, readable by any agent, Obsidian, MkDocs or graph viewer without a
translation layer.

Your vault is one, by convergence rather than adoption. The
[spec](https://github.com/GoogleCloudPlatform/knowledge-catalog/blob/main/okf/SPEC.md)
requires no file at the bundle root and exactly one frontmatter key:
*"`type` is the only always-required key."*

| OKF | Here |
|---|---|
| Markdown in a directory hierarchy | ✅ |
| YAML frontmatter | ✅ every note |
| **`type` — the only required key** | ✅ `ai-project-context`, `ai-lesson`, `ai-session-log`, … |
| Recommended `title` / `description` / `tags` | ⚠️ partial |
| Cross-links as markdown links | ⚠️ `[[wikilink]]` instead |
| `index.md` / `log.md` | optional in the spec; not generated |
| No SDK, no account, git-versionable | ✅ |

One real deviation: **links stay Obsidian-style**, because the graph view and
backlinks are much of why anyone keeps a vault. No `index.md` is generated —
`grep` never reads one and a materialized index goes stale on rename.

Session logs predate the `type` field, so a vault in use holds notes without
it:

```console
$ ai-mem-lint --fix
backfilled `type: ai-session-log` into 350 session log(s)
```

Edits in place, preserves frontmatter and body, idempotent.

## Add another harness

Launchers are configurable. Each harness is one small adapter, and the
`<name>-start` function is generated for you. `claude`, `codex`, `agy`,
`gemini`, `cursor`, `opencode`, and `omp` ship built in.

`agy` is the [Antigravity CLI](https://antigravity.google), which in practice
has replaced the Gemini CLI. Both adapters ship: `gemini-start` still works
for anyone using it, and `agy-start` is the one to reach for now.

`omp-start` passes the vault as an OMP workspace directory. Your notes and the
selected session skills go in as an always-on OMP rule, kept in
`~/.cache/ai-memory/omp`, so OMP can reuse them across sessions. It also
prints the active OMP provider/model selector plus a redacted
provider-usage snapshot before the TUI opens. The snapshot includes
weekly/account limits when the provider exposes them. If the providers do not
answer within 5 seconds (`AI_MEM_OMP_USAGE_TIMEOUT`), the session starts
without it. Set `AI_MEM_OMP_SHOW_USAGE=0` to skip that preflight check. Plain `omp` is
unchanged; it does not load the ai-memory vault or session context.

GUI clients that need OMP RPC or ACP can still invoke the literal `omp-start`
pipeline. Set `AI_MEM_NONINTERACTIVE=1`, then run `omp-start --mode rpc` or
`omp-start acp`. The launcher skips the terminal skill picker and moves the
project and session context into OMP's system-prompt channel before the first
user turn. Set `AI_MEM_MANUAL_SKILLS` to explicit pipe-separated skill keys when a
noninteractive client must enable skills automatically without asking.

To add `aider`:

1. Define the adapter in `shell/adapters.zsh`. It receives `$1` memory prompt,
   `$2` mode block, and `$3` onward extra args:
   ```zsh
   __ai_adapter_aider() {
       local memory_prompt="$1"
       aider --message "$memory_prompt"
   }
   ```
2. Register it in `~/.zshrc` before sourcing, or edit the default:
   ```zsh
   export AI_MEM_HARNESSES="claude codex agy gemini cursor opencode omp aider"
   ```
3. `aider-start` now exists. No core edits.

`cursor-start` targets `cursor-agent`, Cursor's CLI, which takes the prompt
positionally. If only the `cursor` GUI is installed it falls back to opening
that instead -- the GUI has no prompt path, so the session's skills still
arrive via the managed rule file but the vault context does not.

Name private helpers with **two** leading underscores (`__ai_adapter_aider`,
not `_ai_adapter_aider`). Claude Code replays a snapshot of your interactive
shell for every command it runs, and that snapshot drops single-underscore
function names -- the filter targets zsh's completion functions, but it takes
private helpers with it. A one-underscore helper simply will not exist inside
an agent-run command.

## Integrations

### Graph view

`ai-mem-search` answers a question you already knew to ask. This answers the
other one — what is in there, and what turned out to be connected.

Ask the agent ("open my memory") or run it:

```sh
ai-mem-serve          # opens a browser at http://127.0.0.1:7777
```

![The vault as a graph: notes coloured by type, a lesson selected, its linked project highlighted](assets/graph-view.png)

Nodes are coloured by `type` and sized by how many notes link to them.
Selecting one dims everything unconnected and renders the note beside the
graph. *Durable knowledge* is the default view — session logs usually
outnumber everything else and bury the rest. A note carrying a dangling
`[[link]]` wears a dashed red ring, so a dead edge is visible in the graph as
well as in the note (where it renders dotted and unclickable).

Loopback only, deliberately: the vault holds project history. Zero
dependencies — the layout is a small force simulation, not a charting
library, so it works offline. Run it twice and the second call just opens the
tab, unless another vault holds the port.

### GUI clients (MCP)

The launchers reach an agent through its opening prompt. **A GUI opened from
the Dock never runs one**, so Claude Desktop and the Cursor GUI would see
nothing. `ai-mem-mcp` is their channel.

**Claude Desktop** — `~/Library/Application Support/Claude/claude_desktop_config.json`
(**Cursor** — `~/.cursor/mcp.json`, same shape):

```json
{
  "mcpServers": {
    "ai-memory": {
      "command": "ai-mem-mcp",
      "env": { "AI_MEM_ROOT": "/absolute/path/to/your/_Ai_Memory" }
    }
  }
}
```

Six tools, read **and** write, so a GUI session is not a dead end:
`search_memory`, `get_context`, `read_note`, `add_note`, `add_lesson`,
`open_graph`. Each shells out to the same zsh functions the CLI uses — one
implementation, not a copy that drifts. A note written from Claude Desktop is
committed and pushed exactly like one written in a terminal.

The MCP initialization response carries the global profile and standards, plus
a standing brief (read context first, search before solving, write back after)
-- without it a model has no reason to suspect a memory exists. Tool
descriptions stay terse because schemas are re-sent every turn.

A GUI session log is created by the first write, not by a read. Each MCP
server keeps one log path for its lifetime; `add_note` (or an agent that
writes the session outcome) creates the file there. A conversation that only
reads context leaves no empty note in the vault.

**Do not register this for a terminal agent.** Claude Code, Codex, Gemini and
opencode have a shell and should call `ai-mem-search` directly.

**A desktop app that has a shell but no launcher** (the Codex app, for
example) gets no vault context, because nothing runs `codex-start` for it.
Without instructions, it guesses: it takes the newest log in the vault, which
can be a different project. Put the rules in the app's global instruction file
(`~/.codex/AGENTS.md` for Codex). A GUI app does not read `~/.zshrc`, so give
the vault path and the module path explicitly:

```md
## AI memory vault
Before you answer a question about a project, load its context:
`AI_MEM_ROOT=/abs/path/_Ai_Memory zsh -c 'source /abs/path/create-ai-memory/shell/ai-mem.zsh; ai-context <project>'`
- <project> is the name the user gives, or the git repo folder name. A repo
  listed under `repos:` in a project note loads that project.
- If the user gives no project and the folder is not a git repo, STOP and ask.
  A folder that is not a repo does not give a project name. Do not guess.
- If `_projects/<project>.md` does not exist, ask before you continue:
  `ai-context` makes a new empty project for a name that is not correct.
- Skip this step if the prompt already contains vault context.
- To record a note, use the same form with `AI_MEM_ACTIVE_PROJECT=<project>` added
  and `ai-note "<text>"`. Outside a repo, that variable names the project.
  Each shell command starts a new process, so set it on every call.
```

### Claude Code hooks
The files live in `hooks/claude/`. Record repo `HEAD` at session start, then on
exit write an auto block to the log with the branch, commits made this session, and
uncommitted changes, so the next session has real carryover instead of an empty
template. A third hook fires right before Claude Code auto-compacts: the first
attempt each session it blocks compaction once and tells the agent to run
`ai-note` before its working context gets thrown away, then gets out of the
way for every later attempt (one-shot, via a marker file next to the log) so
the session can never get stuck refusing to compact. It only guards
auto-compact, not a deliberate `/compact`. Merge `settings.snippet.json` into
`~/.claude/settings.json`, replacing `<AI_MEM_HOME>` with an absolute path.
All three hooks no-op for plain `claude` runs; they gate on
`$AI_MEM_ACTIVE_SESSION_LOG`. That variable stays exported in your shell after
the agent exits, so the session-start and Stop hooks also check
`$AI_MEM_ACTIVE_GIT_DIR`: they write only in the repo the session was launched
in, or a worktree of it. A later plain `claude` in a different repo does not
put that repo's commits in the wrong project's log. This is Claude-Code-specific -- other agents
(Codex, Gemini, etc.) have no equivalent pre-compaction hook, so jotting
things down with `ai-note`/`codex-note` as you go still matters there.

### Git commit guard
The files live in `hooks/git/`:

- **`commit-msg`** requires Conventional Commits and a structured body, and that
  `ai-context` was loaded in the committing shell, matching a per-repo token. An
  agent cannot commit without the vault context loaded.
- **`pre-push`** blocks direct pushes to `main` unless `ALLOW_PUSH_TO_MAIN=1`.

Enable per repo:

```sh
cp ~/ai-memory/hooks/git/* <repo>/.githooks/
git -C <repo> config core.hooksPath .githooks
```

## Configuration

| Env var | Default | Purpose |
|---|---|---|
| `AI_MEM_ROOT` | `$HOME/.ai-memory/_Ai_Memory` | Vault root. Point at any folder, including an existing Obsidian vault |
| `AI_MEM_HARNESSES` | `claude codex agy gemini cursor opencode omp` | Space-separated harnesses to generate `-start` functions for |
| `AI_MEM_AGENTS` | compatibility alias | Older installs may keep using this name; `AI_MEM_HARNESSES` takes precedence |
| `AI_MEM_PREFERRED_HARNESS` | empty | Optional override used by every `*-start`; e.g. `omp` makes `codex-start` launch OMP while keeping the familiar entry point |
| `AI_MEM_OMP_SHOW_USAGE` | `1` | Show OMP's redacted provider/account usage snapshot before an ai-memory OMP session; set to `0` to skip |
| `AI_MEM_OMP_USAGE_TIMEOUT` | `5` | Seconds to wait for that snapshot; without an answer the session starts without it |
| `AI_MEM_SKILLS` / `AI_MEM_SKILL_ORDER` | empty | Your per-session skills (see above) |
| `AI_MEM_NONINTERACTIVE` | empty | Skip the terminal skill picker while keeping the literal `*-start` session pipeline; intended for GUI RPC/ACP launchers |
| `AI_MEM_MANUAL_SKILLS` | empty | Pipe-separated skill keys to inject without the picker; also supplies skills for noninteractive launchers |
| `AI_MEM_LESSON_INDEX_LIMIT` | `0` (no limit) | Lesson slugs listed in the launch prompt before it truncates to the newest. Names only -- bodies are never injected |
| `AI_MEM_NOTE_MAX_CHARS` | `0` (no cap) | Cap on what one inlined note contributes to the launch prompt. Truncation is reported in the terminal and states the real total and the path |
| `AI_MEM_ABOUT_ME_MAX_CHARS` | `0` (no cap) | Cap on each `inject: always` note in `_about_me/`. Truncation is reported in the terminal and states the real total and the path |
| `AI_MEM_SEARCH_LIMIT` | `25` | Result lines `ai-mem-search` prints before it truncates. The default is sized for an agent's context window; raise it when you are reading the output yourself (see [How search works](#how-search-works)) |
| `AI_MEM_HOME` | the module's own directory | Exported by the module when it is sourced, not set by you. A cron job, a launchd agent or any non-interactive shell can re-source the module with `zsh -c 'source "$AI_MEM_HOME/ai-mem.zsh"; ...'` instead of a hard-coded path |
| `AI_MEM_SEARCH_PER_FILE` | `1` | Lines shown per file once the cap binds. Spreads results across notes instead of on the chattiest one; ignored when every match already fits |

## Why not just CLAUDE.md?

You probably already have one. Keep it — this does a different job, and the
tool defers to it by design.

| | `CLAUDE.md` / `AGENTS.md` | create-ai-memory |
|---|---|---|
| Holds | rules and conventions | what happened, decided, and broke |
| Changes | when you edit it | every session, automatically |
| Scope | that one repo | global + per-repo + cross-project lessons |
| Agents | one vendor's file per agent | one vault, five CLIs |
| Answers | *"how should you work here?"* | *"what did we already try?"* |

A `CLAUDE.md` is a standing instruction. It does not know that last Tuesday
you found the connection pool was sized below the worker count, or that the
same bug bit a different repo in March. That is what accumulates here.

They compose: the injected profile explicitly tells the agent that repo-local
instruction files **override it** for that repo. Nothing to migrate, nothing
to delete.

## Troubleshooting

**`claude-start` works but the agent has no memory of anything.**
You launched plain `claude`. Nothing hooks it — the vault reaches the agent
through the launcher's opening prompt, so a bare CLI gets none of it.

**A command "isn't installed" right after an upgrade.**
Your shell is stale. These are zsh functions loaded when the terminal opened;
editing or upgrading the module changes nothing in a shell already running.
Open a new terminal, or `exec zsh`. `which` under bash will not find them
either — use `command -v`.

**The agent's "Project context" is bracket placeholders.**
The project note was never filled in. The launch prompt now says so and asks
the agent to fill it from the repo; you can also edit
`_projects/<repo>.md` yourself. It is read at every launch for that repo, so
it is worth ten minutes once.

**`ai-mem-lint` reports orphaned session logs.**
Their `project:` frontmatter is not a `[[wikilink]]`, usually because the
vault's session template predates the current one. Scaffolding only fills in
*missing* files, so an existing vault keeps its old templates. Run
`ai-mem-lint --fix`.

**Search returns nothing for a term you are sure you wrote.**
Words match as literal substrings with no fuzzy matching, so a typo finds
zero. Use a few distinctive words rather than a whole error line — see
[what it costs](#what-it-costs-and-what-it-cannot-do).

## Why plain files

create-ai-memory is deliberately small. There is no server to run, no container to pull,
no database to migrate, no API key to store. The design choices behind that:

- **The vault is the source of truth; the chat is disposable.** Durable state
  lives in Markdown you can read, diff, and version, not inside any agent.
- **Files over a service.** A folder syncs over git, Dropbox, or Syncthing, opens
  in Obsidian, and greps in a shell. It outlives any one tool.
- **Explicit over magic.** You decide what goes in the profile, the project note,
  and the session log. The agent reads them; it does not silently rewrite your
  memory behind your back.
- **Path-guarded writes.** Every file operation is checked to stay inside
  `$AI_MEM_ROOT`, so an agent cannot write outside the memory boundary.
- **Project equals git repo.** Resolution prefers the repo you are standing in, so
  moving between projects in one shell never pins the wrong project.

If you want an auto-capturing server with a web UI and vector search, other tools
do that. create-ai-memory trades those for something you can read end to end in an
afternoon and carry anywhere.

## Tests

Offline unit suite (throwaway vault and git repo, no network): path guarding,
project resolution, session prep, the context prompt, the skill picker, launcher
generation, adapter dispatch, the commit token, `ai-note`, `ai-mem-ingest`, and
the cursor rule file.

```sh
zsh tests/run.sh     # offline unit tests (340 assertions)
zsh tests/smoke.sh   # live: launches each agent headlessly, checks it responds
```

`smoke.sh` makes real API calls, so each CLI must be installed and authed
(opencode defaults to DeepSeek; set it up or pass
`AIMEM_SMOKE_OPENCODE_MODEL=provider/model`).

## FAQ

**Does it send my code anywhere?**
No. create-ai-memory is shell functions plus Markdown files on your disk. The only network
calls are the ones your agent already makes.

**Do I need Obsidian?**
No. The vault is plain Markdown. Obsidian is a nice way to browse it, not a
requirement.

**Do I need an API key or a paid plan?**
No. create-ai-memory itself needs neither. Your agents use whatever auth they already have.

**Which shells and platforms?**
zsh today, on macOS and Linux (including WSL). A bash port is on the roadmap.

**Does plain `claude` still work?**
Yes. Only the `*-start` launchers inject memory; plain runs are untouched, and the
hooks no-op unless a session was launched through create-ai-memory.

**Can I use my existing Obsidian vault?**
Yes. Point `AI_MEM_ROOT` at it. Notes are additive and never overwrite your files.

**How is a "project" identified?**
By the directory name of the git repo you are in.

**My agent isn't listed. Can I add it?**
Yes, if it has a CLI. See [Add another agent](#add-another-agent); it is three
lines.

## Roadmap

- Bash port of the shell module.
- More agent adapters shipped by default: aider and others.
- Optional cross-project index and search over session logs.

## Contributing

Clone the repo and run `install.sh` from the checkout — that's the source of
truth every other install path (npm, plugin managers) reuses:

```sh
git clone https://github.com/rambaarde/create-ai-memory.git ~/ai-memory
~/ai-memory/install.sh
```

Issues and PRs are welcome. Good first areas: a bash port, new agent adapters, and
docs. Run `zsh tests/run.sh` before opening a PR; keep changes additive and the
vault path-guarded.

Persistent AI memory should not be a personal hack; it should be something the
whole community can install.

## License

MIT © Ram Christopher Baarde
