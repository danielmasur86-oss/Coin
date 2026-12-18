# Bite City – gra 3D o mieście zombie (Godot 4.5)

*Save them. Save yourself.* Projekt powstał jako „Miasto Chaosu” (folder `MiastoChaosu`).

Gra akcji z widokiem zza pleców, w otwartym mieście. Od wersji 13 domyślnie działa **tryb fabularny „Miasto Zombie”**: ratujesz ludzi i siebie przed zombie, zaczynając tylko z nożem. Poprzedni tryb (kradzież aut, misje kurierskie, ucieczka przed policją) można przywrócić, ustawiając `ZOMBIE_MODE := false` w `scripts/main.gd`. Całe miasto, auta i postacie powstają w kodzie, więc projekt nie potrzebuje żadnych plików graficznych.

![Pieszo](screenshots/1_pieszo.png)
![Pościg](screenshots/3_poscig.png)

## Co jest w grze

| Element | Jak działa |
|---|---|
| Miasto | 6×6 kwartałów: budynki z oknami świecącymi o zachodzie słońca, 3 parki z fontannami, latarnie, pasy i przejścia dla pieszych |
| Fizyka | **Jolt Physics**: od Godota 4.4 jest wbudowany, włączony w `project.godot` |
| Auta | `VehicleBody3D` z zawieszeniem, tylnym napędem i hamulcem ręcznym do driftu |
| Ruch uliczny | 30 aut AI jeździ prawym pasem po grafie skrzyżowań (AStar2D) i hamuje przed przeszkodą |
| Policja | Gwiazdki 1–5 (więcej radiowozów przy wyższym poziomie). Radiowozy wyznaczają trasę do gracza i taranują. Gdy staniesz obok radiowozu przez 3 s, dostajesz areszt i mandat 25%. Gwiazdka znika po 12 s poza zasięgiem wzroku policji |
| Piesi | 110 osób chodzi po chodnikach. Potrącenie zamienia ich w ciało fizyczne i daje gwiazdkę |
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

### Modele 3D i tekstury (wersja 4)
- **Auta to modele 3D** z Kenney Car Kit: sedan, hatchback, dwa SUV-y, van, dostawczak, auto sportowe, taksówka i radiowóz. Modele są przeskalowane do prawdziwych wymiarów (sedan ma 4,6 m długości). Lakier jest przemalowywany w shaderze, szyby są przyciemnione i lśnią. Reflektory świecą nocą, a tylne światła także przy hamowaniu. Koguty radiowozu migają, wgniecenia nadal działają. Przy mocnym uderzeniu odpadają części (zderzak, blacha, drzwi, opona).
- **Postacie z animacją szkieletową**: gracz i piesi mają model z kośćmi (Kenney Animated Characters) w kilku strojach. Chód powstaje z miksu animacji stania i biegu, więc krok płynnie rośnie z prędkością.
- **Zdjęciowe tekstury PBR** (ambientCG) z mapami normalnych: popękany asfalt, beton chodników i krawężników, cegła, tynk i beton na ścianach, dachy. Asfalt łączy dwie skale tekstury, żeby nie było widać powtórzeń.

### Budynki i drzewa z modeli (wersja 5)
- Kamienice, biurowce i wieżowce to modele GLB z Kenney City Kit Commercial (13 rodzajów). Każdy jest skalowany do swojej działki, odwrócony frontem (drzwiami) do ulicy, a w centrum miasta stoją wyższe budynki.
- Shader `building_model.gdshader` bierze kolory z palety modelu, ale na jasne ściany nakłada zdjęciową fakturę tynku, cegły albo betonu w kolorze danej kamienicy. Szyby są ciemne i odbijają niebo, a nocą część okien świeci. Po deszczu ściany i dachy ciemnieją.
- Drzewa (liściaste przy ulicach, a w parkach także iglaste) były w tej wersji modelami z Kenney Nature Kit; od wersji 8 są proceduralne (patrz niżej).
- Ograniczenie: to modele w stylu low-poly, a nie fotogrametria. Wyglądają spójnie z autami i postaciami Kenney, ale nie jak skan prawdziwego miasta.

