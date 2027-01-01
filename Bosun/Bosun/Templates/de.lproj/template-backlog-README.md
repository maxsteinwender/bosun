# {{PROJECT}}-Backlog: Arbeitsregeln

> Wer hier arbeitet, liest zuerst diese Datei und dann `CLAUDE.md`.
> Eingerichtet mit Bosun am {{DATE}}. Bosun zeigt dieses Backlog als Kanban-Board.

Ein Ticket ist eine Datei. Spalten, Farben und erlaubte Wechsel stehen in `backlog/board.yml`.

```bash
/backlog "..."            # nimmt Text, eine Mail, eine Sprachnotiz, einen Screenshot entgegen
/ticket-new "..."         # macht aus einer groben Idee gezielt ein Ticket
/ticket {{PREFIX}}-01         # arbeitet das Ticket bis zum nächsten Halt
```

`/backlog` ist der offene Eingang: Alles darf roh hinein, der Befehl entscheidet, ob daraus
ein Ticket, mehrere Tickets oder eine Regel für `CLAUDE.md` wird. `/ticket-new` ist der
schmale Weg, wenn schon feststeht, dass es ein Ticket wird.

## 0 Präfix und Targets

Alle Tickets haben das Präfix `{{PREFIX}}-`. Die Nummer zählt fortlaufend über `backlog/`,
`backlog/done/` und `backlog/trash/` zusammen. Eine ID aus dem Papierkorb wird nie neu vergeben.

Das Feld `target` sagt, welcher Teil des Projekts betroffen ist:

{{TARGET_LIST}}

Kommt ein Teil dazu, bekommt er hier eine Zeile.

## 1 Status

| status | Bedeutung | Wer setzt ihn |
|---|---|---|
| `open` | bereit zur Umsetzung | Claude beim Anlegen, {{OWNER}} beim Aufheben einer Blockade |
| `planned` | Plan steht im Ticket, wartet auf Freigabe im Chat | Claude |
| `in-progress` | wird gerade gebaut | Claude |
| `review` | gebaut, Prüfungen grün. Wartet auf Abnahme | Claude |
| `blocked` | wartet auf eine Entscheidung | Claude |
| `done` | Abgenommen. Die Datei liegt in `done/` | {{OWNER}}, z. B. per Drag & Drop in Bosun |
| `parked` | auf Eis gelegt, wird vorerst nicht gebaut | {{OWNER}} |

Tickets in `backlog/trash/` sind aussortiert. Claude baut sie nicht und legt sie nicht neu an.

`mode: plan-first` heißt: Erst den Plan ins Ticket schreiben, `status: planned`, Stopp. Gebaut
wird erst nach Freigabe im Chat. Ein Plan ohne Antwort ist nicht
freigegeben. `mode: direct` darf ohne Planrunde umgesetzt werden.

Stellt sich in einem `direct`-Lauf heraus, dass die richtige Antwort nicht feststeht, wird
das Ticket zu `plan-first`: Gefundenes und mögliche Wege in **Plan**, `status: planned`, Stopp.
Nie umgekehrt.

## 2 Preflight

Trifft eines davon zu, wird nicht gebaut, sondern gemeldet:

1. Ein anderes Ticket mit demselben `target` steht auf `in-progress`
2. `blocked_by` nennt ein Ticket, das nicht `done` ist
3. **Entscheidung nötig** ist unbeantwortet: `status: blocked`, melden, wer entscheidet
4. Ein Akzeptanzkriterium ist nicht prüfbar: benennen, welches
5. `git status --porcelain -- backlog/` ist nicht leer

## 3 Gates

Ein Ticket kommt erst auf `review`, wenn die Prüfungen aus `CLAUDE.md` (Tests, Build, Linter)
grün sind und im **Result** stehen. Fehlt in `CLAUDE.md` eine Prüfung, steht im Result, wie
es stattdessen geprüft wurde.

## 4 Verbote

- Nichts außerhalb von „Nicht in Scope“ mitbauen. Für Fundstücke ein neues Ticket anlegen
- Nur per explizitem Pfad stagen, nie `git add -A` oder `git add .`
- Nie mit `--force` pushen und keine Hooks überspringen
- Ein Ticket nie auf `review` setzen, wenn Gates fehlen oder rot sind

## 5 Ticketformat

Dateiname `backlog/{{PREFIX}}-<nr>-<slug>.md`, Slug englisch und kurz, Prosa deutsch.

```markdown
---
id: {{PREFIX}}-01
title: Kurzer Titel, Doppelpunkt nur in Anführungszeichen
status: open
mode: direct
severity: mittel
target: {{FIRST_TARGET}}
source: {{OWNER}}, {{DATE}}, Chat
blocked_by: []
---

## Problem
Was fehlt oder stört, und wo.

## Akzeptanzkriterien
- [ ] Je Zeile eine einzeln prüfbare Aussage

## Nicht in Scope
Was der Lauf ausdrücklich liegen lässt.

## Entscheidung nötig
Optional. Wer entscheidet: **{{OWNER}}**.

## Plan
_(leer, Claude füllt bei mode: plan-first)_

## Result
_(leer, Claude füllt am Ende: was gebaut wurde, Gates, Commits)_
```

| Feld | Werte |
|---|---|
| `status` | `open` · `in-progress` · `planned` · `review` · `blocked` · `done` · `parked` |
| `mode` | `direct` · `plan-first` |
| `severity` | `blocker` · `hoch` · `mittel` · `niedrig` · `idee` |
| `target` | {{TARGET_VALUES}} |
| `source` | Herkunft, z. B. „{{OWNER}}, {{DATE}}, Chat“ oder eine Datei unter `backlog/sources/` |

IDs sind lebenslang stabil. Ändert sich die Dringlichkeit, ändert sich `severity`.

## 6 Quellen

Was mehr ist als ein kurzer Satz im Chat, wird zuerst unverändert abgelegt und dann zitiert:
`backlog/sources/<YYYY-MM-DD>-<art>-<stichwort>.md`, `<art>` ist `memo`, `mail`, `call`,
`screenshot` oder `notiz`.

## 7 Was ein gutes Ticket ausmacht

**Nicht in Scope** hält einen Lauf davon ab, nebenbei ein zweites Problem zu lösen.
**Entscheidung nötig** ist die Erlaubnis zu stoppen und nennt, wer entscheidet.
Zwei Tickets für denselben Fix sind schlimmer als ein fehlendes: Vor dem Anlegen werden
`backlog/`, `backlog/done/` und `backlog/trash/` nach Titel und `source:` durchsucht.
