# ChatGPT Monitor – Windows v0.8.0

Niezależna, nieoficjalna nakładka na górną belkę aplikacji ChatGPT dla Windows. Pokazuje rzeczywiste wykorzystanie limitu zwracanego przez Codex, bez szacowania liczby wiadomości.

## Jak działa
- PLUS (lub inny zwrócony plan), L7D (okno tygodniowe), procent wykorzystania i R (liczba dostępnych resetów).
- Przycisk odświeżania pobiera dane na żądanie przez lokalny Codex app-server, metodą account/rateLimits/read. Nie ma automatycznego odpytywania limitów.
- Najedź na pasek, aby zobaczyć termin resetu, jeśli jest dostępny. X zamyka monitor.
- Nakładka śledzi geometrię aktywnego okna ChatGPT co 500 ms, bez UI Automation. Maksymalna szerokość 880 px, wysokość 34 px; ukrywa się przy oknie węższym niż 900 px i przy przełączeniu do innej aplikacji.
- Jedna instancja; po pięciu sekundach bez procesów ChatGPT monitor kończy pracę.

## Wymagania i uruchomienie
Windows, .NET 10 SDK do kompilacji, Node.js (zalecane 20 lub nowsze), Codex CLI oraz zalogowane konto ChatGPT. W PowerShell:
```powershell
npm install -g @openai/codex
codex login
codex login status
dotnet build .\desktop\native\Monitor.csproj -c Release
Start-Process .\desktop\native\bin\Release\net10.0-windows\Monitor.exe
```
Uruchom ChatGPT i kliknij odświeżanie. Plik read-limits.mjs musi pozostać obok programu. Nie uruchamiaj starszego overlay.ps1.

## Dane i ograniczenia
W testowanym planie Plus tygodniowy limit odpowiadał wspólnemu limitowi Codex, Work, agentów przestrzeni roboczej i ChatGPT for Excel. Zwykłe rozmowy nie wchodziły do tego limitu. Monitor pokazuje pierwsze dostępne okno limitu, nie wszystkie limity konta. Nie odczytuje treści rozmów ani nie wymaga podawania hasła w monitorze; korzysta z istniejącego logowania Codex. Kod nakładki nie wysyła danych do własnego serwera. Dostępność i format danych zależą od Codex i planu. Brak danych nie oznacza zerowego zużycia.

To zewnętrzna nakładka, nie oficjalna wtyczka OpenAI. Może zasłaniać elementy belki przy innych układach lub skalowaniu. Wersja zaakceptowana wizualnie przez użytkownika na jego komputerze; brak pełnych testów na innych konfiguracjach. Dystrybucja źródłowa, bez instalatora i podpisu cyfrowego.

## Historia
v05: przeniesienie na górną belkę, usunięcie UI Automation.
v06–v07: poprawa przycisków, graficzne symbole i obwódki.
v08: ograniczenie szerokości do 880 px, wyśrodkowanie. Kod aplikacji: commit 48c21a5d0528fade12c50ce454cf5f43f33ab13a.

## Autorstwo i sposób powstania projektu

Projekt powstał z inicjatywy Rafała Kotyły, który nie jest programistą. Jest autorem koncepcji, założeń funkcjonalnych oraz sposobu prezentacji danych.

Całość prac programistycznych została wykonana przez sztuczną inteligencję ChatGPT pod jego kierownictwem. Autor moderował proces tworzenia oprogramowania, określał wymagania, przeprowadzał testy użytkowe, identyfikował niedoskonałości oraz podejmował decyzje dotyczące dalszego rozwoju projektu.

Projekt stanowi praktyczny przykład współpracy człowieka nieposiadającego umiejętności programistycznych ze sztuczną inteligencją w procesie tworzenia funkcjonalnego oprogramowania.

**Autor projektu i kierownik prac:** Rafał Kotyła  
**Realizacja programistyczna:** ChatGPT (OpenAI)

## Test użytkowy wydania 0.8.0

6 grudnia 2026 r. Rafał Kotyła przetestował poprawiony polskojęzyczny instalator, zainstalował i uruchomił aplikację na swoim komputerze z Windows oraz potwierdził jej prawidłowe działanie. Jest to potwierdzenie testu na jednym stanowisku, nie certyfikacja zgodności ze wszystkimi konfiguracjami Windows.

## Pierwsze uruchomienie – ważne

Po uruchomieniu monitora i otwarciu aplikacji ChatGPT kliknij ikonę odświeżania (okrągła strzałka), znajdującą się bezpośrednio obok przycisku zamknięcia (X) na pasku monitora. Dopiero wtedy program pobierze aktualne dane o wykorzystaniu limitu. Odczyt nie odbywa się automatycznie; aby zaktualizować dane, ponownie kliknij ikonę odświeżania.