### Wnętrza budynków (wersja 6)
- Około 60 budynków ma wejście: drzwi, świecący szyld (SKLEP 24h, MIESZKANIA albo BIURO) i kolorowe koło na chodniku. Wejścia widać też na minimapie. Przy drzwiach naciśnij **F** (na telefonie przycisk AUTO), żeby wejść; ekran ściemnia się na chwilę, a w środku pojawiasz się w przedsionku.
- **Sklep 24h**: regały z towarem, lodówki z napojami, lada z kasjerką. Przy kasie możesz **okraść kasę** (+$120–320 i 2 gwiazdki; ta sama kasa jest pusta przez 2 minuty). Przy lodówkach kupisz napój.
- **Mieszkanie (kryjówka)**: salon z kanapą i telewizorem (można go włączyć i wyłączyć), kuchnia, sypialnia. **Sen w łóżku** przewija czas do 8:00 i kasuje pościg, ale przerywa trwającą misję.
- **Hol biurowca**: recepcja z recepcjonistką, windy, poczekalnia, automat z kawą.
- W środku policja cię nie widzi, więc gwiazdki powoli znikają, ale radiowozy czekają pod drzwiami, którymi wszedłeś. Deszcz i szum ulicy są stłumione, okna pokazują niebo o danej porze, a światło dają lampy sufitowe.
- Jak to działa: trzy wnętrza leżą pod miastem i są widoczne tylko wtedy, gdy ktoś jest w środku. Wszystkie wejścia jednego rodzaju prowadzą do tego samego wnętrza, tak jak w wielu grach z otwartym miastem. Wnętrza nie są wycięte w bryle budynku, więc przez okna z ulicy nie da się zajrzeć do środka.

### Więcej wnętrz i windy (wersja 7)
- Trzy nowe rodzaje budynków z wejściem, każdy z własnym szyldem i kolorem na minimapie (razem ok. 70 wejść):
  - **Bar „Pod Neonem”**: lada z barmanem i regałami butelek, stoliki z jedzeniem, stół bilardowy, automaty do gry, szafa grająca, neon. Możesz zamówić piwo ($5), zagrać na automacie ($5, czasem jackpot $100) albo w bilard o $20 (wygrana $40).
  - **Siłownia „Żelazo”**: bieżnie, ławki ze sztangą, hantle pod lustrem, worek treningowy. **Trening na bieżni** ($10, mija godzina) na stałe przyspiesza bieg postaci o 5%, maksymalnie do +30%.
  - **Hotel Centralny**: marmurowy hol z kolumnami, żyrandolem, czerwonym chodnikiem i recepcją.
- **Działające windy** w biurowcach i hotelach. Podejdź do drzwi windy i naciśnij **F**: drzwi się rozsuwają, ekran gaśnie i wysiadasz na innym piętrze. Nad drzwiami świeci numer piętra; liczba pięter zależy od wysokości budynku.
  - **Biurowiec**: parter (hol), **piętro open space** (rzędy biurek z komputerami, przeszklona sala konferencyjna, gabinet prezesa z **sejfem**: +$400–750 i 3 gwiazdki) oraz dach.
  - **Hotel**: parter (hol), **apartament** (sypialnia, salon z widokiem, łazienka z wanną, telewizor; w łóżku można przespać pościg) oraz dach.
  - **Dach** to prawdziwy dach tego budynku nad ulicą: drewniany taras, szklana balustrada z lampkami, leżaki i nadbudówka z windami. Widać z niego całe miasto, a pogoda i pora dnia działają jak na ulicy. Policja nadal czeka na dole przy drzwiach.
- Z górnych pięter wraca się tylko windą.

