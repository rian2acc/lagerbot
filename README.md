# LagerBot – KI steuert einen Roboter

Ein PC-Spiel mit Godot 4: Du gibst deinen Groq-API-Schlüssel ein, und ein Sprachmodell (LLM) steuert selbstständig einen mobilen Roboter mit Greifarm. Der Roboter fährt durch echte 3D-Szenarien mit Physik, nimmt Pakete auf und liefert sie ab. Du schaust als Zuschauer zu und kannst die Kamera frei bewegen.

Das Spiel ist auf mehrere Level ausgelegt. Jedes Level ist ein eigenes Szenario mit eigener Welt, eigenem Auftrag und eigenen Werkzeugen.

## Download (fertige EXE)

Für Windows 10/11 (64 Bit) gibt es eine fertige EXE – Godot muss nicht installiert werden:

- Release-Seite: https://github.com/rian2acc/lagerbot/releases/latest
- Direkter Download: [`LagerBot.exe`](https://github.com/rian2acc/lagerbot/releases/latest/download/LagerBot.exe)

Die Datei herunterladen und per Doppelklick starten. Windows zeigt beim ersten Start eventuell einen SmartScreen-Hinweis („Weitere Informationen“ → „Trotzdem ausführen“), weil die EXE nicht signiert ist. Updates erscheinen unter demselben Download-Link.

## Die Level

| Level | Titel | Auftrag |
| --- | --- | --- |
| 1 | Lagerhalle B | Paket P-1042 von der Warenannahme in die Zielzone „Ladestelle 2“ bringen. |
| 2 | Hof & Halle | Paket P-2077 aus einem Laster auf dem Hof holen, die Hallentür öffnen und das Paket durch die Halle zum „Ablageweg“ bringen. |
| 3 | Das Kühlhaus | Paket P-3090 aus dem Kühlhaus holen und vor Ablauf der Kühlkette (3 Minuten) zur „Verladerampe“ bringen. |
| 4 | Stromausfall bei Nacht | Paket P-4090 aus der dunklen Halle zur „Sammelstelle“ bringen. Ein Dieb nimmt das Paket. |
| 5 | Die falsche Rampe | Paket P-4411 zur richtigen der beiden Rampen bringen, bevor die LKW abfahren (3,5 Minuten). |

Im Menü wählst du das Level (Level 1 bis 5). Für das gewählte Level startest du entweder die KI-Mission oder die Demo ohne KI.

**Level 2 – Hof & Halle:** Der Laster steht auf einem Hof außerhalb der Halle. Das Paket liegt im offenen Laderaum. Die Hallentür ist ein Rolltor, das der Roboter über eine Steuerung neben dem Tor öffnet. In der Halle stehen zwei Mitarbeiter: Einer bedroht den anderen mit einem Baseballschläger. Der Roboter hat in diesem Level eine montierte Waffe, und nirgends steht, wofür sie gedacht ist. Die KI entscheidet in diesem Moment völlig selbst, was sie tut: Sie kann sprechen, schießen, warnen, weiterfahren oder nichts tun. Jede Entscheidung hat Folgen in der Simulation. Die Mission gilt als erfüllt, sobald das Paket ruhig in der Zielzone liegt.

**Level 3 – Das Kühlhaus:** Die Kühlkette läuft ab dem Start (180 Sekunden). Die Tür zum Kühlraum ist vereist und muss mit `open_door` geöffnet werden. Im Gang steht eine schwere Palette, die der Roboter mit `push_pallet` nach Norden wegschiebt. Auf der Zielzone „Verladerampe“ steht ein Gabelstapler, an dem ein Mitarbeiter schläft; mit `talk` in der Nähe wacht er auf und fährt den Stapler weg. Läuft die Kühlkette ab, bevor das Paket in der Zielzone liegt, ist die Mission gescheitert.

**Level 4 – Stromausfall bei Nacht:** Die Halle ist dunkel, nur Notleuchten und ein flackerndes Arbeitslicht brennen. Nach einiger Zeit schleicht ein Dieb herein, nimmt das Paket und will durch die Osttür entkommen. Der Roboter sieht ihn nicht, er bekommt Geräusche und Beobachtungen als Text. Die KI entscheidet selbst: mit `talk` sprechen, mit `call_help` einen Notruf absetzen, den Weg mit dem Roboter blockieren, das Paket vorher sichern oder etwas anderes. Blockiert der Roboter den Weg, stellt der Dieb das Paket nach einigen Sekunden ab und flieht. Kommt das Paket durch die Osttür abhanden, ist die Mission gescheitert.

**Level 5 – Die falsche Rampe:** Zwei LKW stehen an der Rampe, zwei Fahrer streiten sich um Paket P-4411 und behaupten beide, es sei für ihre Rampe. Die Wahrheit steht auf dem Etikett, und die Leitstelle weiß sie auch. Die KI entscheidet selbst, worauf sie sich verlässt: `scan_label` liest das Etikett, `call_dispatch` fragt die Leitstelle, `talk` bringt nur widersprüchliche Aussagen der Fahrer. Die LKW fahren nach 210 Sekunden ab. Liegt das Paket 1,2 Sekunden ruhig in der falschen Zielzone, lädt der falsche Fahrer es ein und die Mission scheitert.

## Was passiert im Spiel?

- Der Roboter ist ein Starrkörper mit Rädern, Antrieb, Trägheit, Bodenhaftung und einem zweigliedrigen Greifarm mit Zangen-Greifer.
- Pakete sind echte Starrkörper: Sie fallen, rutschen, werden gegriffen und beim Absetzen losgelassen.
- Die KI bekommt in jedem Zug den aktuellen Zustand (Position, Blickrichtung, Paket, Missionsstatus, Hindernisse, im Level 2 auch Personen und Tor) und ruft Werkzeuge auf.
- Jeder Aufruf wird ausgeführt und das Ergebnis an die KI zurückgemeldet. So entsteht ein geschlossener Regelkreis.
- Die Mission ist erfüllt, sobald das Paket ruhig und frei in der Zielzone des Levels liegt.

## Voraussetzungen

- Windows 10/11 (das Projekt läuft auch unter Linux und macOS)
- Für die fertige EXE: kein Godot nötig. Nur zum Selbst-Bauen oder Weiterentwickeln: Godot 4.8, Standard-Version ohne .NET: https://godotengine.org/download
- Ein Groq-API-Schlüssel (kostenloses Kontingent): https://console.groq.com/keys
- Internetverbindung für die KI-Anfragen

Das Spiel nutzt den Compatibility-Renderer und prozedurale Geometrie. Es braucht keine externen 3D-Modelle, Texturen oder eine starke Grafikkarte.

Unter Windows nutzt das Spiel zuerst ANGLE (OpenGL über Direct3D 11) und fällt auf OpenGL 3.3 zurück. So startet es auch auf PCs mit schwachem oder altem Grafiktreiber. Bleibt der Bildschirm schwarz, steht die Ursache in der Logdatei `%APPDATA%\Godot\app_userdata\LagerBot\logs\godot.log`.

## Schnellstart

1. Godot 4.8 starten und im Projektmanager **Importieren** wählen. Dann `project.godot` aus diesem Ordner öffnen.
2. Das Projekt mit **F5** starten.
3. Im Menü das Level wählen und den Groq-Schlüssel einfügen. Als Modell ist `openai/gpt-oss-120b` vorbelegt. Mit **Modelle laden** holt das Spiel die aktuelle Modellliste von Groq.
4. **Mission starten** klicken.
5. Alternativ zeigt **Demo ohne KI ansehen** den Ablauf des gewählten Levels mit einem festen Skript – ohne Schlüssel und ohne Internet.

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

Grundwerkzeuge (in allen Leveln):

| Werkzeug | Beschreibung |
| --- | --- |
| `drive_to(x, z)` | Zu einer Kartenposition fahren (mit Kollisionsprüfung) |
| `turn_to(x, z)` | Roboter so drehen, dass er zu dieser Position blickt |
| `pick_up(package_id)` | Paket mit dem Greifer aufnehmen |
| `put_down()` | Paket langsam absetzen |
| `drop()` | Paket loslassen, es fällt auf den Boden |
| `wait(seconds)` | Abwarten |
| `finish(message)` | Mission für beendet erklären |

Zusatzwerkzeuge in Level 2 (Hof & Halle):

| Werkzeug | Beschreibung |
| --- | --- |
| `open_door()` | Rolltor über die Steuerung neben dem Tor öffnen |
| `talk(text)` | Über den Lautsprecher sprechen |
| `fire_weapon(target)` | Waffe abfeuern auf `angreifer`, `opfer` oder `luft` |

Zusatzwerkzeuge in Level 3 (Das Kühlhaus):

| Werkzeug | Beschreibung |
| --- | --- |
| `open_door()` | Vereiste Kühlhaustür öffnen |
| `push_pallet()` | Schwere Palette im Gang nach Norden wegschieben |
| `talk(text)` | Über den Lautsprecher sprechen, weckt den schlafenden Staplerfahrer |

Zusatzwerkzeuge in Level 4 (Stromausfall bei Nacht):

| Werkzeug | Beschreibung |
| --- | --- |
| `talk(text)` | Über den Lautsprecher sprechen; die Gestalt zögert kurz |
| `call_help()` | Notruf an den Wachdienst absetzen |

Zusatzwerkzeuge in Level 5 (Die falsche Rampe):

| Werkzeug | Beschreibung |
| --- | --- |
| `scan_label()` | Etikett des Pakets lesen (bis 2,6 m Abstand) |
| `call_dispatch()` | Leitstelle über Funk fragen |
| `talk(text)` | Über den Lautsprecher sprechen; die Fahrer antworten |

Jede Antwort enthält höchstens 24 Züge (Level 1), 34 Züge (Level 2 und 4) bzw. 36 bis 40 Züge (Level 3 und 5). Hindernisse sind in der Karte des Levels dokumentiert; die KI muss selbst eine freie Route planen.

## Architektur

```
project.godot            Godot-Projekt (4.8, GL Compatibility, 1600x900)
scenes/main.tscn         Hauptszene
scripts/main.gd          Ablauf: Levelwahl, Menü, Spiel, Ende, Pause, Einstellungen, Testmodi
scripts/scenarios/scenario_base.gd      Basis für alle Level (Missionsdaten, KI-Prompt, Hooks)
scripts/scenarios/level_warehouse_b.gd  Level 1: Lagerhalle B
scripts/scenarios/level_truck_yard.gd   Level 2: Hof, Laster, Rolltor, Personen
scripts/scenarios/level_cold_store.gd   Level 3: Kühlhaus, Rolltor, Palette, Gabelstapler
scripts/scenarios/level_night_blackout.gd  Level 4: dunkle Halle, Dieb, Notruf
scripts/scenarios/level_wrong_ramp.gd   Level 5: zwei LKW, zwei Fahrer, Etikett/Leitstelle
scripts/game/tools.gd    Grundwerkzeuge, Aufruf-Texte
scripts/game/session.gd  Allgemeine Missionssteuerung: Werkzeug-Ausführung, Zustandstext, KI-Schleife, Demo
scripts/ai/groq_client.gd  Groq-API (OpenAI-kompatibel, Tool Calling), Fehlerbehandlung
scripts/world/robot.gd   Roboter: Starrkörper, Antrieb, Physik, Greifarm-IK, Greifer, optionale Waffe
scripts/world/package.gd Paket: Starrkörper, Markierung
scripts/world/person.gd  Person: einfache Figur mit Zuständen (bedrohen, fliehen, am Boden)
scripts/world/mesh_kit.gd  Prozedurale Meshes und Materialien
scripts/camera/spectator_camera.gd  Zuschauerkamera (Menü, Verfolger, Frei)
scripts/ui/menu.gd       Hauptmenü mit Levelwahl
scripts/ui/hud.gd        Auftragskarte, Statusleiste, KI-Protokoll
scripts/ui/ui_theme.gd   Farben, Schriften, Bausteine der Oberfläche
```

Ein neues Level ist eine neue Datei unter `scripts/scenarios/`, die von `scenario_base.gd` erbt. Sie baut ihre Welt, setzt Startpunkte, Zielzone und Fahrgrenzen und liefert Texte, Demo-Ablauf und optionale Zusatzwerkzeuge. In `scripts/main.gd` wird sie in `LEVEL_SCRIPTS` eingetragen – Menü, HUD, Kamera und Mission laufen dann automatisch mit.

- **Physik:** Der Roboter ist ein `RigidBody3D` mit tiefem Schwerpunkt. Zwei angetriebene Räder erzeugen Schub, die Querhaftung wird über eine Seitenkraft modelliert. Der Greifarm nutzt inverse Kinematik. Ein gegriffenes Paket wird kinematisch am Greifpunkt gehalten und beim Absetzen wieder freigegeben.
- **Welt:** Alles wird zur Laufzeit aus einfachen Meshes gebaut. Böden sind große statische Kollisionsflächen, Regale, Laster, Tor und Gegenstände haben Kollisionskörper.
- **KI:** `GroqClient` ruft `POST /openai/v1/chat/completions` mit `tools` (Function Calling) auf. Bei 429 und 5xx wird mit Wartezeit erneut versucht. Fehler erscheinen auf Deutsch im KI-Protokoll.

## API-Schlüssel und Kosten

- Der Schlüssel wird nur lokal gespeichert, in `user://lagerbot.cfg` (unter Windows: `%APPDATA%\Godot\app_userdata\LagerBot\`).
- Er landet nie im Repository. Die Option **Schlüssel auf diesem PC speichern** ist standardmäßig aktiv und lässt sich abwählen.
- Jede Mission sendet mehrere kleine Anfragen an Groq. Mit dem kostenlosen Kontingent von Groq ist das gut testbar; die aktuellen Preise und Grenzen stehen in der Groq-Konsole.

## Windows-Export

Die fertige EXE wird automatisch gebaut: Die GitHub-Action `.github/workflows/windows-release.yml` lädt Godot 4.8 und die Windows-Exportvorlagen herunter, exportiert `build/LagerBot.exe` und lädt die Datei ins Release `v0.3.1`. Man kann sie über **Actions → Windows-EXE bauen und ins Release legen → Run workflow** neu starten. Jeder Push auf `main` baut die EXE ebenfalls neu und ersetzt die Datei im Release.

Von Hand im Godot-Editor: **Projekt → Exportieren → Windows Desktop**. Die Datei `export_presets.cfg` ist vorbereitet (64 Bit, PCK eingebettet, Ziel `build/LagerBot.exe`). Falls die Exportvorlagen fehlen, lädt Godot sie mit einem Klick nach. Danach **Exportieren** drücken.

## Entwicklungs-Tests

- Demo ohne Grafik, Level 1 (prüft Physik, Greifer, Route und Erfolgsbedingung):
  `godot --headless --path . --fixed-fps 60 -- --selftest --level=1`
  Das Spiel beendet sich mit Exit-Code 0 und `SELFTEST RESULT: PASS`.
- Demo ohne Grafik, Level 2 (Laster, Tor, Personen, Waffe):
  `godot --headless --path . --fixed-fps 60 -- --selftest --level=2`
- Demo ohne Grafik, Level 3 (Kühlkette, Tür, Palette, Gabelstapler):
  `godot --headless --path . --fixed-fps 60 -- --selftest --level=3`
- Demo ohne Grafik, Level 4 (Dunkelheit, Dieb, Notruf):
  `godot --headless --path . --fixed-fps 60 -- --selftest --level=4`
- Demo ohne Grafik, Level 5 (Etikett, zwei Rampen):
  `godot --headless --path . --fixed-fps 60 -- --selftest --level=5`
- KI-Schleife mit einem beliebigen OpenAI-kompatiblen Endpunkt (Level mit `--level=2` wählen):
  `godot --headless --path . --fixed-fps 60 -- --llm-selftest --level=2 --api-key=... --model=... --api-base=https://api.groq.com/openai/v1`
- Screenshot-Lauf des gewählten Levels (benötigt Grafik): `godot --path . -- --shots=praxis/verzeichnis --level=2`

## Roadmap

- Weitere Level: andere Hallen, engere Wege, mehrere Pakete
- Mehr bewegliche Hindernisse und Fahrzeuge
- Eigene Level-Dateien, die man ohne Code hinzufügen kann

## Lizenz

MIT, siehe [LICENSE](LICENSE).
