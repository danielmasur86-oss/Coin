# Miasto Chaosu – prototyp gry 3D z otwartym miastem (Godot 4.5)

Gra akcji z widokiem zza pleców, w otwartym mieście: chodzisz, kradniesz auta, zbierasz monety, robisz misje kurierskie i uciekasz przed policją. Całe miasto, auta i postacie powstają w kodzie, więc projekt nie potrzebuje żadnych plików graficznych.

![Pieszo](screenshots/1_pieszo.png)
![Pościg](screenshots/3_poscig.png)

## Co jest w grze

| Element | Jak działa |
|---|---|
| Miasto | 6×6 kwartałów: budynki z oknami świecącymi o zachodzie słońca, 3 parki z fontannami, latarnie, pasy i przejścia dla pieszych |
| Fizyka | **Jolt Physics**: od Godota 4.4 jest wbudowany, włączony w `project.godot` |
| Auta | `VehicleBody3D` z zawieszeniem, tylnym napędem i hamulcem ręcznym do driftu |
| Ruch uliczny | 18 aut AI jeździ prawym pasem po grafie skrzyżowań (AStar2D) i hamuje przed przeszkodą |
| Policja | Gwiazdki 1–5 (więcej radiowozów przy wyższym poziomie). Radiowozy wyznaczają trasę do gracza i taranują. Gdy staniesz obok radiowozu przez 3 s, dostajesz areszt i mandat 25%. Gwiazdka znika po 12 s poza zasięgiem wzroku policji |
| Piesi | 70 osób chodzi po chodnikach. Potrącenie zamienia ich w ciało fizyczne i daje gwiazdkę |
| Misje | Kurier: odbierz paczkę z żółtego znacznika i dowieź ją na czas. Nagroda zależy od tego, ile czasu zostało |
| Interfejs | Pieniądze, gwiazdki, minimapa, prędkościomierz, podpowiedzi, sterowanie dotykowe na telefonie |

### Realizm (wersja 2)
- **Auta**: 6 typów nadwozia (sedan, hatchback, SUV, van, sportowe, taxi) + radiowozy, z profilem bocznym, nadkolami, szybami, lusterkami, tablicami i felgami; realistyczne kolory lakieru.
- **Fizyka jazdy**: masa zależna od typu, moment spadający z prędkością, opór powietrza, hamowanie ~10 m/s², przechyły nadwozia, ręczny do driftu, biegi (widoczne przy prędkościomierzu).
- **Sygnalizacja świetlna** na każdym skrzyżowaniu (cykl 24 s, z fazą „wszystkie czerwone”). Auta AI stają na czerwonym i ustawiają się w kolejce; przejazd gracza na czerwonym przy policji = gwiazdka.
- **Dźwięk proceduralny**: silnik z biegami, syrena, pisk opon, uderzenia, szum miasta (bez plików audio).
- **Miasto**: elewacje z cegły, tynku, betonu i szkła; okna z ramami i parapetami, gzymsy, witryny i szyldy; wieżowce z uskokami; faktury asfaltu, płyt chodnikowych i trawy; drzewa przy ulicach, latarnie, ławki, kosze, hydranty, linie zatrzymania, auta zaparkowane przy krawężnikach.
- **Ludzie**: postacie z tułowiem, głową, stawami kolan i łokci oraz animacją chodu i biegu.

### Realizm (wersja 3)
- **Pora dnia**: pełna doba w 16 minut. Słońce wędruje, niebo zmienia kolory, w nocy świecą okna, witryny i latarnie, a przy kamerze działają prawdziwe światła latarni. Auto gracza ma reflektory. Na ekranie widać zegar.
- **Pogoda**: co kilka minut pada deszcz, widać krople. Asfalt i chodniki ciemnieją i błyszczą, w koleinach zbierają się kałuże z kręgami od kropli. Przyczepność opon spada o około 30%, a auta AI jadą wolniej.
- **Uszkodzenia**: po zderzeniu karoseria się wgniata. Rozbite reflektory i tylne światła gasną, uszkodzony silnik traci moc i dymi, a przy 100% auto płonie i nie da się nim jechać. Dotyczy też aut AI i radiowozów.
- **Ślady opon i dym** przy driftach, ręcznym i ruszaniu z buksowaniem.
- **Piesi** przechodzą przez jezdnię po pasach, gdy auta mają czerwone. Auta zatrzymują się przed pieszymi, a piesi uskakują przed rozpędzonym autem.
- **Faktury z reliefem**: wgłębione fugi cegieł i płyt, wnęki okien, ziarno asfaltu.

## Sterowanie

- **Komputer:** WASD – ruch / jazda, mysz – kamera, Shift – bieg, Spacja – skok / hamulec ręczny, F – wsiądź / wysiądź, R – postaw auto na koła, H – pomoc, Esc – zwolnij mysz.
- **Pad:** lewa gałka, triggery (gaz / hamulec), A, X, Y.
- **Telefon:** gałka po lewej, przyciski AUTO / SKOK / BIEG po prawej, przeciąganie ekranu obraca kamerę.

## Uruchomienie

1. Pobierz [Godot 4.5](https://godotengine.org/download) (wersja standardowa, nie .NET).
2. W Godocie: *Import* → wskaż `MiastoChaosu/project.godot` → *Run* (F5).

## Struktura

```
scripts/game.gd        – stan gry (autoload): pieniądze, gwiazdki, mapowanie klawiszy
scripts/main.gd        – scena główna: tworzenie świata, pościg, areszt, wsiadanie do aut
scripts/city.gd        – generator miasta + graf ulic dla AI
scripts/car.gd         – samochód: gracz / ruch uliczny / radiowóz
scripts/player.gd      – postać gracza
scripts/pedestrian.gd  – piesi
scripts/mission.gd     – misje kurierskie
scripts/coin.gd        – monety
scripts/hud.gd, ui/    – interfejs, minimapa, gwiazdki, sterowanie dotykowe
shaders/building.gdshader – okna budynków
tests/                 – automatyczny test rozgrywki i zrzuty ekranu
web/                   – eksport wersji przeglądarkowej
```

## Testy

```
godot --headless --fixed-fps 60 --path . res://tests/autotest.tscn
```

Test sprawdza, czy auta AI jeżdżą i nie przewracają się, czy gracz chodzi, wsiada do auta, przyspiesza i hamuje, oraz czy policja rusza w pościg.

## Co dalej (pomysły)

Dźwięki silnika i syren, broń i walka, więcej rodzajów misji, cykl dnia i nocy, modele 3D zamiast brył (np. z Blendera), zapis gry. Dla dużego terenu poza miastem: Terrain3D.
