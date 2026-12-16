// T2 Leerlauf: Rechen-Spieler ohne Blasen (Faktor 1,0).
var L = Logik, z = L.neuerZustand(0), t = 0, n = 0;
while (L.glanzErtrag(z) < L.ziel(1) && n++ < 300000) { var r = L.rechenZug(z, 1); if (!r || !r.ok) break; t += r.warte; }
info('Dorf 1 ohne Blasen', (t / 60).toFixed(1) + ' min, Häuser ' + L.leuchtend(z) + '/10, Umspanner ' + z.umspanner.length);
pruefe('Dorf 1 erreicht', L.glanzErtrag(z) >= L.ziel(1), L.glanzErtrag(z).toExponential(3));
pruefe('Dorf 1 ohne Blasen ≤ 20 min', t <= 1200, (t / 60).toFixed(1) + ' min');
pruefe('Keine Blasen eingerechnet', z.statistik.blasen === 0 && z.blasenSchnitt === 0, 'gesammelt ' + z.statistik.blasen);
