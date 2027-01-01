# {{PROJECT}} backlog: working rules

> Read this file first, then `CLAUDE.md`.
> Set up with Bosun on {{DATE}}. Bosun shows this backlog as a Kanban board.

A ticket is a file. Columns, colors and allowed transitions are defined in `backlog/board.yml`.

```bash
/backlog "..."            # takes text, a mail, a voice memo, a screenshot
/ticket-new "..."         # turns a rough idea into exactly one ticket
/ticket {{PREFIX}}-01         # works on the ticket up to the next stop
```

`/backlog` is the open inbox: anything may go in raw, and the command decides whether it becomes
one ticket, several tickets or a rule for `CLAUDE.md`. `/ticket-new` is the narrow way when it is
already clear that it will be a ticket.

"Owner" below means the person who decides in this project: **{{OWNER}}**.

## 0 Prefix and targets

All tickets have the prefix `{{PREFIX}}-`. The number counts up across `backlog/`, `backlog/done/`
and `backlog/trash/` together. An ID from the trash is never assigned again.

The field `target` says which part of the project is concerned:

{{TARGET_LIST}}

If a part is added, it gets a line here.

## 1 Status

| status | Meaning | Who sets it |
|---|---|---|
| `open` | ready to be built | Claude when creating it, the owner when lifting a block |
| `planned` | the plan is in the ticket and waits for the owner's approval in chat | Claude |
| `in-progress` | being built right now | Claude |
| `review` | built, checks are green, the owner takes a look | Claude |
| `blocked` | waits for a decision | Claude |
| `done` | accepted by the owner. The file is in `done/` | the owner, e.g. by drag and drop in Bosun |
| `parked` | on hold, not built for now | the owner |

The owner has sorted out the tickets in `backlog/trash/`. Claude does not build them and does not
create them again.

`mode: plan-first` means: write the plan into the ticket first, set `status: planned`, stop. Building
starts only after the owner's approval in chat. A plan without an answer is not approved.
`mode: direct` may be built without a planning round.

If a `direct` run shows that the right answer is not settled, the ticket becomes `plan-first`: write
what you found and the possible ways into **Plan**, set `status: planned`, stop. Never the other way
round.

## 2 Preflight

If one of these is true, report it instead of building:

1. Another ticket with the same `target` is `in-progress`
2. `blocked_by` names a ticket that is not `done`
3. **Decision needed** is unanswered: set `status: blocked` and report who decides
4. An acceptance criterion cannot be checked: name which one
5. `git status --porcelain -- backlog/` is not empty

## 3 Gates

A ticket moves to `review` only when the checks from `CLAUDE.md` (tests, build, linter) are green and
listed in **Result**. If `CLAUDE.md` names no check, **Result** says how the work was verified instead.

## 4 Don'ts

- Never build anything listed under "Out of scope". Create a new ticket for what you find on the way
- Stage by explicit path only, never `git add -A` or `git add .`
- Never push with `--force` and never skip hooks
- Never set a ticket to `review` while gates are missing or red

## 5 Ticket format

File name `backlog/{{PREFIX}}-<no>-<slug>.md`, with a short slug.

```markdown
---
id: {{PREFIX}}-01
title: Short title, a colon only inside quotes
status: open
mode: direct
severity: medium
target: {{FIRST_TARGET}}
source: {{OWNER}}, {{DATE}}, chat
blocked_by: []
---

## Problem
What is missing or in the way, and where.

## Acceptance criteria
- [ ] One statement per line that can be checked on its own

## Out of scope
What this run deliberately leaves alone.

## Decision needed
Optional. Who decides: **{{OWNER}}**.

## Plan
_(empty, Claude fills it in with mode: plan-first)_

## Result
_(empty, Claude fills it in at the end: what was built, gates, commits)_
```

| Field | Values |
|---|---|
| `status` | `open` · `in-progress` · `planned` · `review` · `blocked` · `done` · `parked` |
| `mode` | `direct` · `plan-first` |
| `severity` | `blocker` · `high` · `medium` · `low` · `idea` |
| `target` | {{TARGET_VALUES}} |
| `source` | Origin, e.g. "{{OWNER}}, {{DATE}}, chat" or a file in `backlog/sources/` |

IDs stay the same forever. If the urgency changes, `severity` changes.

## 6 Sources

Anything longer than a short sentence in chat is saved unchanged first and then cited:
`backlog/sources/<YYYY-MM-DD>-<kind>-<keyword>.md`, where `<kind>` is `memo`, `mail`, `call`,
`screenshot` or `note`.

## 7 What makes a good ticket

**Out of scope** keeps a run from solving a second problem on the side.
**Decision needed** is the permission to stop and names who decides.
Two tickets for the same fix are worse than a missing one: before creating a ticket, search
`backlog/`, `backlog/done/` and `backlog/trash/` by title and `source:`.
