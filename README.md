# Codex Usage Desk

Lokalny klient rozmów oparty na oficjalnym **Codex app-server**. Nad rozmową stale pokazuje pasek z postępem planu, dostępnymi limitami konta oraz danymi o tokenach i kontekście.

## Ważne: osobne okno rozmowy

To osobny klient Codexa z własnym oknem rozmowy. Oficjalna aplikacja Codex nie udostępnia obecnie opisanego, wspieranego mechanizmu dodania stałego paska do jej natywnego okna. Projekt korzysta z oficjalnego protokołu app-server, aby wyświetlić rozmowę i monitor razem, w jednym widoku. Nie modyfikuje ani nie wstrzykuje kodu do aplikacji Codex.

## Jakie dane pokazuje

- **Postęp zadania — mierzony ze zdarzeń planu:** procent wynika wyłącznie z jawnych kroków planu otrzymanych z app-servera. Jeśli rozmowa nie ma planu, aplikacja pokazuje „Brak planu”; nie wylicza fikcyjnego procentu z długości odpowiedzi.
- **Limity konta — odczytane z app-servera:** źródłem jest `account/rateLimits/read`. Gdy serwer nie zwraca danego okna limitu, widnieje „Niedostępne”. Aplikacja nie zgaduje liczby ani resetu limitu.
- **Tokeny i kontekst — szacunki, gdy protokół tak je oznacza:** wykorzystanie kontekstu pokazuje procent tylko wtedy, gdy dostępna jest liczba tokenów i rozmiar okna kontekstu. Brakujące dane są oznaczone jako niedostępne.
- **Stan rozmowy i czas trwania:** aktualizowane na podstawie zdarzeń tur rozmowy w app-serverze.

Dostępność poszczególnych pól zależy od wersji Codex app-server oraz bieżącego konta. Protokół app-server jest eksperymentalny i może się zmieniać. Projekt nie odczytuje nieudokumentowanych endpointów ani elementów DOM. Nie pokazuje limitów, których źródło nie udostępnia.

## Wymagania

- Node.js w wersji 20 lub nowszej.
- Oficjalny Codex CLI dostępny w systemie jako `codex`.
- Zalogowane konto Codex skonfigurowane zwykłym przepływem aplikacji lub CLI.

## Uruchomienie

W katalogu projektu uruchom:

```powershell
node server.mjs
```

Następnie otwórz adres [http://127.0.0.1:4318](http://127.0.0.1:4318).

Zmienną `CODEX_BIN` można ustawić, aby wskazać inny plik wykonywalny CLI, a `PORT`, aby wybrać inny port.

Serwer nasłuchuje wyłącznie na `127.0.0.1`. Projekt nie kopiuje tokenów app-server ani danych logowania do repozytorium. Nie wystawiaj lokalnego serwera do sieci.

## Testy

```powershell
node --test
```

Testy sprawdzają normalizację dostępnych danych oraz to, że brakujące pomiary i procent planu nie są zmyślane.

## Wersjonowanie i licencja

Projekt ma własną wersję w pliku `package.json`. Wydania oznaczane są tagami `vMAJOR.MINOR.PATCH`. Kod projektu udostępniono na licencji MIT — szczegóły zawiera plik [LICENSE](LICENSE).

Codex app-server i Codex CLI są produktami OpenAI. Ta niezależna aplikacja nie jest oficjalnym produktem ani rozszerzeniem OpenAI. Schematy protokołu wykorzystane podczas prac powstały z lokalnej wersji CLI i nie są dołączane do projektu.
