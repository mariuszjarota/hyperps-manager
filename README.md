# HyperPS Manager

Lekki, interaktywny menedżer Microsoft Hyper-V napisany w PowerShellu.

## Wymagania

- Windows Server / Windows z rolą Hyper-V i modułem PowerShell Hyper-V.
- PowerShell 5.1 lub nowszy.
- Uruchomienie jako Administrator.
- Dostęp do Internetu jest potrzebny wyłącznie do sprawdzenia aktualizacji.

## Uruchomienie

Uruchom PowerShell jako Administrator i wykonaj:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\HyperPS-Manager.ps1
```

Skrypt przy starcie sprawdza plik na gałęzi `main` repozytorium GitHub. Jeśli wykryje różnicę, zapyta o pobranie aktualizacji. Przed podmianą tworzy kopię `.bak`, a następnie uruchamia nową wersję w osobnym procesie PowerShell. Jeśli GitHub jest niedostępny, można kontynuować pracę na lokalnej wersji.

## Funkcje

1. Lista maszyn wirtualnych.
2. Tworzenie VM (generacja 1/2, RAM, katalog, opcjonalny dysk VHDX i istniejący vSwitch).
3. Start, łagodne wyłączenie, zapis stanu, wymuszone wyłączenie i restart VM.
4. Podłączenie istniejącego VHD/VHDX.
5. Utworzenie i podłączenie dynamicznego VHDX.
6. Wyświetlenie dysków przypisanych do VM.
7. Przekazanie dysku fizycznego do VM (pass-through).
8. Utworzenie zewnętrznego vSwitch na aktywnej fizycznej karcie sieciowej.
9. Konfiguracja VLAN Access, Trunk i Untagged dla kart VM.

## Ważne uwagi dotyczące dysków

- Podłączenie istniejącego VHD/VHDX nie kopiuje pliku i nie zmienia jego zawartości. Przed podłączeniem upewnij się, że plik nie jest aktywnie używany przez inną maszynę.
- Pass-through wymaga przełączenia dysku hosta w stan Offline. Skrypt blokuje dyski systemowe i rozruchowe, pokazuje numer seryjny i wymaga potwierdzenia.
- Nie podłączaj tego samego dysku do kilku uruchomionych maszyn, jeśli system plików i scenariusz nie obsługują współdzielenia.
- Zmiana vSwitch może na chwilę przerwać połączenie sieciowe hosta. Przy zarządzaniu zdalnym wykonuj tę operację z konsoli out-of-band lub po zapewnieniu alternatywnej ścieżki dostępu.
- Przed operacjami na nośnikach zawierających ważne dane wykonaj kopię zapasową.

## Aktualizacje

Źródłem aktualizacji jest plik `HyperPS-Manager.ps1` z gałęzi `main`. Wersja w nagłówku i kodzie aplikacji powinna być podbijana przy wydaniu nowej wersji. Aktualizator nie instaluje modułów ani dodatkowego oprogramowania.

## Testy

W katalogu `tests` znajduje się zestaw testów statycznych Pester. Uruchom je na maszynie z PowerShell 5.1+:

```powershell
Install-Module Pester -Scope CurrentUser
Invoke-Pester .\tests
```

Testy statyczne nie zastępują prób na hoście testowym Hyper-V. Przed użyciem na produkcyjnym hoście sprawdź tworzenie VM, podłączanie VHDX, pass-through i VLAN na środowisku testowym.

## Ograniczenia obecnej wersji

- Zarządzanie odbywa się w konsoli tekstowej.
- Skrypt nie tworzy ani nie konfiguruje fizycznych VLAN na switchu sprzętowym.
- Nie wykonuje automatycznego formatowania ani inicjalizacji dysków fizycznych.
- Nie wykonuje automatycznej migracji maszyn ani konwersji dysków.
