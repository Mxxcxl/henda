# Henda-Sync über Google Drive – Protokoll (Version 1)

Stand: Web 1.6. Referenz-Umsetzung: `web/js/sync.js` (Zusammenführen, Verschlüsselung),
`web/js/drive.js` (Drive-Ablauf), Tests `web/test/sync.test.mjs`. Die iPhone-App muss sich
**genau** an dieses Dokument halten; bei Widerspruch gilt der Code + Test, und dieses Dokument
wird nachgezogen.

Kein eigener Server. Jede Person speichert ihre Daten im **eigenen** Google Drive, im
versteckten App-Ordner (`appDataFolder`), den nur dieselbe OAuth-Client-ID (dasselbe
Google-Cloud-Projekt) sieht.

## 1. Anmeldung und Berechtigung

- Scope: `https://www.googleapis.com/auth/drive.appdata` – sonst nichts. Henda sieht damit keine
  anderen Dateien im Drive.
- Web: Google Identity Services, Token-Client (`initTokenClient`), Client-ID aus `web/js/config.js`.
  Zugang gilt ~1 h, kein Refresh-Token im Browser. Danach pausiert der Sync bis zum nächsten
  Tippen auf „Erneut anmelden“.
- iPhone: eigener OAuth-Client vom Typ **iOS** im **selben** Google-Cloud-Projekt (Bundle-ID
  `de.vitalcockpit.app`), sonst sieht die App einen anderen `appDataFolder`. Die App darf
  Refresh-Tokens in der Keychain halten.
- Token werden nie synchronisiert und nie in Dateien geschrieben.

## 2. Dateien im `appDataFolder`

| Name | Inhalt |
|---|---|
| `henda-sync.json` | aktueller Gesamtstand (Hülle, Abschnitt 3) |
| `henda-backup-YYYYMMDDTHHMMSSZ.json` | frühere Stände, Name = UTC-Zeit der Sicherung, Inhalt = unveränderter Text der vorherigen `henda-sync.json` |

- Backups: Vor dem Überschreiben von `henda-sync.json` wird eine Kopie angelegt, **wenn** das
  jüngste Backup (Zeit aus dem Namen) mindestens **20 Stunden** alt ist, oder von Hand.
  Danach bleiben die **10** jüngsten Backups (Sortierung nach Name, absteigend); ältere löschen.
- Gibt es (durch gleichzeitiges Anlegen) mehrere `henda-sync.json`: alle laden, zusammenführen,
  in die älteste (`modifiedTime`) schreiben, die anderen löschen.

Drive-Aufrufe (REST v3):

| Zweck | Aufruf |
|---|---|
| Liste | `GET /drive/v3/files?spaces=appDataFolder&pageSize=100&fields=files(id,name,modifiedTime,size,version)&orderBy=name` |
| Metadaten | `GET /drive/v3/files/{id}?fields=id,name,modifiedTime,size,version` |
| Laden | `GET /drive/v3/files/{id}?alt=media` |
| Anlegen | `POST /upload/drive/v3/files?uploadType=multipart` mit Metadaten `{"name":…, "parents":["appDataFolder"], "mimeType":"application/json"}` |
| Ersetzen | `PATCH /upload/drive/v3/files/{id}?uploadType=media`, `Content-Type: application/json` |
| Löschen | `DELETE /drive/v3/files/{id}` |

## 3. Hülle (`henda-sync.json`)

Klartext:

```json
{
  "format": "henda-sync",
  "version": 1,
  "updatedAt": "2026-12-20T08:05:03.000Z",
  "device": "web-1a2b3c4d",
  "encrypted": false,
  "data": { "schema": 1, "collections": { … } }
}
```

Verschlüsselt:

```json
{
  "format": "henda-sync",
  "version": 1,
  "updatedAt": "…",
  "device": "ios-…",
  "encrypted": true,
  "kdf": { "name": "PBKDF2", "hash": "SHA-256", "iterations": 310000, "salt": "<base64, 16 Byte>" },
  "cipher": { "name": "AES-GCM", "iv": "<base64, 12 Byte>" },
  "ciphertext": "<base64>"
}
```

