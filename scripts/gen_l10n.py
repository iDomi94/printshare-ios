#!/usr/bin/env python3
"""Generate Localizable.xcstrings + L10nKeys.swift from mobile/src/lib/i18n.ts of the Expo app.

Usage: python3 scripts/gen_l10n.py path/to/printshare/mobile/src/lib/i18n.ts
The output is committed; run this only when the Expo texts change.
"""
import json, re, sys, pathlib

src = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
STR = r'"((?:[^"\\]|\\.)*)"'
TABLES = ["jobStates", "printerKinds", "rawStates", "plates", "lineTypes", "heaterNames", "fanNames", "lightNames",
          "speedModes", "powerStates", "kindNames", "printerTypes", "printerTypeHints", "infillNames"]
PREFIX = {"jobStates": "jobState", "printerKinds": "printerKind", "rawStates": "rawState", "plates": "plate",
          "lineTypes": "lineType", "heaterNames": "heater", "fanNames": "fan", "lightNames": "light",
          "speedModes": "speedMode", "powerStates": "powerState", "kindNames": "profileKind",
          "printerTypes": "printerTypeName", "printerTypeHints": "printerTypeHint",
          # upstream's names win over the native-only infillPattern.<name> texts below
          "infillNames": "infillPattern"}


def block(name_re: str) -> str:
    m = re.search(name_re, src)
    start = m.end()
    depth, i = 1, start
    while depth:
        ch = src[i]
        if ch == "{": depth += 1
        elif ch == "}": depth -= 1
        i += 1
    return src[start:i - 1]


def unesc(s: str) -> str:
    return json.loads('"' + s + '"')


def parse(body: str) -> dict:
    out = {}
    for tname in TABLES:
        m = re.search(tname + r":\s*\{", body)
        if not m:
            continue
        depth, i = 1, m.end()
        while depth:
            depth += {"{": 1, "}": -1}.get(body[i], 0)
            i += 1
        inner = body[m.end():i - 1]
        for q, k, v in re.findall(r'(?:"([\w -]+)"|(\b\w+)):\s*' + STR, inner):
            out[f"{PREFIX[tname]}.{q or k}"] = unesc(v)
        body = body[:m.start()] + body[i:]
    body = re.sub(r"log:\s*\[.*?\]\s*(as \[RegExp, string\]\[\])?,", "", body, flags=re.S)
    for k, v in re.findall(r'\b(\w+):\s*' + STR, body):
        out[k] = unesc(v)
    return out


de = parse(block(r"const de = \{"))
en = parse(block(r"const en: Strings = \{"))
# English line types are OrcaSlicer's own names: i18n.ts only lists the ones it renames
for k in de:
    if k.startswith("lineType.") and k not in en:
        en[k] = k.split(".", 1)[1]
assert set(de) == set(en), (set(de) ^ set(en))

