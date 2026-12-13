# Plan: sprzedaż szablonu gry iOS online (0 zł, 3 h dziennie, bez kontaktu z klientem)

## Pomysł
Coin Rush to gotowy, działający szablon gry iOS z mikropłatnościami (SwiftUI + SpriteKit + StoreKit 2, ~1100 linii, bez zależności).
Sprzedajesz **kod źródłowy jako produkt cyfrowy** programistom, którzy chcą szybko wydać własną grę albo nauczyć się StoreKit 2.
Klient płaci → platforma automatycznie wysyła plik ZIP. Zero rozmów, zero spotkań.

## Gdzie sprzedawać (wszystko darmowe na start)
| Platforma | Prowizja (orientacyjnie, sprawdź aktualną) | Uwagi |
|---|---|---|
| Gumroad | ok. 10% + opłata za płatność | najprostszy start, sam rozlicza VAT |
| itch.io | sam ustalasz udział (domyślnie 10%) | dużo twórców gier |
| Lemon Squeezy | ok. 5% + opłata | alternatywa dla Gumroad |

Cena: **19 USD** (wersja podstawowa). Później: 39 USD „Pro” z dodatkami (więcej skórek, ranking, reklamy nagradzane).

## Dni 1–3: przygotowanie produktu (≈ 9 h)
1. Nagraj 30-sekundowy film z gry i 4–5 zrzutów ekranu (gra, sklep, skórki).
   ⚠️ Potrzebny Mac z Xcode (symulator). Bez Maca: pożycz go na godzinę albo poproś mnie o skonfigurowanie zrzutów ekranu w GitHub Actions (działa na macOS w chmurze).
2. Spakuj projekt: `git archive --format=zip -o CoinRush-template.zip HEAD` (bez folderu `sprzedaz/`).
3. Załóż konto Gumroad, wklej opis z `gumroad-listing-en.md`, dodaj licencję z `LICENSE-COMMERCIAL.md`.

## Dni 4–30: ruch na stronie sprzedaży (3 h dziennie)
- **1 h** – 1 krótki film dziennie (TikTok + YouTube Shorts + Instagram Reels). Scenariusze w `posty-tiktok.md`.
- **1 h** – wartościowe posty (nie spam!): r/iOSProgramming, r/swift, r/indiedev, dev.to, Medium. Np. artykuł „Jak zrobiłem StoreKit 2 bez serwera” z linkiem na końcu.
- **1 h** – ulepszanie produktu na podstawie pytań w komentarzach (nowe skórki, tryby gry) = argumenty do wersji Pro.

## Realne oczekiwania
- Pierwsza sprzedaż: najczęściej po 1–4 tygodniach regularnego publikowania. Może być szybciej, może wolniej.
- Bez publikowania treści sprzedaż będzie bliska zeru – sama strona w Gumroad nie przyciąga ludzi.
- Każdy kolejny szablon (np. gra „runner”, aplikacja z subskrypcją) to kolejny produkt w tym samym sklepie.

## Formalności (Polska)
- Mały przychód można prowadzić jako **działalność nierejestrowana** (limit kwartalny = 225% płacy minimalnej, w 2026 r. ok. 10 800 zł). Przychód rozliczasz w PIT. Sprawdź aktualne zasady na biznes.gov.pl.
- Musisz mieć ukończone 18 lat, żeby założyć konto w Gumroad/Stripe/PayPal.
