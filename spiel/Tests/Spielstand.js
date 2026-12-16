// T4 Speichern: zwei Plätze mit Prüfsumme, Rückfall, alte Version, Text-Sicherung (B8).
var L = Logik;
function speicher() { var m = {}; return { getItem: function (k) { return k in m ? m[k] : null; }, setItem: function (k, v) { m[k] = String(v); }, removeItem: function (k) { delete m[k]; }, m: m }; }
var z = L.neuerZustand(1.7e12);
for (var k = 0; k < 400; k++) L.rechenZug(z, 1.4);
z.blasen[2].n = 2; z.hinweise.fluss = 1;
info('Testzustand', 'Häuser an ' + L.leuchtend(z) + ', Kabel ' + z.kabel.length + ', Umspanner ' + z.umspanner.length + ', Funken ' + z.funken.toFixed(1));
var s = speicher();
L.speichern(z, s);
var g = L.laden(s);
pruefe('Speichern/Laden identisch', JSON.stringify(g) === JSON.stringify(z), JSON.stringify(g).length + ' Zeichen');
pruefe('Ertrag nach Laden gleich', L.ertragProSek(g) === L.ertragProSek(z), L.ertragProSek(g));
var stand1 = JSON.stringify(z);
z.funken += 12345; L.speichern(z, s);
var stand2 = JSON.stringify(z);
pruefe('Zwei Plätze belegt', !!s.m[L.SCHLUESSEL + 'A'] && !!s.m[L.SCHLUESSEL + 'B'], Object.keys(s.m).join(', '));
pruefe('Neuester Platz wird geladen', JSON.stringify(L.laden(s)) === stand2, 'ok');
var neu = z.zaehler % 2 ? 'A' : 'B';
s.m[L.SCHLUESSEL + neu] = s.m[L.SCHLUESSEL + neu].replace('\\"funken\\":', '\\"funken\\":9');
pruefe('Manipulation hat gewirkt', s.m[L.SCHLUESSEL + neu].indexOf('\\"funken\\":9') > 0, 'ok');
pruefe('Beschädigter Platz → Rückfall auf den anderen', JSON.stringify(L.laden(s)) === stand1, 'Platz ' + neu + ' manipuliert');
s.m[L.SCHLUESSEL + neu] = '{abgeschnitten';
pruefe('Abgeschnittener Platz → Rückfall', JSON.stringify(L.laden(s)) === stand1, 'ok');
var alt = neu === 'A' ? 'B' : 'A';
s.m[L.SCHLUESSEL + alt] = 'Müll';
pruefe('Beide kaputt → kein Laden (Neustart statt Absturz)', L.laden(s) === null, 'null');
// alte Version v0 (Prototyp-Format ohne Kabel)
var v0 = JSON.stringify({ v: 0, funken: 500, dorf: 1, stufen: [12, 3, 0, 0, 0, 0, 0, 0, 0, 0], zeit: 1.6e12 });
var s2 = speicher(); s2.setItem(L.SCHLUESSEL + 'A', JSON.stringify({ z: 1, p: L.pruefsumme(v0), d: v0 }));
var u = L.laden(s2);
pruefe('Umwandlung v0 → v1', u && u.v === L.VERSION && u.haeuser[0].L === 12 && u.haeuser[1].L === 3 && u.funken === 500 && u.kabel.length === 0, u && ('v' + u.v));
L.tick(u, 5);
pruefe('Umgewandelter Stand spielbar', isFinite(u.funken) && L.sichtbar(u, 0) && L.wegSuchen(u, 0) !== null, 'Funken ' + u.funken);
var tx = L.textExport(z), zur = L.textImport(tx);
pruefe('Spielstand als Text: hin und zurück', JSON.stringify(zur) === JSON.stringify(z), tx.length + ' Zeichen');
pruefe('Veränderter Text wird abgelehnt', L.textImport(tx.slice(0, 40) + (tx[40] === 'A' ? 'B' : 'A') + tx.slice(41)) === null, 'null');
var zf = L.neuerZustand(0); zf.splitter = 30; zf.dorf = 2;
var s3 = speicher(); L.speichern(zf, s3);
pruefe('Sternsplitter und Dorf bleiben erhalten', L.laden(s3).splitter === 30 && L.laden(s3).dorf === 2, 'ok');
