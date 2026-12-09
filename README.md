# 🧱 Block Nova – nowoczesna gra z klockami (iOS)

Neonowa gra logiczna ze spadającymi klockami: układasz klocki, wypełniasz wiersze, zbierasz diamenty. Oryginalna nazwa, grafika i tryby – w repozytorium jest też druga gra, **Coin Rush** (opis niżej).

Technologia: **SwiftUI + Canvas + StoreKit 2**, iOS 16+, bez zewnętrznych bibliotek. Kod w folderze `BlockNova/`.

## Co jest w grze

**7 trybów:**

| Tryb | Opis | Dostęp |
|---|---|---|
| Kampania | 45 poziomów w 3 światach, cele (linie, punkty, czyszczenie szarych bloków, zbieranie 💎), limity klocków/czasu, 1–3 gwiazdki | darmowy; świat 2 od 25 ⭐, świat 3 od 60 ⭐ (VIP od razu) |
| Maraton | bez końca, co 10 linii szybciej | darmowy |
| Sprint 40 | 40 linii na czas | darmowy |
| Blitz 2:00 | jak najwięcej punktów w 2 minuty | darmowy |
| Wyzwanie dnia | ten sam układ dla wszystkich danego dnia, +30 💎 raz dziennie | darmowy |
| Chaos | klocki z 5 kwadratów, plansza 12×22 | 600 💎 albo VIP / Pass |
| Zen | bez przegranej | 400 💎 albo VIP / Pass |

**Rozgrywka:** schowek, podgląd następnych klocków, cień lądowania, obrót z odbiciem od ścian, combo, bonus za 4 linie naraz („NOVA!”), czysta plansza, sterowanie gestami i przyciskami, wibracje, efekty dźwiękowe (syntezowane w kodzie, bez plików audio; przełącznik w ustawieniach).

**15 języków:** angielski (domyślny), niemiecki, francuski, hiszpański, włoski, portugalski, niderlandzki, polski, szwedzki, czeski, ukraiński, turecki, japoński, koreański, chiński uproszczony. Gra sama wybiera język telefonu; gracz może go zmienić w *Ustawieniach*. Jeśli języka telefonu nie ma na liście – angielski.

**Boostery** (za 💎): 💣 Bomba (czyści 5×5), ⚡️ Laser (2 dolne wiersze), ⏳ Spowolnienie, 📏 Linia.

**Zatrzymywanie graczy:** poziom gracza i XP (awans = 💎), nagroda dnia przez 7 dni z rzędu, wyzwanie dnia, gwiazdki w kampanii, rekordy.

## Model zarobkowy

Waluta w grze: **diamenty 💎** – zdobywane w grze (powoli) albo kupowane (szybko). Wydawane na: kontynuację po przegranej (40 → 80 → 120 💎), boostery, motywy, odblokowanie trybów.

| Produkt | Typ (App Store Connect) | Product ID | Cena (propozycja) |
|---|---|---|---|
| 120 diamentów | Consumable | `com.twojafirma.blocknova.gems120` | 0,99 € |
| 650 diamentów | Consumable | `com.twojafirma.blocknova.gems650` | 4,99 € |
| 1400 diamentów | Consumable | `com.twojafirma.blocknova.gems1400` | 9,99 € |
| 4000 diamentów | Consumable | `com.twojafirma.blocknova.gems4000` | 19,99 € |
| Pakiet startowy (500 💎 + 3× każdy booster + motyw) | Non-Consumable | `com.twojafirma.blocknova.starterpack` | 1,99 € |
| VIP (×2 💎, wszystkie tryby i światy, motyw, darmowa kontynuacja) | Non-Consumable | `com.twojafirma.blocknova.vip` | 5,99 € |
| Nova Pass (60 💎 dziennie, ×2 XP, podwójna nagroda dnia, motyw Złoto, darmowa kontynuacja) | Auto-Renewable Subscription, grupa „Nova Pass”, 1 miesiąc, 1 tydzień za darmo | `com.twojafirma.blocknova.novapass.monthly` | 3,99 € / mies. |

