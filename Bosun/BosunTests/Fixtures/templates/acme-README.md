# Backlog: Arbeitsregeln für Agenten

> Wer hier arbeitet, liest zuerst diese Datei und dann `CLAUDE.md`.

Ein Ticket ist eine Datei.

```bash
/ticket-new "..."         # macht aus einer groben Idee ein Ticket
/ticket LIB-03            # arbeitet das Ticket bis zum nächsten Halt
```

## 0 Ziele und Präfixe

| Präfix | Ziel |
|---|---|
| `APP-` | shop.acme.com |
| `LIB-` | acme.com |

## 7 Ticketformat

Dateiname: `backlog/<ID>-<slug>.md`, Slug englisch und kurz. Prosa deutsch.

```markdown
---
id: LIB-03
title: Footer-Mail zeigt auf Tablet noch die alte Domain
status: open
mode: direct
severity: hoch
target: acme.com
source: backlog/sources/2026-09-23-mail-kunde-impressum.md
blocked_by: []
---

## Problem
Was ist falsch oder fehlt? Belegt mit Seite und Breakpoint.

## Akzeptanzkriterien
- [ ] Je Zeile eine einzeln prüfbare Aussage, mit Seite und Breakpoint

## Nicht in Scope
Was der Lauf ausdrücklich liegen lässt.

## Entscheidung nötig
Optional. Wer entscheidet: **Max** oder **Kunde**. Solange unbeantwortet, ist das
Ticket blockiert.

## Plan
_(leer, Agent füllt bei mode: plan-first)_

## Result
_(leer, Agent füllt am Ende: Vorher/Nachher je Node, Gates, Screenshots)_
```

| Feld | Werte |
|---|---|
| `status` | `open` · `in-progress` · `planned` · `review` · `blocked` · `done` · `parked` |
| `mode` | `direct` · `plan-first` |
