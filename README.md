# HyperPS Manager

Konsolowy menedżer Microsoft Hyper-V w PowerShellu.

## Wymagania
- Windows Server / Windows z rolą Hyper-V i modułem PowerShell Hyper-V.
- Windows PowerShell 5.1 lub nowszy.
- Uruchomienie jako Administrator.
- Internet tylko do sprawdzania aktualizacji.

## Uruchomienie

### Pobranie i uruchomienie na Windows Server Core / bez GUI

Program działa w konsoli PowerShell i nie wymaga pulpitu graficznego. Skrypt jest zapisany w czystym ASCII, aby uniknąć problemów z kodowaniem Windows PowerShell 5.1. Na Windows Server Core zaloguj się przez konsolę, SSH lub zdalną sesję PowerShell, uruchom PowerShell jako Administrator i wykonaj:

```powershell
curl.exe -fL "https://raw.githubusercontent.com/mariuszjarota/hyperps-manager/main/HyperPS-Manager.ps1" -o "HyperPS-Manager.ps1"
Set-ExecutionPolicy -Scope Process Bypass -Force
.\HyperPS-Manager.ps1
```

Używamy jawnie `curl.exe`, ponieważ w Windows PowerShell polecenie `curl` może być aliasem `Invoke-WebRequest`. Opcja `-fL` powoduje obsługę błędów HTTP i podążanie za przekierowaniami.

Możesz też pobrać i uruchomić skrypt jedną komendą z `cmd.exe` uruchomionego jako Administrator:

```cmd
curl.exe -fL "https://raw.githubusercontent.com/mariuszjarota/hyperps-manager/main/HyperPS-Manager.ps1" -o "%TEMP%\HyperPS-Manager.ps1" && powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%TEMP%\HyperPS-Manager.ps1"
```

Nie jest potrzebny monitor, pulpit graficzny ani przeglądarka. Wymagane są uprawnienia Administratora oraz dostęp do GitHub, aby pobrać skrypt. Sam menedżer działa tekstowo w konsoli.

### Uruchomienie z wcześniej pobranego pliku

Uruchom PowerShell jako Administrator w katalogu, w którym znajduje się skrypt:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\HyperPS-Manager.ps1
```

Przy starcie program sprawdza aktualizację z gałęzi `main`. Jeśli wykryje zmianę, pyta o pobranie, zachowuje kopię `.bak` i uruchamia nową wersję. Gdy GitHub jest niedostępny, kontynuuje na wersji lokalnej.

## Funkcje w wersji 1.2.0

### Kreator VM
- Wybór katalogu maszyny przez nawigację po folderach i dyskach.
- Generacja 1/2, RAM, liczba vCPU i istniejący vSwitch.
- Świadomy wybór dysku: **utwórz nowy VHDX / podłącz istniejący VHD lub VHDX / utwórz VM bez dysku**.
- Istniejący dysk wybierany z przeglądarki folderów; program pokazuje rozmiar i typ przed zatwierdzeniem.

### Dyski
- Podłączanie istniejących VHD/VHDX przez przeglądarkę folderów.
- Tworzenie dynamicznych VHDX w wybranym folderze.
- Lista dysków VM i bezpieczne odłączanie bez kasowania pliku.
- Lista fizycznych dysków hosta.
- Pass-through fizycznego dysku do VM.

### Maszyny i sieć
- Lista VM, start, wyłączenie, zapis stanu, wymuszone wyłączenie i restart.
- Zmiana liczby vCPU i RAM.
- Tworzenie External vSwitch na aktywnej karcie fizycznej.
- VLAN Access, Trunk i Untagged dla kart VM.

## Nawigacja po dyskach i folderach
W przeglądarce:
- wybierz numer folderu, aby wejść do środka;
- wpisz `..`, aby przejść poziom wyżej;
- wpisz `D`, aby wybrać inny dysk;
- wybierz numer pliku VHD/VHDX, aby go wskazać;
- wpisz `Q`, aby anulować.

Nie trzeba ręcznie wpisywać pełnych ścieżek do plików dysków.

## Bezpieczeństwo i uwagi
- Podłączenie istniejącego VHD/VHDX nie kopiuje go i nie zmienia jego zawartości. Przed podłączeniem sprawdź, czy nie jest używany przez inną VM.
- Kreator nie tworzy dysku, jeśli wybierzesz opcję bez dysku lub istniejący dysk.
- Odłączenie dysku usuwa tylko przypisanie do VM; plik pozostaje na miejscu.
- Pass-through wymaga stanu Offline na hoście. Skrypt blokuje dyski systemowe i rozruchowe, pokazuje numer seryjny i wymaga potwierdzenia.
- Nie udostępniaj jednego zwykłego VHDX kilku uruchomionym VM jednocześnie.
- Utworzenie External vSwitch może przerwać łączność hosta. Na serwerze zarządzanym zdalnie zapewnij konsolę out-of-band lub alternatywną ścieżkę dostępu.
- Przed zmianami na dyskach z danymi wykonaj kopię zapasową.

## Testy
Testy statyczne Pester sprawdzają składnię przez parser Windows PowerShell 5.1, kodowanie ASCII, wersję i obecność kluczowych funkcji. Są w katalogu `tests`. Uruchom:

```powershell
Install-Module Pester -MinimumVersion 5.0.0 -Scope CurrentUser
Invoke-Pester .\tests
```

GitHub Actions uruchamia testy na Windows PowerShell 5.1. To testy statyczne/parsera, nie testy integracyjne na prawdziwym Hyper-V. Operacje na VM, vSwitch i dyskach należy zweryfikować na testowym hoście przed użyciem produkcyjnym.

## Ograniczenia
- Interfejs jest tekstowy.
- VLAN fizycznego switcha musi być skonfigurowany osobno na switchu sprzętowym.
- Brak jeszcze migracji VM między hostami i zarządzania klastrem.