# Texts only the native app has (share sheet, camera permission …). Keys that i18n.ts has by now are taken from there.
EXTRA = {
    "preview": ("Vorschau", "Preview"),
    # server 0.50.0: print on a switched-off printer, last known slots, slot check before the start
    "wakePrint": ("Einschalten und drucken", "Switch on and print"),
    "wakeConfirmMsg": ("Der Drucker wird über die Steckdose eingeschaltet. Gedruckt wird, sobald er bereit ist und die gewählten Slots noch passen (dauert meist 1–3 Minuten).",
                       "The printer is switched on through its smart plug. The print starts once it is ready and the chosen slots still fit (usually 1–3 minutes)."),
    "wakeOfflineHint": ("{printer} ist aus. Mit „Einschalten und drucken“ schaltet PocketPrint3D ihn ein und startet, sobald er bereit ist.",
                        "{printer} is off. With \"Switch on and print\" PocketPrint3D switches it on and starts once it is ready."),
    "wakeSwitchingOn": ("Drucker wird eingeschaltet …", "Switching the printer on …"),
    "wakeWaiting": ("Warte, bis der Drucker bereit ist …", "Waiting for the printer to be ready …"),
    "wakeSettling": ("Drucker ist an – warte kurz auf das Filamentsystem …", "The printer is on – waiting a moment for its filament system …"),
    "knownSlotsHint": ("Drucker ist aus: zuletzt gesehene Slots ({ago}). Vor dem Start wird geprüft, ob sie noch passen.",
                       "Printer is off: slots as last seen ({ago}). Before the start they are checked again."),
    "slotNotStarted": ("Nicht gestartet: {reason}", "Not started: {reason}"),
    "slotProblemEmpty": ("{slot} ist jetzt leer", "{slot} is empty now"),
    "slotProblemMissing": ("{slot} gibt es am Drucker nicht mehr", "{slot} no longer exists on the printer"),
    "slotProblemMaterial": ("in {slot} ist jetzt {found} statt {expected}", "{slot} now holds {found} instead of {expected}"),
    "previewEmpty": ("Keine Vorschau verfügbar.", "No preview available."),
    "viewModel": ("Modell", "Model"),
    "viewBed": ("Platte", "Bed"),
    "layerOf": ("Schicht {n} von {total}", "Layer {n} of {total}"),
    "zHeight": ("Höhe {z} mm", "Height {z} mm"),
    "levelBed": ("Bett vor dem Druck nivellieren", "Level the bed before printing"),
    "lineTypes": ("Linientypen", "Line types"),
    "prevLayer": ("Vorherige Schicht", "Previous layer"),
    "nextLayer": ("Nächste Schicht", "Next layer"),
    "close": ("Schließen", "Close"),
    "printerChecking": ("Status wird abgefragt …", "Checking the status …"),
    "openSettings": ("Einstellungen öffnen", "Open settings"),
    "cameraDenied": ("Der Kamerazugriff ist ausgeschaltet. Du kannst ihn in den Einstellungen erlauben.",
                     "Camera access is turned off. You can allow it in Settings."),
    "shareOpen": ("In PocketPrint3D öffnen", "Open in PocketPrint3D"),
    # camera in full screen with zoom (app 0.9.21)
    "cameraFullscreen": ("Vollbild", "Full screen"),
    "cameraExitFullscreen": ("Vollbild beenden", "Exit full screen"),
    "cameraRotate": ("Bild drehen (Hoch-/Querformat)", "Rotate (portrait / landscape)"),
    "cameraZoomHint": ("Mit zwei Fingern zoomen, doppelt tippen für Nahansicht",
                       "Pinch to zoom, double-tap for a close-up"),
    "serverVersionLabel": ("Server-Version", "Server version"),
    "shareGcode": ("G-Code teilen", "Share G-code"),
    "model3dUnsupported": ("Für {ext}-Dateien gibt es keine 3D-Ansicht. Drucken kannst du sie trotzdem.",
                           "There is no 3D view for {ext} files. You can still print them."),
    "model3dUnreadable": ("Diese Datei lässt sich nicht als 3D-Modell lesen. Drucken kannst du sie trotzdem.",
                          "This file can't be read as a 3D model. You can still print it."),
    "model3dHint": ("Mit einem Finger drehen, mit zwei Fingern zoomen.", "Drag to rotate, pinch to zoom."),
    "view3d": ("3D", "3D"),
    "preview3dHint": ("Mit einem Finger drehen, mit zwei Fingern zoomen, doppelt tippen setzt die Ansicht zurück. Der Regler blendet die Schichten darüber aus.",
                      "Drag to rotate, pinch to zoom, double-tap to reset the view. The slider hides the layers above."),
    # AFC/CANVAS: the user picks the printer's slot (as printed on the unit) instead of the upstream "lane" wording
    "slot": ("Slot", "Slot"),
    "slots": ("Slots", "Slots"),
    "slotN": ("Slot {n}", "Slot {n}"),
    "jobSlotsHint": ("Welcher Slot des Druckers jede Farbe druckt. Material und Farbe kommen vom Drucker. Ändern geht ohne neu zu slicen.",
                  "Which slot of the printer prints each colour. Material and colour come from the printer. Changing it needs no re-slicing."),
    "slotsPrepareHint": ("Material und Farbe kommen vom Drucker, das Material zum Slicen folgt dem Slot. Gedrückt halten, um das Material selbst zu wählen.",
                         "Material and colour come from the printer; the slicing material follows the slot. Long-press to choose the material yourself."),
    "slotEmptyWarn": ("{what}: {slot} ist leer – Filament laden oder einen anderen Slot wählen.",
                      "{what}: {slot} is empty – load filament or choose another slot."),
    "slotMaterialWarn": ("{what}: Profil ist {want}, in {slot} ist {have}.",
                         "{what}: the profile is {want}, {slot} holds {have}."),
    "chooseMaterial": ("Material wählen", "Choose material"),
    "errServerOld": ("Dein PocketPrint3D-Server kennt diese Funktion noch nicht. Aktualisiere ihn auf die neueste Version.",
                     "Your PocketPrint3D server does not have this feature yet. Update it to the latest version."),
    # infill pattern per print (server 0.15.2) with a true-to-scale preview
    "infillPattern": ("Füllmuster", "Infill pattern"),
    "infillHollow": ("Hohl – keine Füllung", "Hollow – no infill"),
    "infillNoPreview": ("Für dieses Muster gibt es keine Vorschau.", "No preview for this pattern."),
    "infillPreviewHint": ("Ungefähr in Originalgröße: 3 × 3 cm, eine Schicht von oben.",
                          "About real size: 3 × 3 cm, one layer seen from above."),
    "infillPreviewBelow": ("Blass: die Schicht darunter.", "Faded: the layer below."),
    # printables.com in a web view with the user's own login (test build)
    "printablesWebOpen": ("Printables.com", "Printables.com"),
    "printablesWebHint": ("Melde dich hier bei Printables an, dann siehst du deine Likes und Sammlungen. Die Anmeldung bleibt in der App gespeichert, PocketPrint3D sieht dein Passwort nicht. Auf einer Modellseite tippst du auf „Mit PocketPrint3D drucken“.",
                          "Sign in to Printables here to see your likes and collections. The login stays in the app; PocketPrint3D never sees your password. On a model page, tap “Print with PocketPrint3D”."),
    "printablesPrintThis": ("Mit PocketPrint3D drucken", "Print with PocketPrint3D"),
    "printablesDownloadHint": ("Downloads laufen über PocketPrint3D: öffne die Modellseite und tippe auf „Mit PocketPrint3D drucken“.",
                               "Downloads go through PocketPrint3D: open the model page and tap “Print with PocketPrint3D”."),
    "printablesLogout": ("Bei Printables abmelden", "Sign out of Printables"),
    "printablesLogoutConfirm": ("Anmeldung und Website-Daten von Printables in der App löschen?",
                                "Remove the Printables login and site data from the app?"),
    "webBack": ("Zurück", "Back"),
    "webForward": ("Vorwärts", "Forward"),
    "webReload": ("Neu laden", "Reload"),
    # prints started elsewhere (server 0.40.0) and "always make a time-lapse"
    "jobExternal": ("Direkt am Drucker gestartet", "Started on the printer"),
    "jobExternalSub": ("Dieser Druck kam nicht über PocketPrint3D, zum Beispiel direkt aus OrcaSlicer. Die App verfolgt ihn trotzdem bis zum Ende.",
                       "This print didn't come through PocketPrint3D, for example straight from OrcaSlicer. The app still follows it to the end."),
    "jobProgress": ("Fortschritt", "Progress"),
    "timelapseAlways": ("Zeitraffer immer erstellen", "Always make a time-lapse"),
    "timelapseAlwaysSub": ("Bei jedem Druck mit Kamera, auch bei Drucken, die direkt am Drucker gestartet wurden (zum Beispiel aus OrcaSlicer). Vor dem Drucken lässt er sich für einen Druck abschalten.",
                           "For every print with a camera, also prints started on the printer itself (for example from OrcaSlicer). You can still switch it off for one print before printing."),
    "timelapseAlwaysSubCloud": ("Der Schalter „Zeitraffer aufnehmen“ ist vor jedem Druck schon an (Drucker hinter einer Brücke mit Kamera).",
                                "The “Record a time-lapse” switch is already on before every print (printers behind a bridge with a camera)."),
    "timelapseAlwaysOld": ("Dein Server ist älter als 0.40.0: Die Einstellung gilt nur für Drucke aus dieser App.",
                           "Your server is older than 0.40.0: the setting only applies to prints from this app."),
    "timelapsePlayFailed": ("Das Video lässt sich nicht abspielen. Drucke, die direkt am Drucker gestartet wurden, brauchen dafür Server 0.45.1 oder neuer.",
                            "The video can't be played. Prints started on the printer itself need server 0.45.1 or newer for this."),
    # push notifications + Live Activities (server 0.51.0)
    "push.fallback": ("Neues von deinem Drucker", "News from your printer"),
    "push.activity.title": ("Druck läuft", "Printing"),
    "push.activity.body": ("PocketPrint3D zeigt den Fortschritt auf dem Sperrbildschirm.", "PocketPrint3D shows the progress on the lock screen."),
    "notifyTitle": ("Mitteilungen", "Notifications"),
    "notifySub": ("Druck fertig, Fehler, Rückfragen", "Print finished, errors, questions"),
    "notifyEnable": ("Mitteilungen erhalten", "Get notifications"),
    "notifyIntro": ("Dein Handy meldet sich, wenn ein Druck fertig ist, etwas schiefgeht oder der Drucker eine Frage hat – auch wenn die App zu ist. Die Texte sind verschlüsselt, nur dein Handy kann sie lesen.",
                    "Your phone lets you know when a print is done, something goes wrong or the printer has a question – also while the app is closed. The texts are encrypted; only your phone can read them."),
    "notifyDone": ("Druck fertig oder abgebrochen", "Print finished or cancelled"),
    "notifyProblems": ("Probleme: Pause, Fehler, KI-Alarm", "Problems: paused, error, AI alert"),
    "notifyDecisions": ("Rückfragen vor dem Start", "Questions before the start"),
    "notifyDecisionsSub": ("Zum Beispiel: Nach dem Einschalten liegt im Slot ein anderes Material.", "For example: after switching on, a slot holds another material."),
    "notifyInfo": ("Drucke, die woanders gestartet wurden", "Prints started elsewhere"),
    "notifyActivities": ("Live-Aktivität auf dem Sperrbildschirm", "Live Activity on the lock screen"),
    "notifyActivitiesSub": ("Fortschritt und Restzeit im Sperrbildschirm und in der Dynamic Island, auch für Drucke, die am Drucker oder in OrcaSlicer gestartet wurden.",
                            "Progress and time left on the lock screen and in the Dynamic Island, also for prints started on the printer or in OrcaSlicer."),
    "notifyTest": ("Testmitteilung senden", "Send a test notification"),
    "notifyTestSent": ("Gesendet – sie sollte gleich ankommen.", "Sent – it should arrive in a moment."),
    "notifyDenied": ("Mitteilungen sind für PocketPrint3D ausgeschaltet. Du kannst sie in den Einstellungen erlauben.",
                     "Notifications are turned off for PocketPrint3D. You can allow them in Settings."),
    "notifyNoToken": ("Das Handy hat noch keine Push-Adresse von Apple bekommen. Prüfe die Internetverbindung und versuche es noch einmal.",
                      "The phone has no push address from Apple yet. Check the internet connection and try again."),
    "notifyPhoneOnly": ("Drucker, die nur dein Handy im WLAN erreicht, melden sich nicht von selbst. Dafür brauchst du eine Brücke (Erweitert → Unterwegs drucken).",
                        "Printers only your phone reaches on the Wi-Fi can't report by themselves. For that you need a bridge (Advanced → Print from anywhere)."),
    "notifyRelayOff": ("Auf deinem Server sind Mitteilungen ausgeschaltet (PRINTSHARE_PUSH_RELAY=off).",
                       "Notifications are switched off on your server (PRINTSHARE_PUSH_RELAY=off)."),
    "notifyCheck": ("Prüfen", "Check"),
    "notifyAbort": ("Nicht drucken", "Don't print"),
    "notifyPause": ("Pausieren", "Pause"),
    # Live Activity with more information (server 0.54.0, app 0.9.20)
    "notifySnapshots": ("Kamerabilder als Kontrolle", "Camera pictures as a check"),
    "notifySnapshotsSub": ("Eine Mitteilung mit Kamerabild, wenn die erste Schicht fertig ist und zur Halbzeit; die Fertig-Mitteilung bekommt auch ein Bild. Braucht eine Kamera am Drucker.",
                           "A notification with a camera picture when the first layer is done and at half time; the \"finished\" notification gets a picture too. Needs a camera on the printer."),
    "activityPicture": ("Bild in der Live-Aktivität", "Picture in the Live Activity"),
    "activityPicturePreview": ("Modell", "Model"),
    "activityPictureCamera": ("Kamera", "Camera"),
    "activityPictureNone": ("Keins", "None"),
    "activityPictureSub": ("Modell: der Druck bis zur aktuellen Schicht, wächst mit. Kamera: das letzte Kamerabild – mit dem Kamera-Knopf in der Live-Aktivität holst du ein neues, ohne die App zu öffnen.",
                           "Model: the print up to the current layer, growing with it. Camera: the last camera picture – the camera button in the Live Activity fetches a new one without opening the app."),
    "modelView": ("Modell", "Model"),
    "livePreviewTitle": ("Aktuelle Schicht", "Current layer"),
    "followPrint": ("Dem Druck folgen", "Follow the print"),
    # why a print paused (server 0.55.0, app 0.9.23)
    "pauseTangle": ("Filament verheddert", "Filament tangled"),
    "pauseCover": ("Frontabdeckung abgefallen", "Front cover fell off"),
    "pauseRunout": ("Filament leer", "Out of filament"),
    "pauseError": ("Drucker meldet einen Fehler", "The printer reports an error"),
    "pauseUnknown": ("Pausiert", "Paused"),
    "pausesTitle": ("Pausen", "Pauses"),
    "pauseTangleHint": ("Löse das Filament an der Spule und setze den Druck dann fort.",
                        "Free the filament at the spool, then resume the print."),
    "pauseCoverHint": ("Setze die Abdeckung am Druckkopf wieder auf und setze den Druck dann fort.",
                       "Put the toolhead cover back on, then resume the print."),
    "pauseRunoutHint": ("Lege neues Filament ein und setze den Druck dann fort.",
                        "Load new filament, then resume the print."),
    "decisionTitle": ("Der Drucker wartet auf dich", "The printer is waiting for you"),
    "decisionSub": ("Der Drucker ist an, aber {reason}. Ohne Antwort wird der Druck um {time} abgebrochen.",
                    "The printer is on, but {reason}. Without an answer the print is cancelled at {time}."),
    "decisionStart": ("Trotzdem drucken", "Print anyway"),
    "decisionStartQ": ("Wirklich mit diesem Material drucken?", "Really print with this material?"),
    "decisionStartMsg": ("Ein anderes Material kann andere Temperaturen brauchen. Ist die Platte leer?",
                         "Another material may need other temperatures. Is the plate empty?"),
    "decisionAbort": ("Nicht drucken", "Don't print"),
    "jobState.needs_decision": ("Wartet auf dich", "Waiting for you"),
    # native list editing (swipe to delete, edit mode with multi-select) instead of the Expo app's long press
    "editBtn": ("Bearbeiten", "Edit"),
    "doneBtn": ("Fertig", "Done"),
    "deleteSelected": ("Löschen ({n})", "Delete ({n})"),
    "deleteProfilesQ": ("{n} Profile löschen?", "Delete {n} presets?"),
    "swipeDelete": ("Zum Löschen nach links wischen oder oben auf „Bearbeiten“ tippen.",
                    "Swipe left to delete, or tap “Edit” at the top."),
}
# OrcaSlicer infill pattern names (sparse_infill_pattern) and a short note on what each is good for
INFILL = {
    "rectilinear": ("Geradlinig", "Rectilinear", "Schnell, wenig Material", "Fast, little material"),
    "grid": ("Gitter", "Grid", "Schnell und stabil", "Fast and strong"),
    "triangles": ("Dreiecke", "Triangles", "Stabil in der Fläche", "Strong in the plane"),
    "tri-hexagon": ("Tri-Hexagon", "Tri-hexagon", "Stabil, weniger Kreuzungen", "Strong, fewer crossings"),
    "cubic": ("Kubisch", "Cubic", "Stabil in alle Richtungen", "Strong in every direction"),
    "adaptivecubic": ("Adaptiv kubisch", "Adaptive cubic", "Wie kubisch, innen dünner – spart Material",
                      "Like cubic, sparser inside – saves material"),
    "honeycomb": ("Bienenwabe", "Honeycomb", "Sehr stabil, druckt langsamer", "Very strong, prints slower"),
    "3dhoneycomb": ("3D-Bienenwabe", "3D honeycomb", "Stabil, leicht federnd", "Strong, slightly springy"),
    "gyroid": ("Gyroid", "Gyroid", "Gleichmäßig stabil, gut für flexibles Filament",
               "Even strength, good for flexible filament"),
    "crosshatch": ("Kreuzschraffur", "Cross hatch", "Wechselt die Richtung in Schichtblöcken",
                   "Changes direction in blocks of layers"),
    "concentric": ("Konzentrisch", "Concentric", "Folgt der Außenform, gut für flexible Teile",
                   "Follows the outline, good for flexible parts"),
    "lightning": ("Blitz", "Lightning", "Stützt nur die Oberseite – am schnellsten, nicht stabil",
                  "Only holds up the top – fastest, not strong"),
}
for k, (dn, en_, dh, eh) in INFILL.items():
    EXTRA[f"infillPattern.{k}"] = (dn, en_)
    EXTRA[f"infillHint.{k}"] = (dh, eh)
for k, (d_, e_) in EXTRA.items():
    if k not in de:
        de[k], en[k] = d_, e_

strings = {}
for k in sorted(de):
    strings[k] = {"localizations": {
        "de": {"stringUnit": {"state": "translated", "value": de[k]}},
        "en": {"stringUnit": {"state": "translated", "value": en[k]}}}}
root = pathlib.Path(__file__).resolve().parent.parent
(root / "PrintShare/Resources/Localizable.xcstrings").write_text(
    json.dumps({"sourceLanguage": "de", "strings": strings, "version": "1.0"}, ensure_ascii=False, indent=2) + "\n",
    encoding="utf-8")


def case(k: str) -> str:
    return re.sub(r"[^A-Za-z0-9]+", "_", k)


lines = ["// Generated by scripts/gen_l10n.py from the Expo app's i18n.ts - do not edit.", "",
         "enum L10nKey: String, CaseIterable, Sendable {"]
for k in sorted(de):
    lines.append(f'    case {case(k)} = "{k}"')
lines.append("}")
(root / "PrintShare/Util/L10nKeys.swift").write_text("\n".join(lines) + "\n", encoding="utf-8")
print(len(de), "keys")
