"""Prüft die tatsächlich ausgelieferte Spiellogik, ohne Netzwerk oder Dateien im Spielstand."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

hier = Path(__file__).resolve().parent
html = (hier.parent / "Quellen/index.html").read_text()


def block(name):
    gefunden = re.findall(r'<script\b[^>]*\bid="' + name + r'"[^>]*>(.*?)</script>', html, re.S)
    if len(gefunden) != 1 or not gefunden[0].strip():
        sys.exit("Spielbestandteil fehlt oder doppelt – " + name)
    return gefunden[0]


texte = json.loads(block("texte-de"))
logik = block("logik")
node = shutil.which("node")
if not node and (not shutil.which("gjs") or "GITHUB_ACTIONS" in os.environ):
    sys.exit("JavaScript-Laufzeit fehlt")
start = "" if node else """
const GLib = imports.gi.GLib;
const performance = {now: () => GLib.get_monotonic_time()/1000};
function btoa(s) {return GLib.base64_encode(Uint8Array.from(s, c => c.charCodeAt(0)))}
function atob(s) {return String.fromCharCode(...GLib.base64_decode(s))}
"""
rahmen = """
const T0 = performance.now();
let anzahlPruefungen = 0;
function info() {}
function pruefe(name, ok) {
  if (!ok) throw Error("Prüfung fehlgeschlagen – " + name);
  anzahlPruefungen++;
}
"""
for datei, minimum in {"Wirtschaft": 13, "Leerlauf": 3, "Offline": 8, "Spielstand": 13,
                       "Zahlen": 3, "Spielzug": 6}.items():
    code = "\n".join([start, "const TEXTE_DE = " + json.dumps(texte) + ";", logik, rahmen,
                      (hier / (datei + ".js")).read_text(),
                      f'if (anzahlPruefungen < {minimum}) throw Error("Pflichtprüfungen fehlen");',
                      "console.log(anzahlPruefungen);" if node else "print(anzahlPruefungen);"])
    lauf = subprocess.run([node, "-"] if node else ["gjs", "-c", code], input=code if node else None,
                          capture_output=True, timeout=100, text=True)
    if lauf.returncode:
        # Keine Spielstände oder Skriptinhalte ausgeben.
        fehler = re.search(r"Error: Prüfung fehlgeschlagen – ([^\n]+)", lauf.stderr)
        sys.exit(f"{datei} – " + (fehler[1][:95] if fehler else "Testprogramm nicht vollständig durchgelaufen"))
    print(f"{datei} – {int(lauf.stdout)} Prüfungen bestanden", flush=True)
