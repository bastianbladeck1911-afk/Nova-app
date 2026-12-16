const spiel = Logik.neuerZustand(0);
const weg = Logik.wegSuchen(spiel, 0);
pruefe("Neuer Spielstand ohne Licht", Logik.leuchtend(spiel) === 0 && !!weg);
const vorher = spiel.funken;
const zug = Logik.anschliessen(spiel, weg.start, weg.pfad, 0);
pruefe("Verbindung schaltet genau ein Haus frei", zug.ok && Logik.leuchtend(spiel) === 1);
pruefe("Anschluss wird bezahlt", spiel.funken < vorher && spiel.funken >= 0);
const danach = spiel.funken;
Logik.tick(spiel, 5);
pruefe("Licht bringt Ertrag", spiel.funken > danach);
const tag = 44;
const raetsel = Logik.tagesRaetsel(tag);
pruefe("Unzulässiges Feld löst kein Rätsel", !Logik.raetselPruefen(raetsel, [-1]).geloest);
const stand = spiel.splitter;
pruefe("Tagesbelohnung einmalig", Logik.raetselBelohnen(spiel, tag) &&
  !Logik.raetselBelohnen(spiel, tag) && spiel.splitter === stand + 1);