**Ceny w euro:** w App Store Connect ustaw cenę bazową w euro (*Pricing → Base Country or Region*: np. Niemcy), a Apple przeliczy ją na waluty pozostałych krajów. Aplikacja nie ma wpisanych cen – w sklepie pokazuje cenę z App Store w walucie i formacie gracza (np. „4,99 €”, „€4.99”, „4,99 zł”). Lokalny plik testowy `BlockNova.storekit` używa sklepu niemieckiego, więc w symulatorze widać ceny w euro.

Miejsca, w których gra proponuje zakup: kontynuacja po przegranej, brak boostera w trakcie gry, zablokowany tryb lub świat, ekran wyniku („Z VIP zdobyłbyś ×2 💎”), karta Nova Pass na ekranie głównym.

## Uruchomienie (Mac z Xcode 16+)

```bash
brew install xcodegen
xcodegen generate
open CoinRush.xcodeproj
```

W Xcode wybierz schemat **BlockNova**, symulator iPhone'a i naciśnij ▶︎. Zakupy są symulowane z pliku `BlockNova.storekit` (nic nie płacisz).

## Publikacja Block Nova

Kroki jak dla Coin Rush (niżej), oraz dodatkowo:

1. Zamień `com.twojafirma` na swój prefiks w `project.yml`, `BlockNova/Store/StoreManager.swift` i `BlockNova.storekit`.
2. W App Store Connect utwórz 7 produktów z tabeli wyżej. Dla Nova Pass: *Subscriptions → Create Subscription Group* „Nova Pass”, okres 1 miesiąc, *Introductory Offer*: Free, 1 tydzień.
3. **Podmień linki** w `BlockNova/Views/Components.swift` (`LegalLinks`): polityka prywatności jest wymagana, a przy subskrypcji w opisie aplikacji musi być też link do warunków (EULA – domyślnie standardowa umowa Apple).
4. Kategoria: *Games → Puzzle*. Nie używaj w opisie ani słowach kluczowych nazw cudzych gier (np. znaków towarowych) – Apple odrzuca takie zgłoszenia.
5. **Języki w App Store:** aplikacja deklaruje 15 języków (foldery `*.lproj` i `CFBundleLocalizations`). W App Store Connect dodaj opis, słowa kluczowe i zrzuty ekranu w tych językach oraz nazwy i opisy 7 produktów (*In-App Purchases → Localization*) – przynajmniej po angielsku i niemiecku.

### Tłumaczenia

Wszystkie teksty gry są w jednym pliku: `tools/translations.py` (jeden wiersz = jeden tekst w 15 językach). Po zmianie uruchom:

```bash
python3 tools/translations.py
```

Skrypt sprawdza, czy w każdym języku są te same wstawki (`{n}`, `{p}`…), i zapisuje `BlockNova/Resources/translations.json` (aplikacja iOS) oraz teksty w `web-demo/index.html` (wersja w przeglądarce). Nowy język = nowa kolumna w skrypcie i wpis w `L10n.languages` (`BlockNova/Model/Localization.swift`). Przed publikacją warto dać tłumaczenia do sprawdzenia rodzimym użytkownikom.

## Struktura Block Nova

```
BlockNova/Engine     – logika gry bez UI: plansza, klocki, punktacja, tryby, 45 poziomów kampanii
BlockNova/Game       – pętla gry (CADisplayLink), rysowanie planszy w Canvas, wibracje, dźwięki (SoundFX)
BlockNova/Model      – zapis gracza (diamenty, XP, gwiazdki, rekordy, nagroda dnia), motywy, tłumaczenia (L10n)
BlockNova/Resources  – translations.json (15 języków), foldery *.lproj, ikona
tools/translations.py – źródło wszystkich tekstów gry
BlockNova/Store      – StoreManager: zakupy, subskrypcja, przywracanie, weryfikacja transakcji
BlockNova/Views      – menu, kampania, ekran gry, sklep, ekran subskrypcji, nagroda dnia, ustawienia
```

---

# 🪙 Coin Rush – gra iOS z mikropłatnościami

Gra zręcznościowa na iPhone'a: przesuwasz koszyk palcem, łapiesz spadające monety 🪙 i diamenty 💎, unikasz bomb 💣. Gra przyspiesza z czasem.

Technologia: **SwiftUI + SpriteKit + StoreKit 2**, iOS 16+, bez zewnętrznych bibliotek.

## Model zarobkowy (mikropłatności)

