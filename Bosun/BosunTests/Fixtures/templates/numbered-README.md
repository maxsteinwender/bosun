# Tickets

Ein Ticket ist eine Datei `NNN-kurzer-titel.md`, dreistellig und fortlaufend in diesem Ordner. Spalten für Bosun: `board.yml`.

## Vorlage

Bosun legt neue Tickets (⌘N) nach diesem Block an. `owner` leer heißt: Bosun schlägt den Wert des zuletzt geänderten Tickets vor. `{id}` und `{title}` füllt Bosun aus.

```markdown
---
id: "001"
title: Kurzer Titel, mit Doppelpunkt nur in Anführungszeichen
status: idee
severity: mittel
owner:
reviewer: offen
repos: []
---

# {id}: {title}

## Warum
Was fehlt oder stört, und für wen.

## User Story
Als … möchte ich …, damit …

## Umfang
Was gebaut wird.

## Nicht im Umfang
Was ausdrücklich liegen bleibt.

## Abnahmekriterien
- [ ] Je Zeile eine prüfbare Aussage

## Offene Fragen
Optional. Wer entscheidet.

## Plan
_(leer, wird vor der Umsetzung im Plan Mode gefüllt)_
```
