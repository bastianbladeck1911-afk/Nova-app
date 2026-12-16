// T1 Wirtschaft: gieriger Rechen-Spieler mit simulierter Zeit, alle 12 Dörfer mit echten Karten und Dorfregeln
// (Windrad, Brücken, Hang, Leuchtturm, Fällen, Markt, Schnee, Gleis, Terrassen, Burg), Umspannern,
// Rätsel-Sternen (Splitter 10·d + 2·d je Rätsel-Stern) und allen Sternbild-Knoten.
// Blasen: der Spieler sammelt jede Blase (Faktor 1 + Blasenwert/20 s = 1,4; ab Knoten 360: 1,6).
var L = Logik;
function simDorf(z) {
  var faktor = L.aktivFaktor(z), ziel = L.ziel(z.dorf), t = 0, hausZeit = {}, momente = [], lit = L.leuchtend(z), n = 0, hm = [], himmel = L.himmelStufe(z);
  while (L.glanzErtrag(z) < ziel && n++ < 300000) {
    var r = L.rechenZug(z, faktor); if (!r || !r.ok) return { fehler: 'Zug fehlgeschlagen ' + JSON.stringify(r), t: t };
    t += r.warte;
    var nl = L.leuchtend(z);
    if (nl > lit) { for (var k = lit + 1; k <= nl; k++) hausZeit[k] = t; momente.push(t); hm.push(t); lit = nl; }
    if (r.art === 'stufe' && L.MEILENSTEINE.indexOf(z.haeuser[r.i].L) >= 0) { momente.push(t); hm.push(t); }
    var hs = L.himmelStufe(z);
    if (hs > himmel) { if (hs >= L.HIMMEL_AB) momente.push(t); himmel = hs; }
  }
  var st = L.sterne(z);
  return { t: t, hausZeit: hausZeit, momente: momente, hm: hm, lit: lit, zuege: n, umspanner: z.umspanner.length, eta: st.eta, st: st, faktor: faktor };
}
var z = L.neuerZustand(0), ergebnisse = [], summe = 0;
for (var d = 1; d <= 12; d++) {
  var e = simDorf(z);
  if (e.fehler || e.zuege > 290000) { pruefe('Dorf ' + d + ' simulierbar', false, e.fehler || 'zu viele Züge'); break; }
  ergebnisse.push(e); summe += e.t;
  var s = L.dorfVollenden(z, true);
  info('Dorf ' + d, (e.t < 3600 ? (e.t / 60).toFixed(1) + ' min' : (e.t / 3600).toFixed(2) + ' h') + ', Häuser ' + e.lit + '/10, Umspanner ' + e.umspanner +
    ', Wirkungsgrad ' + Math.round(e.eta * 100) + ' %, Kabel ' + e.st.felder + '/' + e.st.N + ', Sterne ' + z.sterne[d] + ', +' + s + ' Splitter (gesamt ' + z.splitter + '), Blasenfaktor ' + e.faktor + ', Züge ' + e.zuege);
}
var d1 = ergebnisse[0], d2 = ergebnisse[1];
info('Haus an nach (s)', Object.keys(d1.hausZeit).map(function (k) { return k + '→' + Math.round(d1.hausZeit[k]); }).join(', '));
pruefe('Alle 12 Dörfer simuliert', ergebnisse.length === 12, ergebnisse.length);
pruefe('Haus 2 ≤ 10 s', d1.hausZeit[2] <= 10, Math.round(d1.hausZeit[2]) + ' s');
pruefe('Haus 5 ≤ 60 s', d1.hausZeit[5] <= 60, Math.round(d1.hausZeit[5]) + ' s');
pruefe('Haus 8 ≤ 6 min', d1.hausZeit[8] <= 360, (d1.hausZeit[8] / 60).toFixed(1) + ' min');
pruefe('Dorf 1 in 7–12 min', d1.t >= 420 && d1.t <= 720, (d1.t / 60).toFixed(1) + ' min');
pruefe('Dorf 2 in 12–20 min', d2.t >= 720 && d2.t <= 1200, (d2.t / 60).toFixed(1) + ' min');
pruefe('Alle 12 Dörfer in 30–40 h aktiv (echte Logik, alle Regeln)', summe >= 30 * 3600 && summe <= 40 * 3600, (summe / 3600).toFixed(1) + ' h');
[10, 11, 12].forEach(function (dd) { var x = ergebnisse[dd - 1]; pruefe('Dorf ' + dd + ' unter 5 h', x && x.t < 5 * 3600, x ? (x.t / 3600).toFixed(2) + ' h' : '–'); });
var proMinute = [];
for (var m = 0; m <= 8; m++) proMinute.push(d1.momente.filter(function (x) { return x >= m * 60 && x < (m + 1) * 60; }).length);
var nurHM = []; for (m = 0; m <= 8; m++) nurHM.push(d1.hm.filter(function (x) { return x >= m * 60 && x < (m + 1) * 60; }).length);
info('Davon nur neues Haus oder Meilenstein (ohne Himmelssterne)', nurHM.join(', '));
pruefe('Je Minute 0–8 mindestens 1 neues Haus oder Meilenstein', nurHM.every(function (x) { return x >= 1; }), nurHM.join(', '));
pruefe('Je Minute 0–8 mindestens 1 großer Moment (mit Himmelssternen)', proMinute.every(function (x) { return x >= 1; }), proMinute.join(', '));
info('Knappste Minute (mit Himmelssternen)', Math.min.apply(null, proMinute) + ' Momente; Minuten mit nur 1: ' + proMinute.map(function (x, i) { return x < 2 ? i : null; }).filter(function (x) { return x !== null; }).join(', '));
pruefe('Laufzeit < 60 s', performance.now() - T0 < 60000, ((performance.now() - T0) / 1000).toFixed(2) + ' s');
