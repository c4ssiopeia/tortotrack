### Lastenheft TortoTrack v0.6.0
**Basis:** v0.5.4 (Flutter, sqflite). Alles Bestehende bleibt, wenn hier nichts anderes steht. UI-Texte auf Englisch, Optik laut Mockup.
#### Ziel
Abnehmen ohne Kalorienzählen: täglich wiegen, wenige Kalorienquellen per Strich mitzählen. Alles lokal, unter 1 Minute am Tag. Kein Fototagebuch, keine KI, keine Cloud.
#### Today (neu, Startseite)
- [ ] Trend (bestehende EMA), Änderung zu vor 7 Tagen, Linie der letzten 8 Tage im Panzer
- [ ] Gewicht per Tastatur und ± 0,05; ohne Eintrag bleibt das Feld leer
- [ ] Striche pro Kategorie mit Plus und Minus (nie unter 0), Anzeige „1 of 3 × 1 tbsp“
- [ ] Über dem Limit: andere Farbe und Zahl, kein Pop-up
#### Kategorien
- [ ] Fest vorgegeben: Oil and spreads (1 tbsp), Nuts and nut butter (25 g), Sweets and snacks (150 kcal)
- [ ] Vorschläge: Sugary drinks (250/350/500 ml), Alcohol (500 ml beer, 200 ml wine, 40 ml liquor; Limit 0)
- [ ] Eigene anlegen; Name antippen zum Ändern oder Archivieren (alte Striche bleiben)
- [ ] Name (Pflicht, max. 24), Einheit (max. 12), „At most“ 0-8 oder „Just count“; höchstens 5 aktive
#### Suggested limits
- [ ] „My value“: Verbrauch in kcal und Gewicht bei der Messung
- [ ] „Estimate“: Alter ab 18, Formel Frauen/Männer, Aktivität
- [ ] „Eat less by“: Standard 400, 100 bis max. 600 kcal oder 25 % des Verbrauchs
- [ ] Vorschlag in Strichen und Gramm, erst nach „Use these limits“ übernommen, danach frei änderbar
- [ ] Rechnet mit dem Trend mit; ab 5 kg Abweichung neue Limits anbieten, nie still ändern
#### Berechnung
- My value = Messwert + 15 × (Trend − Gewicht bei der Messung)
- Estimate = Grundumsatz × 1,55 / 1,85 / 2,2 (Low / Medium / High)
- Grundumsatz Frauen: 18-29: 14,818 × kg + 486,6 | 30-59: 8,126 × kg + 845,6 | ab 60: 9,082 × kg + 658,5
- Grundumsatz Männer: 18-29: 15,057 × kg + 692,2 | 30-59: 11,472 × kg + 873,1 | ab 60: 11,711 × kg + 587,7
- Ziel = Verbrauch − Defizit (nur bei „Lose“)
- Öl = 40 g × Ziel / 2400, Nüsse = 50 g × Ziel / 2400, Snacks = 10 % vom Ziel
- 1 Strich = 10 g Öl, 25 g Nüsse, 150 kcal Snacks; abrunden, mindestens 1
#### List, Graph, Settings
- [ ] List: Striche pro Tag als Text („Oil 2 · Nuts 1“), Plus-Button entfällt
- [ ] Graph: Tage im Limit der letzten 7 Tage; Tage ohne Eintrag zählen nicht als „im Limit“
- [ ] Graph: Hinweis zum Trend; bei 3 Wochen Stillstand (unter 0,2 kg) eine Anpassung vorschlagen
- [ ] Settings: Einträge „Suggested limits“ und „Why it works this way“
- [ ] Infoseite mit Texten, Quellen und Gesundheitshinweis laut Mockup
- [ ] Alle Tabs mit Symbol und Text
#### Daten und Export
- [ ] DB-Version 2 per `onUpgrade`, Gewichte bleiben erhalten
- [ ] `categories`: id, name, unit, daily_limit (leer = nur zählen), sort_order, archived
- [ ] `tally_entries`: date, category_id, count, limit_at_day; Schlüssel date + category_id
- [ ] Striche als eigene CSV: date,category,unit,limit,count; Gewichts-CSV unverändert
- [ ] „Delete all data“ löscht auch Striche, Kategorien und Verbrauchsangaben
#### Sicherheit
- [ ] SQL parametrisiert, Eingaben und Importe auf Länge und Wertebereich prüfen
- [ ] CSV quoten, Formel-Injection (=, +, -, @) entschärfen
- [ ] Keine Internet-Berechtigung im Release, Links nur im Browser öffnen
- [ ] Alter und Verbrauch nicht exportieren, `allowBackup` bewusst festlegen
#### Farben
| Rolle | Light | Dark |
| --- | --- | --- |
| Hintergrund | #F3F3F1 | #161514 |
| Karte | #FFFFFF | #22201E |
| Text / gedämpft | #2E2A26 / #5A554E | #EFEBE5 / #B5AEA4 |
| App-Leiste | #2E2A26 | #22201E |
| Auswahl (Text) | #2E2A26 (#FFFFFF) | #E0B75C (#2E2A26) |
| Panzer | #1F4D3A | #2F6B50 |
| Strich im / über Limit | #1F4D3A / #B5532F | #6FB48D / #E08A62 |
| Trendlinie im Graph | #C48A1E | #E0B75C |
| Richtung / weg vom Ziel | #226A3D / #A3341F | #7CCB97 / #F09A86 |
| Hinweis (neu, v0.6 Paket F) (Text) | #F3E3BC (#2E2A26) | #3B321E (#EFEBE5) |
#### Abnahme
- [ ] Update von v0.5.4 ohne Datenverlust
- [ ] 2500 kcal bei 80 kg, Trend 75 kg, Defizit 400: Ziel 2025 kcal, Limits 3 / 1 / 1
- [ ] Tests für Berechnung, Migration und CSV mit Sonderzeichen
- [ ] Alle Screens in Dark und Light geprüft
#### Offen
- [ ] Lizenz für F-Droid (aktuell PolyForm Noncommercial)
- [ ] App-Icon (aktuell Flutter-Standard)
