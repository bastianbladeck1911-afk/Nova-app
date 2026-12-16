// T3 Offline: Betrag = Ertrag ohne Blasen · 25 % · min(Abwesenheit, 4 h); rückwärts = 0 (B3.6).
var L = Logik, T = 1.7e12, z = L.neuerZustand(T);
for (var k = 0; k < 80; k++) L.rechenZug(z, 1);
z.zeit = T;
var r = L.ertragProSek(z);
info('Ertrag ohne Blasen', r.toFixed(2) + ' F/s, Häuser an ' + L.leuchtend(z));
function probe(sek) { var k = JSON.parse(JSON.stringify(z)), f0 = k.funken, o = L.offlineAnwenden(k, T + sek * 1000); return { o: o, delta: k.funken - f0, zeit: k.zeit }; }
function nah(a, b) { return Math.abs(a - b) <= 1e-9 * Math.max(1, Math.abs(b)); }
var p1 = probe(3600), p4 = probe(4 * 3600), p30 = probe(30 * 86400), pr = probe(-3600), p0 = probe(0);
pruefe('1 h = Formel', nah(p1.o.betrag, r * 0.25 * 3600) && nah(p1.delta, p1.o.betrag), p1.o.betrag.toFixed(2));
pruefe('4 h = Formel', nah(p4.o.betrag, r * 0.25 * 14400) && nah(p4.delta, p4.o.betrag), p4.o.betrag.toFixed(2));
pruefe('30 Tage gekappt auf 4 h', nah(p30.o.betrag, r * 0.25 * 14400) && nah(p30.delta, p30.o.betrag), p30.o.betrag.toFixed(2));
pruefe('Uhr zurückgestellt = 0', pr.o.betrag === 0 && pr.delta === 0, 'Betrag ' + pr.o.betrag);
pruefe('Nach Rückstellung gilt die neue Uhrzeit', pr.zeit === T - 3600 * 1000, pr.zeit);
pruefe('Keine Abwesenheit = 0', p0.o.betrag === 0, p0.o.betrag);
var kaputt = JSON.parse(JSON.stringify(z)); var f0 = kaputt.funken; L.offlineAnwenden(kaputt, NaN);
pruefe('Ungültige Uhrzeit = 0', kaputt.funken === f0, kaputt.funken - f0);
var bl = JSON.parse(JSON.stringify(z)); bl.blasenSchnitt = 1e9;
pruefe('Blasen zählen offline nicht', nah(L.offlineErtrag(bl, T + 3600e3).betrag, r * 0.25 * 3600), 'ok');