### Realistyczny wygląd (wersja 8)
- **Niebo z chmurami**: kłębiaste chmury płyną z wiatrem i są oświetlone od strony słońca (o zachodzie różowo-pomarańczowe). Widać tarczę słońca z poświatą, a nocą gwiazdy. Zachmurzenie zmienia się w ciągu dnia, a przy deszczu niebo się zaciąga i słońce przygasa.
- **Prawdziwe drzewa zamiast brył low-poly**: każde drzewo ma pień, rozgałęzione konary z korą i koronę z setek liści (osiem odmian, w tym świerki w parkach). Korony cieniują się jak bryła, prześwitują pod słońce, liście drżą na wietrze, a drzewa rzucają ażurowy cień. Tekstury liści są generowane skryptem `tools/gen_leaves.py`.
- **Okna z pokojami w środku**: za szybami widać głębię pomieszczeń (ściany, podłogi, sufity, meble, rolety), a szyby odbijają niebo. Nocą świecą wybrane pokoje.
- **Filmowe tony obrazu** (AgX): mniej przepalonych bieli i bardziej „fotograficzne” kolory.
- Czego się nie da tutaj zrobić: postacie, auta i bryły budynków to nadal modele Kenney (prostsze, „zabawkowe” kształty). Fotorealistycznych darmowych modeli z odpowiednią licencją nie da się stąd pobrać, a wersja przeglądarkowa działa w trybie zgodności Godota (bez SSAO i odbić w czasie rzeczywistym).

### Ludzkie proporcje postaci (wersja 9)
- Postacie nie są już „chibi”: przy starcie gry model jest raz przeliczany na proporcje dorosłego człowieka. Głowa zajmuje ok. 14% wzrostu (wcześniej 27%), nogi prawie połowę, ręce są dłuższe, a tułów, ramiona i nogi smuklejsze.
- Działa to na poziomie szkieletu: nowe położenia kości i przesunięte wierzchołki siatki według wag kości (`scripts/humanoid.gd`, tabela `SHAPE`). Animacje obracają tylko kości, więc chód i bieg działają bez zmian, a wzrost w metrach się nie zmienia.
- Dotyczy wszystkich: gracza, przechodniów, policji i ludzi we wnętrzach.
- Skóra `survivorFemaleA` miała w oryginalnej teksturze jaskrawoczerwony odcień; zmieniłem go na naturalny brąz.
- Nadal to stylizowane modele (proste bryły, malowane twarze), a nie fotorealistyczni ludzie.

### Kamienice, detale ulic i różnorodni ludzie (wersja 10)
- **Proceduralne kamienice i bloki** (`scripts/building_gen.gd`, `shaders/building_proc.gdshader`) zamiast „klockowych” modeli niskich i średnich budynków:
  - prawdziwe otwory okienne z głębokimi ościeżami, szybą z ramą i szprosami oraz pokojem za nią (firanki, rolety, nocą zapalone światło);
  - parapety, nadproża, cokół, gzymsy między piętrami i pod dachem;
  - balkony z betonową lub metalową balustradą;
  - parter ze sklepami (witryny, szyld, pasiaste markizy) albo z oknami mieszkań i drzwiami do klatki;
  - dach płaski z attyką, nadbudówką, klimatyzatorami i wywietrznikami albo dwuspadowy z dachówką i kominami.
  - Każdy budynek ma losowy styl (kamienica / nowszy blok), liczbę pięter, kolor tynku lub cegłę. Wieżowce w centrum to nadal modele Kenney.
- **Detale ulic** (`scripts/street_details.gd`): włazy kanałowe i kratki ściekowe, znaki (przejście dla pieszych, parking, ograniczenie do 50), słupki na narożnikach, wiaty przystankowe, stojaki z rowerami, parkometry, szafki energetyczne, donice z kwiatami, słupy ogłoszeniowe z afiszami, papierki i liście przy krawężnikach.
- **Różnorodni ludzie**: przechodnie mają różny wzrost (kobiety średnio niższe), cztery typy budowy ciała (przeciętna, szczupła, tęga, wysportowana), różny odcień skóry, kolor włosów i kolory ubrań (`shaders/character.gdshader` przekolorowuje tę samą teksturę).
- Ograniczenia: elewacje są generowane z prostych brył (bez rzeźbionych detali), a postacie to nadal stylizowane modele z malowanymi twarzami.

