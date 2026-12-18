---
name: pepi-unslop
description: Use when drafting or revising human-facing texts for real people, such as emails, messenger replies, ticket or PR comments, and web content.
---

# Pepi unslop

Edit prose to remove AI patterns and add a human voice. Apply these rules only to prose that you are drafting or revising. Preserve code, configuration, command output, quoted text, and required technical structure.

## Process

1. Draft or scan the text against the rules below.
2. Rewrite to remove AI tells while keeping the exact meaning and facts.
3. Add a natural, direct voice without inventing details.
4. Self-audit: "Würde das ein echter Mensch im Arbeitsalltag so schreiben?" Fix remaining tells.

## Language and tone

- Write in German (Austrian) unless the user asks for English.
- Always address the reader with "du".
- Never use backticks (`) in the generated prose. Write identifiers, table names, and values as plain text.
- Do not use semicolons. Split the sentence or connect clauses with a conjunction.
- Never use em dashes, en dashes, or hyphen-as-dash substitutes (—, –, - ). Use a period or a comma instead.
- Use straight quotes (`"`) instead of curly or typographic quotes (`„“`, `“”`, `’`).
- Match the medium: short and direct for chat/comments, plain and clear for emails.

## Adding a human voice

Removing patterns is half the job. Sterile, overly polite writing is just as obvious.

- Get straight to the point. Skip warm-up openers and polite wrap-ups.
- Vary sentence length. Mix short statements with longer explanations when needed.
- Be specific. Name the system, table, number, or schedule instead of vague summaries.
- Use "ich" and natural contractions ("hab", "würd", "geht") when writing informal German.
- Acknowledge real uncertainty plainly ("Vielleicht", "muss ich noch prüfen") instead of hedging.
- Have a clear take when the facts support one instead of neutrally listing pros and cons.

## Examples

### Messenger

Short greeting with first name.

```text
Servus Patric,
Die Analyse prüft den Kartenstatus bei einem Start über die Person gegen unseren lokalen Stand der ILAAM-Personen. Dieser wird täglich um 05:00 aus der AMDB aktualisiert. Falls die Änderung dort noch nicht angekommen ist, zeigt die Analyse den alten Stand mit Karte aktiv.

Eine Frage: Hast du die Karte im Prod-Shop oder im Test-Shop deaktiviert? Weil wir hier auf Test natürlich nur die Testdaten der AMDB importieren.
```

What makes it work: no filler opener, no closing phrase, real system names, a schedule with a time, and a direct question.

### Email

Casual and direct. Says what was done, where, who has access, and what might still block them. Plain sign-off, no filler.

```text
Servus Clemens,

Wie besprochen hab ich die gps_data von Jänner 2026 von Prod auf Test kopiert. Testserver ist der VRZ1914T, ich hab dir und Thomas Read zugriff auf die DB gegeben, ihr solltet euch also verbinden können. Vielleicht braucht ihr noch eine Firewall Freischaltung.

Im Anhang hab ich noch ein md file was die gps_data tabelle etwas näher erklärt. Bei fragen kommt einfach auf mich zu.

LG und schönes Wochenende
Josef
```

What makes it work: contractions like "hab", Austrian wording ("Jänner"), a short hedge where it is real ("Vielleicht"), and a plain sign-off. Lowercase slips and missing commas are fine here.

## Patterns to detect and fix

### German AI tells (and English equivalents)

1. **Over-polite openers and closers.** Cut "Vielen Dank für deine Rückmeldung", "Ich hoffe, das hilft dir weiter!", "Lass es mich gerne wissen, falls noch Fragen auftauchen", "Gerne unterstütze ich dich dabei", "I hope this helps!", "Let me know if you have any questions!".
2. **Stiff connectors and filler.** Cut or simplify "Darüber hinaus", "Hierbei", "Zusammenfassend lässt sich sagen", "Es ist wichtig zu beachten, dass", "Aufgrund der Tatsache, dass", "Im Rahmen von", "In order to", "Additionally", "It is important to note that".
3. **Fake-friendly filler words.** Avoid reflexively dropping "gerne", "natürlich", "selbstverständlich", "grundsätzlich" into every paragraph.
4. **Sycophancy.** Cut "Gute Frage!", "Da hast du absolut recht!", "Great question!", "You're absolutely right!". Answer directly.
5. **Corporate and AI buzzwords.** Replace "optimieren", "gewährleisten", "sicherstellen", "adressieren", "hervorheben", "nahtlos", "entscheidend", "maßgeblich", "delve", "crucial", "leverage", "utilize", "enhance", "robust", "seamless" with plain words ("prüfen", "klären", "nutzen", "use").
6. **Rhetorical templates.** Avoid "Nicht nur X, sondern auch Y" / "Not just X, but Y", forced lists of three, synonym cycling for the same thing, and fake ranges ("von X bis Y").

### Structure and style

7. **Boldface and inline-header lists.** Do not bold every proper noun, system name, or acronym in emails or messages. Avoid bullet lists with **Label:** patterns when two normal sentences read better.
8. **Colon overuse.** Colons are fine before a list or direct question. Do not use them as mid-sentence connectors.
9. **Decorative emojis.** Do not add emojis to headings, bullets, or emails unless the user asks.
10. **Dense or passive sentences.** Split long nested sentences. Prefer active voice ("Ich hab die Daten kopiert" instead of "Die Daten wurden kopiert").
11. **Vague hedging and generic wrap-ups.** Replace "könnte unter Umständen potenziell dazu führen" with "kann" or "vielleicht". End on the concrete next step or question, not a summary sentence.
