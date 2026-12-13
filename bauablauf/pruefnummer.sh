#!/bin/sh
# Prüfnummer eines Ordners (Auftrag 016): zwölf Zeichen, gerechnet aus allen Dateinamen und Inhalten.
# Zweck: Basti und das Team vergleichen damit, ob bei GitHub genau der geprüfte Stand liegt.
# Der Ordner .git zählt nicht mit. Ändert sich ein Zeichen in einer Datei oder ein Dateiname, ändert sich die Nummer.
# Das Skript bricht ohne Nummer ab, wenn etwas nicht stimmt: leerer Ordner, unlesbare Datei, oder etwas, das keine
# gewöhnliche Datei ist (Auflage N4 der Sicherheit: eine Verknüpfung würde nicht mitgerechnet und könnte so
# Ungeprüftes einschleusen).
# Aufruf: sh bauablauf/pruefnummer.sh [Ordner]     (ohne Angabe: der aktuelle Ordner)
# Läuft am Mini-PC und in der Mac-Bauumgebung gleich (nur find, sort, shasum, cut).
set -eu
cd "${1:-.}"
LC_ALL=C
export LC_ALL

fremd=$(find . -path ./.git -prune -o ! -type f ! -type d -print)
if [ -n "$fremd" ]; then
  echo "Abbruch: Im Ordner liegt etwas, das keine gewöhnliche Datei ist (zum Beispiel eine Verknüpfung)." >&2
  exit 1
fi

namen=$(find . -path ./.git -prune -o -type f -print)
if [ -z "$namen" ]; then
  echo "Abbruch: Der Ordner enthält keine Datei." >&2
  exit 1
fi

# Jede Datei einzeln, in fester Reihenfolge. Scheitert eine, endet alles ohne Nummer.
summen=$(printf '%s\n' "$namen" | sort | while IFS= read -r datei; do
  shasum -a 256 "$datei" || exit 1
done)

printf '%s\n' "$summen" | shasum -a 256 | cut -c1-12