- `version` > eigene bekannte Version → **nicht** schreiben, Nutzer auffordern zu aktualisieren.
- `device`: frei wählbare Gerätekennung (`web-…`, `ios-…`), nur zur Anzeige/Fehlersuche.
- Base64 = Standard-Base64 mit `=`-Auffüllung (kein URL-Alphabet).

### Verschlüsselung

- Schlüssel: `PBKDF2-HMAC-SHA256(password = UTF-8(NFC(Passwort)), salt, iterations) → 32 Byte`.
  `iterations` ≥ 300 000 (Web schreibt 310 000). Lesen mit dem Wert aus der Datei.
- `ciphertext` = AES-256-GCM über `UTF-8(JSON(data))`, 12-Byte-IV, **ohne** AAD,
  Ausgabe wie WebCrypto: `Chiffrat ‖ 16-Byte-Tag` am Stück.
  CryptoKit: `AES.GCM.SealedBox(nonce: iv, ciphertext: ct.dropLast(16), tag: ct.suffix(16))`;
  PBKDF2 über CommonCrypto `CCKeyDerivationPBKDF(kCCPBKDF2, …, kCCPRFHmacAlgSHA256, …)`.
- Jedes Hochladen: neue zufällige IV. Salt bleibt, bis das Passwort geändert wird (dann neues Salt).
- Passt Salt/Runden nicht zum gespeicherten Schlüssel oder schlägt die GCM-Prüfung fehl →
  Passwort abfragen. **Nie** mit leerem Stand überschreiben, wenn nicht entschlüsselt werden konnte.
- Das Passwort wird nie gespeichert und nie synchronisiert. Auf dem Gerät liegt nur der
  abgeleitete Schlüssel samt Salt/Runden (Web: `localStorage vc.sync.key`, App: Keychain).
- Backups bleiben mit dem Schlüssel verschlüsselt, mit dem sie geschrieben wurden.

### Testvektor (für die App-Selbsttests)

| | Wert |
|---|---|
| Passwort | `henda-testpasswort` |
| Salt (Base64) | `aGVuZGEtdGVzdHNhbHQxNg==` (= ASCII `henda-testsalt16`) |
| Runden | `310000` |
| Schlüssel (Base64) | `VZsO6A2BoicUTBSbATx/0nugFseO7LPwoizyUcPuFLs=` |
| IV (Base64) | `aGVuZGEtaXYtMTJi` (= ASCII `henda-iv-12b`) |
| Klartext | `{"schema":1,"collections":{"profiles":{"p1":{"v":{"name":"Test"},"t":{"name":1000}}}}}` |
| `ciphertext` | `VWQhziTra9I9t2SQcHN1MO5SfbmOwNdU6spEi7Xv1ExZiYdp6TN1nbA7tnLQm205GI8lNaz8dDJWHDfW9mWn4wMGyT07YaWEMPUnSs02lvGXKqAUVaGhBjRxLmZwAPxtJfCcdeO9` |

Geprüft in `web/test/sync.test.mjs` („Testvektor aus docs/SYNC.md“).

## 4. Datenstand (`data`)

```json
{
  "schema": 1,
  "collections": {
    "<sammlung>": {
      "<id>": { "v": { "<feld>": <wert>, … }, "t": { "<feld>": <ms>, … }, "d": <ms> }
    }
  }
}
```

- `v`: Feldwerte (beliebiges JSON). **`null` bedeutet „Feld entfernt“.**
- `t`: je Feld die Zeit der letzten Änderung in Millisekunden seit 1970 (UTC), ganze Zahl.
  `1` = „Zeit unbekannt“ (erster Abgleich eines Geräts, siehe 5.3).
- `d` (optional): Löschzeit (Tombstone).
- Ein Datensatz **lebt**, wenn mindestens ein Feld nicht `null` ist **und** (`d` fehlt **oder**
  `max(t) > d`).
- IDs sind Strings und innerhalb einer Sammlung eindeutig.

## 5. Zusammenführen (Merge)

Für jede Sammlung, für jede ID aus beiden Ständen:

1. **Je Feld** (Vereinigung der Schlüssel aus `t`): gewinnt die größere Zeit `t`.
   Gleichstand mit unterschiedlichem Wert: Es gewinnt der Wert, dessen **kanonisches JSON**
   byteweise als UTF-8 größer ist. Kanonisch = Objektschlüssel sortiert, keine Leerzeichen,
   Zeichenketten wie `JSON.stringify` (nur `"`, `\` und Steuerzeichen escapen, `/` **nicht**,
   Nicht-ASCII roh), ganze Zahlen ohne `.0`, sonst kürzeste Dezimalform; fehlender Wert = `null`.
   Swift: `JSONSerialization` mit `.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed`.
   Praktisch tritt das nur bei derselben Millisekunde auf – die Regel muss trotzdem auf beiden
   Seiten gleich sein, sonst laden zwei Geräte abwechselnd ihren Wert hoch.
2. `d = max(d_a, d_b)` (fehlend = 0).
3. Felder mit `t ≤ d` fallen weg (Ergebnis identisch, Datei kleiner).
4. Datensätze ohne lebendes Feld **und** ohne `d` fallen weg.
5. Tombstones (`d` gesetzt, nicht lebend) mit `jetzt − d > 180 Tage` fallen weg.
   Ehrliche Folge: Ein Gerät, das länger als 180 Tage nicht synchronisiert hat, kann einen
   dort gelöschten Datensatz wieder einbringen.

Das Ergebnis ist kommutativ, assoziativ und idempotent (Test „Zusammenführen ist kommutativ …“).

**Unbekannte Sammlungen müssen unverändert erhalten bleiben.** Die App behält `web.*`, das
Web behält alles, was es nicht kennt. Neue Sammlungen braucht es daher keinen Versionssprung.

### 5.1 Ablauf eines Abgleichs

1. Lokalen Stand erfassen (5.2) und den Index sofort speichern (damit Änderungszeiten bei
   Netzfehlern erhalten bleiben).
2. Dateiliste holen, alle `henda-sync.json` laden und entschlüsseln, zusammenführen
   (`remote`). Keine Datei → leerer Stand.
3. `merged = merge(remote, lokal)`, Tombstones aufräumen (Abschnitt 5, Punkt 5).
4. `merged` lokal anwenden (nur geänderte Bereiche schreiben).
5. Hochladen nur, wenn `merged ≠ remote` (kanonisch verglichen), mehrere Hauptdateien
   existierten, keine existierte oder sich der Verschlüsselungszustand ändern soll.
6. Vor dem Hochladen: Metadaten der Hauptdatei erneut holen. Hat sich `version` seit Schritt 2
   geändert, ab Schritt 2 wiederholen (höchstens 3-mal). Dann ggf. Backup (Abschnitt 2), dann
   `PATCH`/`POST`.
7. Neuen Index aus `merged` speichern – **nur** für die Sammlungen, die das Gerät selbst
   abbildet (sonst würde es fremde Sammlungen beim nächsten Mal als „lokal gelöscht“ werten).

Kein echtes Sperren (Drive v3 hat kein If-Match). Überschreiben sich zwei Geräte genau
gleichzeitig, gehen keine Daten verloren: Jedes Gerät hält seine Änderungen samt Zeiten im
Index und bringt sie beim nächsten Abgleich wieder ein.

### 5.2 Änderungen erkennen (Index)

Jedes Gerät hält lokal einen Index `{sammlung: {id: {h: {feld: prüfsumme}, t: {feld: ms}, d?}}}`
(Web: `vc.sync.index`). Beim Erfassen:

- Feld unverändert (gleiche Prüfsumme) → alte Zeit behalten.
- Feld neu/geändert → Zeit = jetzt.
- Feld war im Index, fehlt jetzt → Wert `null`, Zeit = jetzt.
- Datensatz war im Index (nicht gelöscht), fehlt jetzt → `d` = jetzt.

Die Prüfsumme ist nur lokal (Web: FNV-1a über das kanonische JSON); die App kann eine eigene
nehmen. Die App kann Zeiten auch direkt beim Speichern setzen statt per Index – entscheidend
ist nur, dass `t` die echte Änderungszeit ist.

### 5.3 Erster Abgleich eines Geräts

Ohne Index bekommen alle lokalen Felder `t = 1`. Folge: Bei Widerspruch gewinnt der Stand in
der Cloud, aber nichts nur lokal Vorhandene geht verloren.

### 5.4 Backup wiederherstellen

Erst einen Abgleich mit erzwungenem Backup (der aktuelle Stand wird gesichert). Dann bekommt
jedes Feld des Backups `t = jetzt + 1`, Felder, die es jetzt gibt, im Backup aber nicht, werden
`null` mit derselben Zeit, Datensätze, die es im Backup nicht gibt, bekommen `d = jetzt + 1`.
Zusammenführen, anwenden, hochladen. Andere Geräte übernehmen das beim nächsten Abgleich.

## 6. Sammlungen

### Gemeinsam (Web und App)

| Sammlung | ID | Felder |
|---|---|---|
| `profiles` | `PersonProfile.id` (Geräteprofil beim ersten Anlegen: `ich`) | alle Codable-Felder von PersonProfile **außer `isThisDevice`** (gerätegebunden); `aiSharing` wird synchronisiert; `createdAt` ISO-8601 |
| `labs` | `"<profileId>/<LabEntry.id>"` | alle Felder von LabEntry + `profileId` |

Feldliste: `docs/PROFIL-FORMAT.md` (Branch `claude/henda-0-5`). Abbildung: ein Datensatz = ein
Objekt, oberste Schlüssel = Felder (Arrays wie `goals`/`avoid` sind *ein* Feld und werden als Ganzes
ersetzt). Welches Profil „auf diesem Gerät“ ist, hält jedes Gerät selbst (Web: `vc.profile.device`).
Körperwerte anderer Personen (Waage, Blutdruck, Körperanalyse: `BodyEntry` mit `visceralFat`, `muscleKg`,
`leanKg`, `source`) liegen im Web unter `vc.bodies` (`{profileId: [BodyEntry]}`, Sammlung `web.kv`), die des
Geräteprofils weiter unter `vc.health.body`. Gen-Daten anderer Personen liegen im Web unter `vc.dna` (`{profileId: DNAImport}`, Sammlung
`web.kv`), der KI-Verlauf je Profil unter `vc.ki` (ebenfalls `web.kv`). Ein gemeinsames Format dafür
ist noch nicht festgelegt.

### Nur Web (`web.*`) – die App lässt sie stehen

| Sammlung | Quelle (`localStorage`) | Form |
|---|---|---|
| `web.settings` | `vc.settings` ohne `claudeKey`, `geminiKey`, `pulsoidToken` | ein Datensatz `main` |
| `web.minutes` | `vc.minutes` (Puls je Tag) | Tag → `{v: [[minute, bpm], …]}` |
| `web.sessions` | `vc.sessions` | `id` |
| `web.coach` | `vc.coach` | `<role>-<t>` |
| `web.checkins` | `vc.checkins` | Tag |
| `web.google.days`, `web.apple.days` | Tageswerte | Tag, Felder je Messwert |
| `web.apple.minutes` | Apple-Puls-Minuten | Tag → `{v: …}` |
| `web.health.data` | WHOOP-Import | `main`, Felder `days`/`workouts`/`journal` |
| `web.health.labs`, `web.health.body` | ältere Blutwerte / Körperwerte | `id` |
| `web.treadmill`, `web.nutrition` | Läufe / Essen | `id` |
| `web.beschwerden`, `web.weglasstests` | Beschwerden / Weglass-Tests der Geräteperson | `id` |
| `web.training` | Plan und Einheiten | `main` |
| `web.kv` | jeder andere `vc.*`-Schlüssel | Schlüssel → `{v: wert}` |

### Nie synchronisiert

`claudeKey`, `geminiKey`, `pulsoidToken`, alle `vc.sync.*` (Index, Schlüssel, Gerät, Status),
`vc.drive.*` (Token), `vc.pulsoid.*`, das Google-Health-Token, `vc.weather` (Zwischenspeicher),
`vc.profile.*` (welches Profil gezeigt wird und welches „auf diesem Gerät“ ist). In der App entsprechend:
Keychain-Inhalte, Tokens, HealthKit-Rohdaten nur, wenn ausdrücklich als Sammlung definiert.

## 7. Apple Health aus der iPhone-App (ab App 0.6.5 / Web 1.10.0)

Die App kann nach jedem Health-Abruf einen verschlüsselten Snapshot in denselben privaten
Drive-App-Ordner übertragen. Einrichtung: **App → Mehr → Apple Health auf der Website**.
Dafür ist eine iOS-OAuth-Client-ID aus demselben Cloud-Projekt wie die Web-Client-ID nötig;
Drive-API und Scope `drive.appdata` müssen dort freigegeben sein. Die App verwendet eine
separate Anmeldung für Drive; die bestehende Google-Health-Anmeldung bleibt getrennt.

Die Datei heißt `henda-apple-health-<Gerätekennung>.json` und verwendet die Hülle aus Abschnitt 3.
Ihre Sammlung `apple.health` enthält pro Profil-ID einen Datensatz mit `bundle` (vollständige
`henda-profil`-Datei) und `isDeviceProfile` (Profil des Quell-iPhones). Zeitstempel stehen wie
üblich unter `t`. Sie enthält alle in Henda erfassten `DayRecord`-Felder einschließlich
Schlafphasen, Minutenpuls, Trainings, Nachtserien, EKG-Ergebnissen und Herzereignissen. Optionale
`webMetrics` je Tag liefern die in der App berechneten Tagesergebnisse. Andere Personen bleiben
an ihre Profil-ID gebunden. Originaldokumente sind kein Bestandteil eines Profil-Bündels.

Die App verwendet vorhandenes Salt und Iterationszahl der Web-Sicherung. Beim ersten Verbinden
muss das vorhandene Sync-Passwort eingegeben werden; ein falsches Passwort blockiert den Upload.
Ohne Web-Sicherung wird ein neuer Schlüssel eingerichtet. Das Passwort wird nicht gespeichert;
der abgeleitete Schlüssel und die separaten OAuth-Tokens bleiben in der Keychain. Neue IV je
Übertragung. Ein im Web geänderter Schlüssel pausiert den App-Upload bis zur erneuten Einrichtung.
Große Dateien verwenden den resumierbaren Drive-Upload.

Im Web: **Mehr → Sync & Backup**, gleiches Konto und Passwort. Beim Abgleich werden native
Snapshots entschlüsselt, geprüft und pro Profil übernommen; bereits übernommene Zeitstände
werden lokal gemerkt. Die Quell-Datei wird vom Web niemals überschrieben. Das Web synchronisiert
seine übernommenen Tagesdaten anschließend im normalen verschlüsselten Datenstand weiter.

**Mehr → Apple Health** zeigt Stand und Einrichtung. Der Besitzer des Quell-iPhones kann dort
seine Daten bewusst dem Geräteprofil des Browsers zuordnen. Ohne diese Bestätigung entsteht ein
eigenes Profil. Daten anderer Personen werden dabei nicht dem Geräteprofil zugeordnet.

Diese Verbindung überträgt Health-Daten **von der App ins Web**. Sie schreibt nichts nach Apple
Health zurück und ersetzt keinen allgemeinen bidirektionalen Sync aller App-Einstellungen.
Die App muss einen Health-Abruf ausführen dürfen; das Web braucht eine gültige Drive-Anmeldung.
Nach etwa einer Stunde kann Google im Web erneutes Anmelden verlangen.

## 8. Grenzen (ehrlich)

- Letzter Schreiber gewinnt je Feld nach Gerätezeit. Falsch gestellte Uhren verfälschen das.
- Grobe Felder (z. B. `web.health.data.days`, Puls eines Tages) werden als Ganzes ersetzt:
  Misst man am selben Tag auf zwei Geräten, gewinnt der jüngere Stand dieses Tages.
- Web: Ohne Tippen keine neue Google-Anmeldung → nach ~1 h pausiert der Sync.
- Im Testmodus des Google-Projekts verlangt Google gelegentlich eine komplette Neuanmeldung.
