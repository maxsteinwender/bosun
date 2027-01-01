---
description: Turn a rough idea into a backlog ticket
argument-hint: "<description>"
---

Create a new ticket in `backlog/` from: **$ARGUMENTS**

## Step 0 — read first

`backlog/README.md` sections 0 (prefix and targets), 5 (format) and 7 (what makes a good
ticket). Then `ls backlog/ backlog/done/ backlog/trash/` to find the next free number for
the prefix `{{PREFIX}}-`. Check that the same work is not already filed.

## Step 1 — get what you cannot invent

Look at the code or files the idea is about, so **Problem** can cite them rather than
paraphrase.

Ask {{OWNER}}, in one message, only what you cannot determine yourself — usually at most:

- the `mode` — `direct` if the right answer is settled, `plan-first` if not. When
  unsure, `plan-first`
- anything that would otherwise become **Entscheidung nötig**

## Step 2 — write it

Template in `backlog/README.md` section 5. German prose, English filename and slug.

Every acceptance criterion is checkable on its own. If you cannot phrase one that way,
the ticket needs `plan-first`, not a vaguer criterion.

Fill **Nicht in Scope** even when it feels obvious.

## Step 3 — hand back

Commit the ticket file on its own, by explicit path, and `git push` (never with force;
if it fails, say so). Then print the ID and the command that starts it:

```bash
/ticket <ID>
```
