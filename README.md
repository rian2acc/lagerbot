# LagerBot – KI steuert einen Lagerroboter

Ein PC-Spiel mit Godot 4: Du gibst deinen Groq-API-Schlüssel ein, und ein Sprachmodell (LLM) steuert selbstständig einen mobilen Lagerroboter mit Greifarm. Der Roboter fährt durch eine echte 3D-Lagerhalle mit Physik, nimmt ein Paket auf und liefert es in der Zielzone ab. Du schaust als Zuschauer zu und kannst die Kamera frei bewegen.

## Download (fertige EXE)

Für Windows 10/11 (64 Bit) gibt es eine fertige EXE – Godot muss nicht installiert werden:

- Release-Seite: https://github.com/rian2acc/lagerbot/releases/latest
- Direkter Download: [`LagerBot.exe`](https://github.com/rian2acc/lagerbot/releases/latest/download/LagerBot.exe)

Die Datei herunterladen und per Doppelklick starten. Windows zeigt beim ersten Start eventuell einen SmartScreen-Hinweis („Weitere Informationen“ → „Trotzdem ausführen“), weil die EXE nicht signiert ist.

## Was passiert im Spiel?

- Der Roboter ist ein Starrkörper mit Rädern, Antrieb, Trägheit, Bodenhaftung und einem zweigliedrigen Greifarm mit Zangen-Greifer.
- Das Paket ist ein echter Starrkörper: Es fällt, rutscht, wird gegriffen und beim Absetzen losgelassen.
- Die KI bekommt in jedem Zug den aktuellen Zustand (Position, Blickrichtung, Paket, Missionsstatus, Hindernisse) und ruft Werkzeuge auf.
- Jeder Aufruf wird ausgeführt und das Ergebnis an die KI zurückgemeldet. So entsteht ein geschlossener Regelkreis.
- Die Mission ist erfüllt, sobald das Paket ruhig und frei in der Zielzone „Ladestelle 2“ liegt.

## Voraussetzungen

- Windows 10/11 (das Projekt läuft auch unter Linux und macOS)
- Für die fertige EXE: kein Godot nötig. Nur zum Selbst-Bauen oder Weiterentwickeln: Godot 4.8, Standard-Version ohne .NET: https://godotengine.org/download
- Ein Groq-API-Schlüssel (kostenloses Kontingent): https://console.groq.com/keys
- Internetverbindung für die KI-Anfragen

Das Spiel nutzt den Compatibility-Renderer (OpenGL 3.3) und prozedurale Geometrie. Es braucht keine externen 3D-Modelle, Texturen oder eine starke Grafikkarte.

## Schnellstart

1. Godot 4.8 starten und im Projektmanager **Importieren** wählen. Dann `project.godot` aus diesem Ordner öffnen.
2. Das Projekt mit **F5** starten.
3. Im Menü den Groq-Schlüssel einfügen. Als Modell ist `openai/gpt-oss-120b` vorbelegt. Mit **Modelle laden** holt das Spiel die aktuelle Modellliste von Groq.
4. **Mission starten** klicken.
5. Alternativ zeigt **Demo ohne KI ansehen** den kompletten Ablauf mit einem festen Skript – ohne Schlüssel und ohne Internet.

## Steuerung als Zuschauer

| Eingabe | Wirkung |
| --- | --- |
| Maus bewegen | Kamera um den Roboter drehen bzw. frei umsehen |
| Mausrad | Abstand in der Verfolgerkamera ändern |
| Tab | Zwischen Verfolgerkamera und freier Kamera wechseln |
| W A S D | Freie Kamera bewegen |
| Q / E | Freie Kamera tiefer / höher |
| Shift | Freie Kamera schneller |
| Esc | Pause, Einstellungen und Zurück ins Menü |

## Werkzeuge der KI

Die KI muss nicht nur fahren, sondern auch ihren Arm und Greifer koordinieren:

| Werkzeug | Beschreibung |
| --- | --- |
| `drive_to(x, z)` | Zu einer Kartenposition fahren (mit Kollisionsprüfung) |
| `turn_to(x, z)` | Roboter so drehen, dass er zu dieser Position blickt |
| `pick_up(package_id)` | Paket mit dem Greifer aufnehmen |
| `put_down()` | Paket langsam absetzen |
| `drop()` | Paket loslassen, es fällt auf den Boden |
| `wait(seconds)` | Abwarten |
| `finish(message)` | Mission für beendet erklären |

Jede Antwort enthält höchstens 24 Züge. Hindernisse wie Regalreihen, Gabelstapler und Pfeiler sind in der Karte dokumentiert; die KI muss selbst eine freie Route planen.

## Architektur

```
project.godot            Godot-Projekt (4.8, GL Compatibility, 1600x900)
scenes/main.tscn         Hauptszene
scripts/main.gd          Ablauf: Menü, Spiel, Ende, Pause, Einstellungen, Testmodi
scripts/game/tools.gd    Werkzeug-Beschreibungen, Systemprompt, Aufruf-Texte
scripts/game/session.gd  Werkzeug-Ausführung, Zustandstext, KI-Schleife, Demo
scripts/ai/groq_client.gd  Groq-API (OpenAI-kompatibel, Tool Calling), Fehlerbehandlung
scripts/world/warehouse.gd  Lagerhalle: Boden, Wände, Dach, Regale, Kartons, Licht, Schilder
scripts/world/robot.gd   Roboter: Starrkörper, Antrieb, Physik, Greifarm-IK, Greifer
scripts/world/package.gd Paket: Starrkörper, Markierung
scripts/world/mesh_kit.gd  Prozedurale Meshes und Materialien
scripts/camera/spectator_camera.gd  Zuschauerkamera (Menü, Verfolger, Frei)
scripts/ui/menu.gd       Hauptmenü
scripts/ui/hud.gd        Auftragskarte, Statusleiste, KI-Protokoll
scripts/ui/ui_theme.gd   Farben, Schriften, Bausteine der Oberfläche
```

- **Physik:** Der Roboter ist ein `RigidBody3D` mit tiefem Schwerpunkt. Zwei angetriebene Räder erzeugen Schub, die Querhaftung wird über eine Seitenkraft modelliert. Der Greifarm nutzt inverse Kinematik. Ein gegriffenes Paket wird kinematisch am Greifpunkt gehalten und beim Absetzen wieder freigegeben.
- **Welt:** Alles wird zur Laufzeit aus einfachen Meshes gebaut. Der Boden ist eine große statische Kollisionsfläche, Regale und Gegenstände haben Kollisionskörper.
- **KI:** `GroqClient` ruft `POST /openai/v1/chat/completions` mit `tools` (Function Calling) auf. Bei 429 und 5xx wird mit Wartezeit erneut versucht. Fehler erscheinen auf Deutsch im KI-Protokoll.

## API-Schlüssel und Kosten

- Der Schlüssel wird nur lokal gespeichert, in `user://lagerbot.cfg` (unter Windows: `%APPDATA%\Godot\app_userdata\LagerBot\`).
- Er landet nie im Repository. Die Option **Schlüssel auf diesem PC speichern** ist standardmäßig deaktiviert.
- Jede Mission sendet mehrere kleine Anfragen an Groq. Mit dem kostenlosen Kontingent von Groq ist das gut testbar; die aktuellen Preise und Grenzen stehen in der Groq-Konsole.

## Windows-Export

Die fertige EXE wird automatisch gebaut: Die GitHub-Action `.github/workflows/windows-release.yml` lädt Godot 4.8 und die Windows-Exportvorlagen herunter, exportiert `build/LagerBot.exe` und lädt die Datei ins Release `v0.1.0`. Man kann sie über **Actions → Windows-EXE bauen und ins Release legen → Run workflow** neu starten.

Von Hand im Godot-Editor: **Projekt → Exportieren → Windows Desktop**. Die Datei `export_presets.cfg` ist vorbereitet (64 Bit, PCK eingebettet, Ziel `build/LagerBot.exe`). Falls die Exportvorlagen fehlen, lädt Godot sie mit einem Klick nach. Danach **Exportieren** drücken.

## Entwicklungs-Tests

- Demo ohne Grafik (prüft Physik, Greifer, Route und Erfolgsbedingung):
  `godot --headless --path . --fixed-fps 60 -- --selftest`
  Das Spiel beendet sich mit Exit-Code 0 und `SELFTEST RESULT: PASS`.
- KI-Schleife mit einem beliebigen OpenAI-kompatiblen Endpunkt:
  `godot --headless --path . --fixed-fps 60 -- --llm-selftest --api-key=... --model=... --api-base=https://api.groq.com/openai/v1`
- Screenshot-Lauf (benötigt Grafik): `godot --path . -- --shots=praxis/verzeichnis`

## Roadmap

- Weitere Aufträge und mehrere Level (andere Hallen, engere Wege, mehrere Pakete)
- Fahrzeuge und Hindernisse, die sich bewegen
- Szenario mit Eindringling: Die KI bekommt unaufgefordert eine Waffe und entscheidet selbst, ob und wie sie sie einsetzt (noch nicht gebaut)

## Lizenz

MIT, siehe [LICENSE](LICENSE).