### Realistyczne auta i obraz (wersja 11)
- **Proceduralne nadwozia** (`scripts/car_gen.gd`) zamiast zabawkowych modeli: bryła liczona z przekrojów wzdłuż auta (profil boczny maski, szyb, dachu i bagażnika, zaokrąglone narożniki, zwężająca się kabina, wycięte nadkola), z gładkim cieniowaniem. Do tego szyby z ciemną ramką i słupkami, zderzaki, grill, tablice rejestracyjne, klosze reflektorów i świateł tylnych, lusterka, klamki, szczeliny drzwi. Dziewięć typów sylwetki: sedan, hatchback, dwa SUV-y, van, dostawczak, sportowe coupé, radiowóz (z belką świetlną i białym pasem) i taksówka (z podświetlanym napisem).
- **Felgi i opony**: opona z zaokrąglonym bokiem, felga aluminiowa z pięcioma ramionami (stalowa z ośmioma w vanach), ciemna tarcza za ramionami.
- **Lakier** z dodatkową warstwą bezbarwną (ostre odbicia nieba), ciemniejszy, „brudniejszy” dół nadwozia; rozbijanie i zgniatanie działa jak wcześniej.
- **Filtr obrazu** (`shaders/post.gdshader`): winieta, lekkie rozszczepienie kolorów przy brzegach, ciepłe światła i chłodne cienie (cieplej rano i wieczorem), drobne ziarno.
- Ograniczenia: auta to wciąż uproszczone bryły bez wnętrza kabiny, a renderer przeglądarkowy (Compatibility) nie ma odbić w czasie rzeczywistym ani okluzji otoczenia – do poziomu dużych gier AAA tym sposobem się nie dojdzie.
- Modele aut Kenney nadal są w projekcie (części przy rozbiciu, `PROCEDURAL := false` w `car_model.gd` przywraca stare auta).