| Produkt | Typ (App Store Connect) | Product ID | Cena (propozycja) |
|---|---|---|---|
| 500 monet | Consumable | `com.twojafirma.coinrush.coins500` | 4,99 zł |
| 3000 monet | Consumable | `com.twojafirma.coinrush.coins3000` | 19,99 zł |
| 10 000 monet | Consumable | `com.twojafirma.coinrush.coins10000` | 49,99 zł |
| Podwójne monety (na zawsze) | Non-Consumable | `com.twojafirma.coinrush.doublecoins` | 14,99 zł |

Na co gracz wydaje monety:
- **Kontynuacja po przegranej** – 100 monet (raz na rundę),
- **Skórki koszyka** – od 250 do 5000 monet.

Jest też przycisk **„Przywróć zakupy”** (Apple go wymaga przy produktach niekonsumowalnych).

## Struktura projektu

```
project.yml                 – definicja projektu Xcode (XcodeGen)
CoinRush.storekit           – lokalna konfiguracja sklepu do testów w Xcode
CoinRush/App                – punkt wejścia aplikacji
CoinRush/Game               – rozgrywka (SpriteKit) i sesja gry
CoinRush/Store              – StoreManager: zakupy, przywracanie, weryfikacja transakcji
CoinRush/Model              – zapis stanu gracza, skórki
CoinRush/Views              – menu, ekran gry, sklep
CoinRush/Resources          – ikona, kolory, manifest prywatności
```

## Uruchomienie (potrzebny Mac z Xcode 16+)

```bash
brew install xcodegen
xcodegen generate
open CoinRush.xcodeproj
```

W Xcode wybierz symulator iPhone'a i naciśnij ▶︎. Sklep działa od razu – zakupy są symulowane z pliku `CoinRush.storekit` (nic nie płacisz). Historię testowych transakcji zobaczysz w *Debug → StoreKit → Manage Transactions*.

## Publikacja w App Store – krok po kroku

1. **Konto Apple Developer** – <https://developer.apple.com/programs/> (99 USD/rok).
2. **Umowa na aplikacje płatne** – App Store Connect → *Business* → podpisz „Paid Apps Agreement”, uzupełnij dane bankowe i podatkowe. Bez tego mikropłatności nie zadziałają.
3. **Zmień identyfikatory** – zamień `com.twojafirma` na własny prefiks w:
   - `project.yml` (`bundleIdPrefix`, `PRODUCT_BUNDLE_IDENTIFIER`) i wpisz swój `DEVELOPMENT_TEAM`,
   - `CoinRush/Store/StoreManager.swift` (`ProductID`),
   - `CoinRush.storekit` (`productID`).
   Potem ponownie `xcodegen generate`.
4. **Utwórz aplikację** w App Store Connect (*Apps → +*) z tym samym Bundle ID.
5. **Dodaj produkty** – *Monetization → In-App Purchases*: utwórz 4 produkty z tabeli powyżej (identyczne Product ID i typy), dodaj nazwę i opis po polsku, cenę oraz zrzut ekranu sklepu (wymagany do recenzji).
6. **Testy sandbox** – *Users and Access → Sandbox* → utwórz konto testowe i przetestuj zakupy na prawdziwym iPhonie (TestFlight).
7. **Wysyłka buildu** – w Xcode: *Product → Archive → Distribute App → App Store Connect*.
8. **Strona w sklepie** – zrzuty ekranu (iPhone 6,9″ i 6,5″), opis, słowa kluczowe, kategoria *Games → Arcade*, ocena wiekowa, **link do polityki prywatności** (wymagany), w sekcji *App Privacy* zaznacz „Data Not Collected”.
9. **Dołącz produkty IAP do pierwszej wersji** (przy pierwszym zgłoszeniu muszą być wysłane razem z aplikacją) i kliknij *Submit for Review*.

## Uwagi

- Monety są zapisywane lokalnie (`UserDefaults`). Każda transakcja jest naliczana tylko raz. Przy większej skali warto dodać własny serwer i weryfikację transakcji po stronie serwera (App Store Server API).
- Jeśli dodajesz nowe pakiety monet, dopisz je w `ProductID.coinAmounts` i w App Store Connect.
- GitHub Actions (`.github/workflows/ios-build.yml`) kompiluje projekt na macOS przy każdym pushu.
