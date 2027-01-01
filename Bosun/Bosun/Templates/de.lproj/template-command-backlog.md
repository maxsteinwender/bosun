---
description: Take a raw topic, mail, voice memo or screenshot and file it where it belongs
argument-hint: "<whatever is on your mind>" or a path to an audio/image file
---

Act as the backlog manager for this repo. The input is raw and unstructured:

**$ARGUMENTS**

Your job is to put it where it belongs — which is not always a ticket, and often more
than one.

## Step 0 — orient before you write

Read `backlog/README.md` (the protocol) and `CLAUDE.md`, then:

```bash
ls backlog/ backlog/done/ backlog/trash/ backlog/sources/
git status --porcelain -- backlog/
```

Skim `id`, `title`, `status`, `target` and `source` of the existing tickets. You cannot
deduplicate against a backlog you have not looked at.

## Step 1 — capture the source

If the input is anything more than a sentence or two, save it **verbatim** first as
`backlog/sources/<YYYY-MM-DD>-<art>-<stichwort>.md` (README section 6). Tickets cite
that file in `source:`.

- **Audio**: transcribe it, put the transcript in the source file under a header naming
  the audio path and date. Mark corrections of obvious mis-hearings as `[korrigiert: …]`
- **Image or screenshot**: describe what it shows and note the image path
- **Pasted mail or chat**: paste it unchanged, sender and date on top

## Step 2 — split and classify

Split the input into single items first, then route each one:

| The item is… | Goes to |
|---|---|
| A defect, gap or piece of work | A new `{{PREFIX}}-` ticket with the right `target` (README section 0) |
| The same defect as an existing ticket | That ticket — add the second `source:`, do **not** create a new file |
| An answer to a `blocked` ticket's **Entscheidung nötig** | That ticket: write the answer in with its source, set `status: open`, pick the `mode` |
| A question only {{OWNER}} can answer | A ticket with `status: blocked` and **Entscheidung nötig** |
| A rule about how the project should look or behave | `CLAUDE.md` |
| A rule about how work gets done | `backlog/README.md` |
| An observation with no action in it | Say so. Do not manufacture a ticket to have filed something |

## Step 3 — ask at most one question

Ask **once**, and only if the target or the scope is genuinely undecidable. Everything
else goes into the ticket: a missing fact → **Entscheidung nötig** plus `status: blocked`;
two defensible solutions → `mode: plan-first`; an assumption → write it down.

## Step 4 — write it

Template in `backlog/README.md` section 5. German prose, English filename and slug.
Next free number, counting `backlog/`, `backlog/done/` and `backlog/trash/` together.
Fill **Nicht in Scope** every time.

## Step 5 — commit

Stage by explicit path only — the source file and each ticket file you wrote or
changed. Never `git add -A` or `git add .`. Commit, then `git push` (never with force;
if it fails, say so).

## Step 6 — report

Answer with a short table, one row per item from the input:

| Eingang | wurde zu | Target | Status |
|---|---|---|---|

Below it, in at most three lines: what you assumed and what you folded into an existing
ticket. Do not start implementing — filing is the whole job.
