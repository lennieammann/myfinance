# myFinance

Die Finanz-App von Lennie und Ilenia: alle Einnahmen, Ausgaben und Umbuchungen erfassen, Budgets im Alltag, langfristiger Vermögensüberblick. Läuft als Android-App (APK), als Web-App auf dem iPhone und im Browser, auf dem eigenen Server.

Planung und Funktionsliste: Claude-Dokument «Finanz-App – Funktionsliste und Bauetappen».

## Aufbau

| Ordner | Inhalt |
| --- | --- |
| `server/` | Backend auf Basis von [PocketBase](https://pocketbase.io): Datenmodell, Prüfregeln, Daueraufträge, Startdaten |
| `app/` | Flutter-App für Android, iPhone (Web-App) und Browser (folgt) |

Beträge werden immer als ganze **Rappen** gespeichert (CHF 12.50 = `1250`).

## Datenmodell (Etappe 1)

| Tabelle | Zweck |
| --- | --- |
| `households` | Haushalt mit Mitgliedern (Lennie, Ilenia) |
| `accounts` | Konten mit Zweck, Bank, Besitzer, Währung, Startsaldo; Privat-Schalter |
| `categories` | Kategorien 1–11 mit Nummern wie in der Master-Datei, zwei Ebenen |
| `transactions` | Buchungen: Ausgabe, Einnahme, Umbuchung; Privat-Schalter, Beleg, Tags |
| `recurring` | Daueraufträge, werden täglich um 04:15 Uhr automatisch gebucht |

Sichtbarkeit: Alle Mitglieder sehen alles. Eine Buchung oder ein Dauerauftrag mit `private = true` sieht nur die Person, die ihn erfasst hat; ein privates Konto nur der Besitzer.

Zusätzliche Endpunkte:

- `POST /api/myfinance/setup` – legt nach dem ersten Login den Haushalt mit allen Kategorien und Konten aus der Master-Datei an
- `GET /api/myfinance/balances` – aktuelle Kontostände
- `POST /api/myfinance/run-recurring` – Daueraufträge sofort ausführen (nur Admin)

## Installation auf CasaOS

Bei jedem Push auf `main` baut GitHub automatisch das Server-Image `ghcr.io/lennieammann/myfinance-server:latest`.

1. **Image freigeben:** Auf GitHub unter *Profil → Packages → myfinance-server → Package settings* die Sichtbarkeit auf *Public* stellen. Das Image enthält nur Programmcode, keine Finanzdaten. Wer es lieber privat lässt, meldet sich auf dem Server einmalig mit `docker login ghcr.io` an.
2. **Container anlegen:** In CasaOS *App Store → Custom Install → Import* öffnen und den Inhalt von `server/docker-compose.yml` einfügen. Daten liegen danach in `/DATA/AppData/myfinance/pb_data`.
3. **Adresse:** Im Cloudflare-Dashboard beim bestehenden Tunnel einen *Public Hostname* `finanzen.lennieammann.ch` anlegen, Dienst `http://<Server-IP>:8095`.
4. **Admin anlegen:** Beim ersten Start schreibt PocketBase einen Link zum Anlegen des Admin-Kontos ins Container-Log (CasaOS: App → *Logs*). Link öffnen, Admin anlegen. Das Admin-Dashboard liegt unter `https://finanzen.lennieammann.ch/_/`.
5. **Backup:** Im Dashboard unter *Settings → Backups* ein tägliches automatisches Backup einschalten.

## Lokal testen

```bash
docker build -t myfinance-server server
docker run --rm -p 8090:8090 myfinance-server
```
