---
id: APP-52
title: Home – Redesign nach Entwurf (wechselnde Headline, Produktzeilen, Team-Sektion)
status: done
mode: plan-first
severity: hoch
target: shop.acme.com (Rebrand)
source: Max, 13.10.2026, Chat; Entwurf „Home – neu (Runde 2: Brand Light, Produktzeilen)“
blocked_by: []
---

## Problem
Die Startseite ist nur ein Verteiler mit zwei Kacheln. Es fehlen Produktbilder, FAQ und ein Kontakt.

## Akzeptanzkriterien
- [x] Hero mit wechselnder Headline. Bei `prefers-reduced-motion` steht sie still
- [x] Drei Produktzeilen, neue lassen sich ergänzen, ohne die übrigen umzubauen
- [x] FAQ mit vier Fragen im Akkordeon

## Nicht in Scope
- Footer, Cookie-Banner

## Plan

### Vorgehen
1. **Hero**: Section zentriert, Headline als Komponente `WordSwap`
2. **Produktzeile** als Komponente mit den Varianten `Bild links` und `Bild rechts`

## Result

| Node | Vorher | Nachher |
|---|---|---|
| Hero | statische Headline | `WordSwap` mit drei Begriffen |
