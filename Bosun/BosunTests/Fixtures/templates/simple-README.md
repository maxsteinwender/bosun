# Backlog: Arbeitsregeln

Ein Ticket ist eine Datei. Spalten, Farben und erlaubte Wechsel stehen in `backlog/board.yml`.

## Ticketformat

Dateiname `backlog/APP-<nr>-<slug>.md`, Slug englisch und kurz, Prosa deutsch.

```markdown
---
id: APP-07
title: Kurzer Titel, Doppelpunkt nur in Anführungszeichen
status: open
mode: direct
severity: mittel
target: App
source: Robin, 15.10.2026, Chat
blocked_by: []
---

## Problem
Was fehlt oder stört, und wo in der App.

## Akzeptanzkriterien
- [ ] Je Zeile eine prüfbare Aussage: Test, Preview oder Handgriff in der installierten App

## Nicht in Scope
Was der Lauf ausdrücklich liegen lässt.

## Entscheidung nötig
Optional. Wer entscheidet: **Robin**.

## Plan
_(leer, Claude füllt bei mode: plan-first)_

## Result
_(leer, Claude füllt am Ende: was gebaut wurde, Gates, Commits)_
```

| Feld | Werte |
|---|---|
| `status` | `open` · `in-progress` · `planned` · `review` · `blocked` · `done` |
| `mode` | `direct` · `plan-first` |
| `severity` | `blocker` · `hoch` · `mittel` · `niedrig` · `idee` |
| `target` | `App` oder `Repo` |
