# Wektor

Wektor to polski asystent głosowy, który prowadzi rozmowę na komputerze użytkownika. Whisper zamienia nagranie na tekst, Qwen3 8B przygotowuje odpowiedź, a Piper odczytuje ją po polsku. Po pobraniu modeli można odłączyć internet.

**[Pobierz wydanie próbne](https://pnieradko.pro/download/)** · [Instrukcja krok po kroku](https://pnieradko.pro/wektor/)

![Okno rozmowy Wektora na macOS](https://download.pnieradko.pro/wektor-podglad/1.0-beta.1/Wektor-macOS.png)

## Wybierz wersję

| | macOS | Windows |
|---|---|---|
| Wymagania | Apple Silicon, macOS 27.2 lub nowszy | Windows 11 x64 |
| Interfejs | Natywna aplikacja z mikrofonem, czatem i czterema motywami | Czat i nagrywanie w lokalnej przeglądarce |
| Funkcje | Rozmowa, lokalni agenci, zapisywanie kodu w wybranym folderze | Rozmowa tekstowa i głosowa |

Zalecane są 16 GB RAM i około 15 GB wolnego miejsca. Małe paczki instalacyjne pobierają modele przy pierwszej konfiguracji.

## Pierwsze uruchomienie

**Mac.** Rozpakuj Wektor-macOS.zip, zainstaluj i otwórz [Ollama](https://ollama.com/download/mac), a następnie kliknij dwukrotnie Instaluj.command. Jeśli macOS uruchomi instalator narzędzi Apple, po jego zakończeniu ponownie otwórz Instaluj.command. Po pobraniu modeli kliknij **Nagraj pytanie** i zezwól na mikrofon. Przy kolejnych uruchomieniach otwieraj **Wektor Release** z folderu Aplikacje w katalogu domowym.

**Windows.** Kliknij Wektor-Windows.zip prawym przyciskiem, wybierz **Wyodrębnij wszystkie** i otwórz wypakowany folder. Uruchom Instaluj.cmd i pozostaw okno otwarte. W przeglądarce wpisz pytanie lub nagraj je mikrofonem i kliknij **Wyślij**. Kolejnym razem wystarczy Uruchom.cmd.

## Status wydania

Wersja 1.0-beta.1 jest przeznaczona do testów. Na używanym Macu sprawdzono rozpoznawanie polskiego nagrania, odpowiedź modelu i zapis pliku przez agenta. Osobnej weryfikacji wymagają instalacja na czystym Macu oraz uruchomienie na Windowsie. Pakiet macOS ma podpis ad hoc i nie ma notaryzacji Apple.
