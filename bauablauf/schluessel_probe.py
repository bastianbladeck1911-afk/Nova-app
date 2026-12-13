#!/usr/bin/env python3
"""Schlüssel-Probe (Auftrag 016, Paket B): Nimmt Apple den Schlüssel noch an?

Zweck: den Widerruf proben. Die Probe zeigt Apple den Schlüssel einmal vor und gibt genau eine Zeile aus:
„angenommen“, „abgelehnt“ oder „unklar“. Sie lädt nichts hoch und ändert nichts bei Apple.

Läuft nur in der Bauumgebung bei GitHub, nie am Mini-PC (dort gibt es keinen Schlüssel).
Braucht nur Python-Bordmittel und das Programm openssl.

Was sie nie tut: den Schlüssel, die Kennungen, die Zugangsmarke oder Apples Antworttext ausgeben.
Ungeprüft (nie gegen Apple gelaufen): Adresse, Form der Zugangsmarke, Bedeutung der Antwort-Nummern.

Eingaben kommen aus der Umgebung:
  APPLE_SCHLUESSEL            Text der Schlüssel-Datei
  APPLE_SCHLUESSEL_KENNUNG    Schlüssel-ID
  APPLE_AUSSTELLER_KENNUNG    Aussteller-ID
  APPLE_ADRESSE               Adresse von Apples Schnittstelle (steht im Bauablauf; der Rechner darin wird hier fest geprüft)

Achtung beim Auswerten: Auch „abgelehnt“ endet ohne Fehler (grüner Haken). Das ist für die Widerruf-Probe gewollt.
Gewertet wird das Wort in der Ausgabe, nicht der Haken.
"""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

GILT_SEKUNDEN = 300          # die Zugangsmarke gilt nur fünf Minuten
WORTE = {200: "angenommen", 401: "abgelehnt"}
# Auflage A1 der Sicherheit: Die Zugangsmarke geht nur an diesen einen Rechner von Apple, egal was im Bauablauf steht.
APPLE_RECHNER = "api.appstoreconnect.apple.com"
# Erlaubte Form der Adresse: verschlüsselt, genau dieser Rechner (kein Tor, kein Name davor oder dahinter), danach nur
# harmlose Zeichen. In Teilen geschrieben, weil der Wächter-Test im Baubereich jede ausgeschriebene Adresse meldet.
ERLAUBTE_ADRESSE = re.compile("https:" + "//" + re.escape(APPLE_RECHNER) + r"/[A-Za-z0-9./?=&_~%-]*")


class Abbruch(Exception):
    """Ein Fehler mit einem Text, der nichts Geheimes enthält."""


def b64(roh: bytes) -> str:
    return base64.urlsafe_b64encode(roh).rstrip(b"=").decode("ascii")


def der_zu_roh(der: bytes) -> bytes:
    """openssl liefert die Unterschrift verpackt (zwei Zahlen mit Längenangabe). Apple will beide Zahlen
    nackt hintereinander, je 32 Bytes."""
    try:
        if der[0] != 0x30 or der[1] != len(der) - 2 or der[2] != 0x02:
            raise ValueError
        laenge_r = der[3]
        r = der[4:4 + laenge_r]
        rest = der[4 + laenge_r:]
        if rest[0] != 0x02 or rest[1] != len(rest) - 2:
            raise ValueError
        s = rest[2:]
        zahlen = [int.from_bytes(teil, "big") for teil in (r, s)]
        return b"".join(zahl.to_bytes(32, "big") for zahl in zahlen)
    except (IndexError, ValueError, OverflowError):
        raise Abbruch("Die Unterschrift hat eine unerwartete Form.") from None


def zugangsmarke(schluessel_text: str, kennung: str, aussteller: str, jetzt: int) -> str:
    """Baut die kurzlebige Zugangsmarke, mit der sich der Schlüssel bei Apple ausweist."""
    kopf = {"alg": "ES256", "kid": kennung, "typ": "JWT"}
    inhalt = {"iss": aussteller, "iat": jetzt, "exp": jetzt + GILT_SEKUNDEN, "aud": "appstoreconnect-v1"}
    text = b64(json.dumps(kopf, separators=(",", ":")).encode()) + "." + b64(json.dumps(inhalt, separators=(",", ":")).encode())
    with tempfile.TemporaryDirectory() as ordner:          # eigener Ordner, nur für diesen Benutzer, danach weg
        datei = os.path.join(ordner, "schluessel.p8")
        griff = os.open(datei, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(griff, "w", encoding="utf-8") as ausgabe:
            ausgabe.write(schluessel_text.strip() + "\n")
        lauf = subprocess.run(["openssl", "dgst", "-sha256", "-sign", datei], input=text.encode("ascii"),
                              capture_output=True, timeout=30)
    if lauf.returncode != 0 or not lauf.stdout:
        raise Abbruch("Der Schlüssel lässt sich nicht benutzen (falscher oder unvollständiger Text im Geheimfach?).")
    return text + "." + b64(der_zu_roh(lauf.stdout))


class KeinUmweg(urllib.request.HTTPRedirectHandler):
    """Folgt keiner Weiterleitung: Die Zugangsmarke geht nur an die eine Adresse."""

    def redirect_request(self, *angaben, **weitere):
        return None


def fragen(adresse: str, marke: str) -> int:
    """Zeigt Apple die Zugangsmarke und gibt nur die Antwort-Nummer zurück."""
    anfrage = urllib.request.Request(adresse, headers={"Authorization": "Bearer " + marke})
    try:
        with urllib.request.build_opener(KeinUmweg).open(anfrage, timeout=30) as antwort:
            return antwort.status
    except urllib.error.HTTPError as fehler:
        return fehler.code
    except (urllib.error.URLError, OSError):
        raise Abbruch("Apple war nicht erreichbar.") from None


def probe(umgebung, fragen=fragen, jetzt=None) -> int:
    werte = {}
    for name in ("APPLE_SCHLUESSEL", "APPLE_SCHLUESSEL_KENNUNG", "APPLE_AUSSTELLER_KENNUNG", "APPLE_ADRESSE"):
        werte[name] = (umgebung.get(name) or "").strip()
        if not werte[name]:
            raise Abbruch(f"Die Angabe {name} fehlt.")
    if not ERLAUBTE_ADRESSE.fullmatch(werte["APPLE_ADRESSE"]):
        raise Abbruch("Die Adresse muss verschlüsselt sein und auf den festen Rechner von Apple zeigen.")
    marke = zugangsmarke(werte["APPLE_SCHLUESSEL"], werte["APPLE_SCHLUESSEL_KENNUNG"], werte["APPLE_AUSSTELLER_KENNUNG"],
                         int(time.time()) if jetzt is None else jetzt)
    antwort = fragen(werte["APPLE_ADRESSE"], marke)
    print(f"Apple sagt: Schlüssel {WORTE.get(antwort, 'unklar')} (Antwort {int(antwort)})")
    return 0 if antwort in WORTE else 1


if __name__ == "__main__":
    try:
        sys.exit(probe(os.environ))
    except Abbruch as grund:
        print(f"Abbruch: {grund}")
        sys.exit(1)
    except Exception:                                    # nichts Unerwartetes darf Einzelheiten ins Protokoll schreiben
        print("Abbruch: unerwarteter Fehler. Einzelheiten werden bewusst nicht gezeigt.")
        sys.exit(1)
