# Kraftplan

iPhone-App für Krafttraining: Training wählen, Gewicht und Wiederholungen eintragen, Pausenuhr, animierte Übungen, Rückmeldung je Übung. Ab iOS 18.

## Bauen

Jeder Push auf `main` baut über GitHub Actions eine unsignierte IPA und veröffentlicht sie zusammen mit einer Quelle für BariStore. Das Repository muss öffentlich sein, damit BariStore die Datei laden kann. Es enthält nur die App und den Trainingsplan, keine Zugangsdaten.

Quelle für BariStore: `https://github.com/B2daJ/kraftplan/releases/latest/download/quelle.json`

## Kurzbefehl „Kraftplan Puls“

BariStore vergibt beim Signieren kein Recht für Apple Health. Der Kurzbefehl liest den Puls und gibt ihn an die App weiter. Der Name muss genau `Kraftplan Puls` lauten.

1. **Gesundheitsmessungen suchen**: Typ ist Herzfrequenz, Startdatum ist in den letzten 1 Tagen (kürzer geht nicht, die App nimmt nur die Werte aus dem Training). Sortieren nach Startdatum, neueste zuerst. Ein Limit ist nicht nötig.
2. **Mit jedem wiederholen** (Gesundheitsmessungen). Darin **Text**: `[Startdatum];[Wert]`. Startdatum antippen, Datumsformat ISO 8601, Zeit einschließen an.
3. **Text kombinieren** (Wiederholungsergebnisse), Trennzeichen eigenes: `|`
4. **URL codieren** (kombinierter Text)
5. **URLs öffnen**: `kraftplan://puls?d=` und direkt dahinter die Variable „URL-codierter Text“ aus der Leiste über der Tastatur einfügen. Den Namen nicht abtippen und keine Klammern setzen.

Danach in der App unter Mehr > Puls „Kurzbefehl testen“ antippen, Health-Zugriff erlauben und den Schalter „eingerichtet“ einschalten.

Während des Trainings muss auf der Apple Watch „Krafttraining“ laufen, sonst misst sie den Puls nur alle paar Minuten.

## Herkunft der Übungsvideos

Die Videos in `Kraftplan/Videos` sind computeranimiert (Blender). Das Personenmodell stammt aus der Microsoft-Rocketbox-Bibliothek, MIT-Lizenz, Copyright (c) 2020 Microsoft: https://github.com/microsoft/Microsoft-Rocketbox