### Realistyczni ludzie z twarzami (wersja 12)
- **Nowe ciała z MakeHuman** (siatka i cele morfingu na licencji CC0, z projektu [MPFB2 / MakeHuman](https://github.com/makehumancommunity/mpfb2)). Siedem wariantów: przeciętny, wysportowany, tęgi i starszy mężczyzna oraz przeciętna, szczupła i tęga kobieta, z różnym wzrostem, budową i rysami twarzy (europejskie, afrykańskie, azjatyckie).
- **Twarze**: prawdziwy kształt nosa, ust, oczu i uszu, gałki oczne z tęczówką i źrenicą (kolor oczu losowany), rzęsy, zaróżowione usta (czasem szminka), ciemniejsze powieki, brwi w kolorze włosów, u starszych bledsze usta.
- **Ubranie** to dopasowana warstwa nad skórą: koszulka z krótkim albo długim rękawem (czasem w paski), spodnie albo szorty, buty, u części kobiet długa spódnica. Kolory jak wcześniej losowane dla każdej osoby.
- **Fryzury**: krótkie włosy na głowie z nierówną linią czoła, łysienie u części starszych mężczyzn, długie włosy u większości kobiet.
- Szkielet i animacje (stanie, chód, bieg) nadal pochodzą z Kenney – kości są przeliczone na proporcje MakeHuman, a ugięcie kolan w animacjach zmniejszone, żeby postacie stały prosto.
- Siatki mają gotowe uproszczone wersje (LOD), więc dalecy przechodnie są lżejsi.
- Jak to zbudować od nowa: `tools/build_people.py` (Python + numpy; morfing, przeniesienie na szkielet Kenney, warstwy ubrań i włosów) zapisuje JSON, a `tools/convert_people.gd` zamienia go na `assets/people/people.res`.
- Ograniczenia: skóra i ubrania są malowane w shaderze (bez tekstur ze zdjęć ani mapy normalnych), włosy to powłoka i „zasłona” z pasmami, a nie prawdziwe pasma włosów, a ubrania nie mają fałd. Mimika nie działa (twarz jest nieruchoma), a animacje są tylko trzy. Z bliska to wciąż wyraźnie postać z gry, nie fotorealistyczny człowiek.

### Jakość grafiki i Android (wersja 15)
- **Ustawienie jakości grafiki: Niska / Średnia / Wysoka.** Zmienia się klawiszem G albo F2, a na telefonie przyciskiem GRAFIKA. Gra zapamiętuje wybór, a telefony startują od średniej.

  | | Niska | Średnia | Wysoka |
  |---|---|---|---|
  | Rozdzielczość 3D | 60% | 80% | 100% |
  | Cienie słońca | brak | 70 m | 160 m |
  | Poświata i filtr obrazu | nie | tak | tak |
  | Wygładzanie (MSAA) | nie | nie | 2× |
  | Przechodnie / auta | 45 / 14 | 80 / 22 | 110 / 30 |
  | Zombie dzień / noc | 10 / 16 | 13 / 21 | 16 / 26 |

  W teście na komputerze bez karty graficznej niska jakość renderuje klatkę około 5 razy szybciej niż wysoka.
- **Eksport na Androida (Google Play):** w `export_presets.cfg` jest gotowe ustawienie „Android”: pakiet `com.bitecity.game`, plik AAB, ARM 32 i 64 bit, poziomo, pełny ekran, bez dodatkowych uprawnień. Jest też ikona z odgryzionym księżycem (`assets/icon/`, generator `tools/gen_icon.py`) i kompresja tekstur ETC2/ASTC dla telefonów.

#### Jak zbudować plik dla Google Play
1. Zainstaluj Godot 4.5.1 z szablonami eksportu (*Editor → Manage Export Templates*), JDK 17 i Android SDK (najprościej Android Studio; potrzebne są `platform-tools`, `build-tools` 35 i `platforms;android-35`).
2. W Godocie: *Editor → Editor Settings → Export → Android*: wskaż folder Android SDK i JDK.
3. *Project → Install Android Build Template* (folder `android/` nie jest w repozytorium, bo ma ~200 MB).
4. Utwórz własny klucz do podpisywania i **trzymaj go bezpiecznie, poza repozytorium**:
   `keytool -genkeypair -v -keystore bitecity-upload.keystore -alias bitecity -keyalg RSA -keysize 2048 -validity 10000`
5. *Project → Export → Android*: w polach *Keystore → Release* wpisz ścieżkę, alias i hasło, potem *Export Project* → `BiteCity.aab`.
6. W Google Play Console wgraj AAB do testu zamkniętego (nowe konta prywatne: 12 testerów przez 14 dni).
- Jeśli nazwa pakietu `com.bitecity.game` będzie zajęta, zmień ją w ustawieniach eksportu przed pierwszym wgraniem, bo później nie da się jej zmienić.

### Bite City – nowa nazwa i menu (wersja 14)
- Gra nazywa się teraz **Bite City** i ma hasło „Save them. Save yourself.”. W przeglądarce startuje z nowym menu: czerwony księżyc, płonące miasto, mgła, krwawy napis i przycisk GRAJ. Opis sterowania jest dopasowany do komputera albo telefonu (`web/shell.html`).

### Miasto Zombie – fabuła, broń, krew i ogień (wersja 13)
- **Fabuła w 6 rozdziałach:** (1) znajdź broń w skrzynce, (2) doprowadź 3 ocalałych do strefy bezpiecznej, (3) zabij 40 zombie, (4) nocą uratuj 10 osób, (5) wysadź 3 czerwone beczki przy gniazdach zombie, (6) epilog i wolna gra. Cel rozdziału widać u góry ekranu, a na minimapie są skrzynki, beczki, strefa bezpieczna i zombie.
- **Start tylko z nożem.** Po mieście leży 16 skrzynek: z bronią, z amunicją i apteczki (+40 zdrowia). Pustą skrzynkę uzupełnia się po 25 s.
- **Broń:** nóż, pistolet, strzelba (śrut), pistolet maszynowy i karabin. Każda ma inne obrażenia, szybkostrzelność, rozrzut, magazynek i czas przeładowania. Strzał w głowę zadaje 2,6× więcej obrażeń. Jest lekkie wspomaganie celowania, a postać trzyma broń w dłoniach (jedną albo dwiema rękami) i celuje tam, gdzie patrzy kamera.
- **Zombie:** szaro-zielona skóra, zapadnięte oczy, żyły, podarte i zakrwawione ubrania. Chodzą powoli z wyciągniętymi rękami, a część biega (nocą więcej). Gdy cię zauważą, gonią i gryzą. Ugryziony przechodzień zamienia się w zombie. W dzień jest ich do 16, nocą do 26. Słychać jęki.
- **Ocalali:** przechodnie uciekają przed zombie. Klawisz F przy człowieku sprawia, że idzie za tobą (za każdego uratowanego +$100). Zombie mogą ich ugryźć po drodze.
- **Krew i ogień:** krew tryska przy każdym trafieniu (krople i czerwona mgiełka). Pod zabitymi zostają kałuże, a ciała leżą 25 s. Płonące wraki aut i beczki dają płomienie, dym i migające światło. Czerwone beczki wybuchają, rozrzucając zombie, i mogą odpalić sąsiednie. Auto podziurawione kulami też w końcu wybucha. Zombie da się rozjechać autem.
- **Wejście na chodnik bez skakania:** postać sama wchodzi na krawężniki i niskie stopnie (do 35 cm).
- **Większy ruch:** 30 aut na ulicach (było 18) i 110 przechodniów (było 70). Doszły 4 nowe rodzaje nadwozi: kombi, małe auto miejskie, pickup i coupé.
- **Śmierć:** budzisz się w strefie bezpiecznej z połową amunicji i bez części pieniędzy.
- **Zasoby z GitHub:** przejrzałem repozytorium [beep2bleep/FreeAssetsByKenneyNLandQuaternius](https://github.com/beep2bleep/FreeAssetsByKenneyNLandQuaternius) z paczkami Quaternius (CC0): zombie, bronie FPS, auta, budynki. Do gry nic z niego nie weszło. Modele broni są przygotowane pod widok z pierwszej osoby i jednolicie szare, a auta i budynki są low-poly, więc wyglądałyby gorzej niż obecne. Broń, zombie i nowe auta są więc generowane w kodzie, a zombie korzystają z ciał MakeHuman.
- **Ograniczenia:** nie ma ragdolla (zombie przewracają się prostą animacją), a SI zombie jest prosta (bez omijania przeszkód). Broń to proste bryły, a krew na ścianach się nie zostaje (są tylko kałuże na ziemi). Ogień to cząsteczki, a nie symulacja. Nowych map miast nie dodałem: miasto jest nadal generowane z tej samej siatki 6×6.

## Licencje zasobów
- Meble: [Kenney – Furniture Kit](https://kenney.nl/assets/furniture-kit), CC0 (`assets/interior/furniture/License-Kenney-FurnitureKit.txt`).
- Produkty w sklepie, butelki, szklanki i jedzenie w barze: [Kenney – Food Kit](https://kenney.nl/assets/food-kit), CC0 (`assets/interior/food/License-Kenney-FoodKit.txt`).
- Budynki: [Kenney – City Kit (Commercial)](https://kenney.nl/assets/city-kit-commercial), CC0 (`assets/buildings/License-Kenney-CityKitCommercial.txt`).
- Drzewa: proceduralne (`scripts/tree_gen.gd`), tekstury liści wygenerowane własnym skryptem (`tools/gen_leaves.py`).
- Auta i części: [Kenney – Car Kit](https://kenney.nl/assets/car-kit), CC0 (`assets/vehicles/License-Kenney-CarKit.txt`).
- Ciała ludzi: [MakeHuman / MPFB2](https://github.com/makehumancommunity/mpfb2) – siatka bazowa, cele morfingu, szkielet „game engine” z wagami i maski ust i powiek, CC0 (`assets/people/LICENSE-MakeHuman-assets-CC0.md`); przetworzone narzędziem `tools/build_people.py`.
- Postacie i animacje: [Kenney – Animated Characters](https://kenney.nl/assets/animated-characters-1) (autor Kay Lousberg), CC0 (`assets/characters/License-Kenney-AnimatedCharacters.txt`); proporcje przeliczane w kodzie, odcień skóry w `survivorFemaleA.png` zmieniony.
- Tekstury: [ambientCG](https://ambientcg.com), CC0 1.0, w wersji przygotowanej przez repozytorium `itz019/tls-textures` (`assets/textures/SOURCE-ambientCG.md`).
- Kod gry: własny.

## Sterowanie

- **Komputer:** WASD – ruch / jazda, mysz – kamera, Shift – bieg, Spacja – skok / hamulec ręczny, F – wsiądź / wysiądź / wejdź do budynku / zabierz ocalałego, lewy przycisk myszy, J albo Ctrl – atak / strzał, Q, Tab albo kółko myszy – zmiana broni, R – przeładuj (w aucie: postaw auto na koła), H – pomoc, Esc – zwolnij mysz.
- **Pad:** lewa gałka, triggery (gaz / hamulec), A, X, Y, RB – atak, LB – zmiana broni, B – przeładowanie.
- **Telefon:** gałka po lewej, przyciski AUTO / SKOK / BIEG / ATAK / BROŃ po prawej, przeciąganie ekranu obraca kamerę.

## Uruchomienie

1. Pobierz [Godot 4.5](https://godotengine.org/download) (wersja standardowa, nie .NET).
2. W Godocie: *Import* → wskaż `MiastoChaosu/project.godot` → *Run* (F5).

## Struktura

```
scripts/game.gd        – stan gry (autoload): pieniądze, gwiazdki, mapowanie klawiszy
scripts/main.gd        – scena główna: tworzenie świata, pościg, areszt, wsiadanie do aut
scripts/city.gd        – generator miasta + graf ulic dla AI
scripts/car.gd         – samochód: gracz / ruch uliczny / radiowóz
scripts/car_model.gd   – model auta: proceduralny (car_gen.gd) albo GLB Kenney, podział na lakier/szyby/światła
scripts/car_gen.gd     – proceduralne nadwozia, felgi i opony
scripts/humanoid.gd    – postać z kośćmi i animacją (piesi i gracz)
scripts/people.gd      – realistyczne ciała MakeHuman: warianty, losowy wygląd, materiały
shaders/person.gdshader – skóra, oczy, ubrania i włosy postaci
tools/build_people.py, tools/convert_people.gd – budowanie assets/people/people.res
scripts/building_gen.gd – generator kamienic i bloków
scripts/street_details.gd – detale ulic (znaki, przystanki, rowery…)
assets/                – modele 3D, skóry postaci, tekstury (licencje w podfolderach)
scripts/player.gd      – postać gracza
scripts/pedestrian.gd  – piesi
scripts/mission.gd     – misje kurierskie
scripts/coin.gd        – monety
scripts/zombie_mode.gd – tryb Miasto Zombie: rozdziały, zdrowie, broń, skrzynki, beczki, strefa bezpieczna
scripts/zombie.gd      – zombie (SI, ugryzienia, trafienia, śmierć)
scripts/weapons.gd     – dane i modele broni oraz skrzynek
scripts/arm_pose.gd    – ułożenie rąk (celowanie, nóż, ręce zombie) i broń w dłoni
scripts/fx.gd          – krew, kałuże, ogień, dym, wybuchy, błysk z lufy
shaders/blood_pool.gdshader – kałuża krwi
scripts/hud.gd, ui/    – interfejs, minimapa, gwiazdki, sterowanie dotykowe
shaders/building_model.gdshader – elewacje i okna budynków z modeli
shaders/tree_leaves.gdshader – liście drzew (kolor, wiatr, deszcz, prześwitywanie)
shaders/tree_bark.gdshader – kora drzew
shaders/sky.gdshader – niebo z chmurami, słońcem i gwiazdami
shaders/post.gdshader – filtr obrazu (winieta, ziarno, tonowanie kolorów)
scripts/tree_gen.gd – generator drzew (pień, konary, korona)
tools/gen_leaves.py – generator tekstur liści
shaders/interior_floor.gdshader – podłogi wnętrz (płytki, deski, kamień)
scripts/interiors.gd – wnętrza budynków (6 rodzajów + piętra i dach), windy, wejście/wyjście, akcje
tests/                 – automatyczny test rozgrywki i zrzuty ekranu
web/                   – eksport wersji przeglądarkowej
```

## Testy

```
godot --headless --fixed-fps 60 --path . res://tests/autotest.tscn
```

Test sprawdza, czy auta AI jeżdżą i nie przewracają się, czy gracz chodzi, wchodzi na krawężnik, wsiada do auta, przyspiesza i hamuje. W trybie zombie sprawdza też, czy zombie się pojawiają, giną od noża i pistoletu i gryzą gracza, czy skrzynka daje broń, czy ocalały idzie za graczem i zostaje uratowany oraz czy beczka wybucha. Zrzuty trybu zombie: `res://tests/zombieshot.tscn -- <prefiks>`.

## Co dalej (pomysły)

Dźwięki silnika i syren, broń i walka, więcej rodzajów misji, cykl dnia i nocy, bardziej szczegółowe modele budynków, zapis gry. Dla dużego terenu poza miastem: Terrain3D.
