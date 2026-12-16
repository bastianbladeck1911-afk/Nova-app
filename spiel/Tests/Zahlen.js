var L = Logik;
// T8 Zahlen (B13): Anzeige 1 bis 1e15 – „1,2 Mio.“, „3,4 Mrd.“, keine Überläufe
var NAMEN = ['zahl.brd', 'zahl.bio', 'zahl.mrd', 'zahl.mio', 'zahl.tsd'].map(function (k) { return TEXTE_DE[k]; });
function f(x) { return L.zahlText(x, NAMEN); }
var faelle = [[0, '0'], [1, '1'], [12.34, '12,3'], [99.99, '99,9'], [999, '999'], [1000, '1 Tsd.'], [1234, '1,2 Tsd.'], [999999, '999,9 Tsd.'],
  [1.2e6, '1,2 Mio.'], [3.4e9, '3,4 Mrd.'], [5.67e12, '5,6 Bio.'], [1e15, '1 Brd.'], [2.5e5, '250 Tsd.'], [Infinity, '–']];
var falsch = faelle.filter(function (c) { return f(c[0]) !== c[1]; }).map(function (c) { return c[0] + '→' + f(c[0]) + ' (soll ' + c[1] + ')'; });
pruefe('Feste Beispiele (14)', falsch.length === 0, falsch.join('; ') || faelle.map(function (c) { return c[1]; }).join(' | '));
var schlecht = [], laengste = '', anzahl = 0, vorher = -1;
for (var x = 1; x <= 1e15 * 1.0001; x *= 1.013) {
  var s = f(x); anzahl++;
  if (s.length > laengste.length) laengste = s;
  var m = s.match(/^([\d.,]+)( (Tsd|Mio|Mrd|Bio|Brd)\.)?$/);
  if (!m || /e|NaN|Infinity/.test(s)) { schlecht.push(x + '→' + s); continue; }
  var wert = parseFloat(m[1].replace(/\./g, '').replace(',', '.')), fak = { Tsd: 1e3, Mio: 1e6, Mrd: 1e9, Bio: 1e12, Brd: 1e15 }[m[3]] || 1;
  if (m[3] && wert >= 1000) schlecht.push(x + '→' + s + ' (Überlauf der Einheit)');
  if (Math.abs(wert * fak - x) / x > 0.1) schlecht.push(x + '→' + s + ' (zu ungenau)');
  if (wert * fak < vorher - 1e-9) schlecht.push(x + '→' + s + ' (nicht steigend)');
  vorher = wert * fak;
}
pruefe('Lückenlos 1 … 1e15 (' + anzahl + ' Werte): Format, keine Überläufe, höchstens 10 % gerundet, steigend', schlecht.length === 0, schlecht.slice(0, 4).join('; ') || 'längste Anzeige „' + laengste + '“ (' + laengste.length + ' Zeichen)');
pruefe('Längste Anzeige passt in die Leiste (≤ 11 Zeichen)', laengste.length <= 11, laengste);
