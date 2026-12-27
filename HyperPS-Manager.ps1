# HyperPS Manager
# Version: 1.2.0
#requires -Version 5.1
#requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
$AppVersion = '1.2.0'
$RawScript = 'https://raw.githubusercontent.com/mariuszjarota/hyperps-manager/main/HyperPS-Manager.ps1'

function Confirm-Action([string]$Text) {
    (Read-Host "$Text [t/N]") -match '^(t|tak|y|yes)$'
}
function Read-Required([string]$Text) {
    do { $v = (Read-Host $Text).Trim() } while ([string]::IsNullOrWhiteSpace($v))
    return $v
}
function Pause-Menu { [void](Read-Host 'Enter - powrot do menu') }

function Check-Updates {
    Write-Host 'Sprawdzam GitHub...' -ForegroundColor DarkGray
    $remoteFile = $null
    try {
        $r = Invoke-WebRequest -Uri $RawScript -UseBasicParsing -TimeoutSec 15
        $remote = [string]$r.Content
        $remote = $remote.TrimStart([char]0xFEFF)
        if ($remote.Length -lt 1000 -or $remote -notmatch '(?m)^# Version:\s*\d') { throw 'Nieprawidlowy plik aktualizacji.' }
        $local = $PSCommandPath
        if ([string]::IsNullOrWhiteSpace($local) -or -not (Test-Path -LiteralPath $local)) { return }
        $remoteFile = Join-Path $env:TEMP ('HyperPS-' + [guid]::NewGuid().ToString('N') + '.ps1')
        [IO.File]::WriteAllText($remoteFile, $remote, (New-Object Text.UTF8Encoding($false)))
        $parseTokens = $null
        $parseErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($remoteFile, [ref]$parseTokens, [ref]$parseErrors)
        if ($parseErrors.Count -gt 0) { throw ('Downloaded update has PowerShell syntax errors: ' + $parseErrors[0].Message) }
        $localText = [IO.File]::ReadAllText($local).TrimStart([char]0xFEFF)
        $localText = $localText.Replace(([string][char]13)+([string][char]10),[string][char]10).TrimEnd([char]10)
        $remoteText = $remote.Replace(([string][char]13)+([string][char]10),[string][char]10).TrimEnd([char]10)
        if ($localText -eq $remoteText) {
            Remove-Item -LiteralPath $remoteFile -Force
            $remoteFile = $null
            Write-Host "Wersja $AppVersion jest aktualna." -ForegroundColor Green
            return
        }
        $v = 'nowsza'
        if ($remote -match '(?m)^# Version:\s*(\S+)') { $v = $Matches[1] }
        Write-Host "Dostepna wersja: $v" -ForegroundColor Yellow
        if (-not (Confirm-Action 'Pobrac i uruchomic nowa wersje?')) { return }
        $backup = "$local.bak"
        Copy-Item -LiteralPath $local -Destination $backup -Force
        try {
            $replacement = "$local.new"
            Copy-Item -LiteralPath $remoteFile -Destination $replacement -Force
            Move-Item -LiteralPath $replacement -Destination $local -Force
        }
        catch {
            if (Test-Path -LiteralPath $backup) { Copy-Item -LiteralPath $backup -Destination $local -Force }
            throw
        }
        Write-Host 'Aktualizacja pobrana. Uruchamiam nowa wersje.' -ForegroundColor Green
        Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $local + '"')
        exit
    }
    catch { Write-Warning "Aktualizacja niedostepna: $($_.Exception.Message). Pracuje na lokalnej wersji." }
    finally {
        if ($remoteFile -and (Test-Path -LiteralPath $remoteFile)) { Remove-Item -LiteralPath $remoteFile -Force -ErrorAction SilentlyContinue }
    }
}

function Require-HyperV {
    if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue)) { throw 'Brak modulu Hyper-V. Zainstaluj role i narzedzia Hyper-V.' }
}
function Select-VM {
    $items = @(Get-VM | Sort-Object Name)
    if ($items.Count -eq 0) { Write-Warning 'Brak maszyn.'; return $null }
    for ($i=0; $i -lt $items.Count; $i++) { Write-Host ("[{0}] {1} - {2}" -f ($i+1),$items[$i].Name,$items[$i].State) }
    $n = 0
    if (-not [int]::TryParse((Read-Host 'Numer VM'),[ref]$n) -or $n -lt 1 -or $n -gt $items.Count) { throw 'Nieprawidlowy wybor VM.' }
    return $items[$n-1]
}

function Select-FileByBrowser {
    param([string[]]$Extensions = @('.vhd','.vhdx'), [string]$Title = 'Wybierz plik')
    $current = (Get-Location).Path
    while ($true) {
        Write-Host ''
        Write-Host "=== $Title ===" -ForegroundColor Cyan
        Write-Host "Folder: $current" -ForegroundColor DarkCyan
        Write-Host '[..] Folder nadrzedny | [D] Dyski | [Q] Anuluj'
        $dirs = @()
        $files = @()
        try {
            $dirs = @(Get-ChildItem -LiteralPath $current -Directory -Force -ErrorAction Stop | Sort-Object Name)
            $files = @(Get-ChildItem -LiteralPath $current -File -Force -ErrorAction Stop | Where-Object { $Extensions -contains $_.Extension.ToLowerInvariant() } | Sort-Object Name)
        } catch { Write-Warning "Nie mozna odczytac folderu: $($_.Exception.Message)" }
        $index = 1
        foreach ($dir in $dirs) {
            Write-Host ("[{0}] <DIR> {1}" -f $index,$dir.Name)
            $index++
        }
        foreach ($file in $files) {
            Write-Host ("[{0}] {1} ({2:N1} MB)" -f $index,$file.Name,($file.Length/1MB))
            $index++
        }
        $answer = (Read-Host 'Numer / .. / D / Q').Trim()
        if ($answer -match '^(q|quit|x)$') { return $null }
        if ($answer -match '^(d|disks)$') {
            $drives = @(Get-PSDrive -PSProvider FileSystem | Sort-Object Name)
            for ($i=0; $i -lt $drives.Count; $i++) { Write-Host ("[{0}] {1}:" -f ($i+1),$drives[$i].Name) }
            $driveChoice = 0
            if ([int]::TryParse((Read-Host 'Numer dysku'),[ref]$driveChoice) -and $driveChoice -ge 1 -and $driveChoice -le $drives.Count) { $current = $drives[$driveChoice-1].Root }
            continue
        }
        if ($answer -eq '..') {
            $parent = Split-Path -Parent $current
            if ($parent -and $parent -ne $current) { $current = $parent }
            else { Write-Host 'Jestes w katalogu glownym dysku.' -ForegroundColor DarkGray }
            continue
        }
        $choice = 0
        if (-not [int]::TryParse($answer,[ref]$choice)) { Write-Warning 'Nieprawidlowy wybor.'; continue }
        if ($choice -ge 1 -and $choice -le $dirs.Count) {
            $current = $dirs[$choice-1].FullName
            continue
        }
        $fileIndex = $choice - $dirs.Count - 1
        if ($fileIndex -ge 0 -and $fileIndex -lt $files.Count) {
            return $files[$fileIndex].FullName
        }
        Write-Warning 'Nieprawidlowy numer.'
    }
}

function Select-FolderByBrowser {
    $current = (Get-Location).Path
    while ($true) {
        Write-Host ''
        Write-Host '=== Wybierz katalog VM ===' -ForegroundColor Cyan
        Write-Host "Folder: $current" -ForegroundColor DarkCyan
        Write-Host '[0] Uzyj tego katalogu | [..] Wyzej | [D] Dyski | [Q] Anuluj'
        try { $dirs = @(Get-ChildItem -LiteralPath $current -Directory -Force -ErrorAction Stop | Sort-Object Name) }
        catch { $dirs = @(); Write-Warning $_.Exception.Message }
        for ($i=0; $i -lt $dirs.Count; $i++) { Write-Host ("[{0}] {1}" -f ($i+1),$dirs[$i].Name) }
        $answer = (Read-Host 'Wybor').Trim()
        if ($answer -match '^(q|x)$') { return $null }
        if ($answer -eq '0') { return $current }
        if ($answer -match '^(d|disks)$') {
            $drives = @(Get-PSDrive -PSProvider FileSystem | Sort-Object Name)
            for ($i=0; $i -lt $drives.Count; $i++) { Write-Host ("[{0}] {1}:" -f ($i+1),$drives[$i].Name) }
            $n=0
            if ([int]::TryParse((Read-Host 'Numer dysku'),[ref]$n) -and $n -ge 1 -and $n -le $drives.Count) { $current=$drives[$n-1].Root }
            continue
        }
        if ($answer -eq '..') {
            $parent=Split-Path -Parent $current
            if ($parent -and $parent -ne $current) { $current=$parent }
            continue
        }
        $n=0
        if ([int]::TryParse($answer,[ref]$n) -and $n -ge 1 -and $n -le $dirs.Count) { $current=$dirs[$n-1].FullName; continue }
        Write-Warning 'Nieprawidlowy wybor.'
    }
}

function Show-VMs {
    $v = @(Get-VM | Sort-Object Name)
    if ($v.Count -eq 0) { Write-Host 'Brak maszyn.'; return }
    $v | Format-Table Name,State,Generation,ProcessorCount,CPUUsage,MemoryAssigned,Uptime -AutoSize
}

function New-ManagedVM {
    Write-Host '--- Kreator nowej maszyny wirtualnej ---' -ForegroundColor Cyan
    $name = Read-Required 'Nazwa VM'
    if (Get-VM -Name $name -ErrorAction SilentlyContinue) { throw 'VM o tej nazwie juz istnieje.' }

    Write-Host 'Wybierz lokalizacje plikow maszyny:'
    $root = Select-FolderByBrowser
    if (-not $root) { Write-Host 'Anulowano kreator.'; return }
    $vmDir = Join-Path $root $name
    if (Test-Path -LiteralPath $vmDir) { throw "Katalog docelowy juz istnieje: $vmDir" }

    $gen = Read-Host 'Generacja 1 lub 2 [2]'
    if ([string]::IsNullOrWhiteSpace($gen)) { $gen='2' }
    if ($gen -notin @('1','2')) { throw 'Generacja musi wynosic 1 albo 2.' }
    $ram=0
    if (-not [int]::TryParse((Read-Host 'RAM w GB'),[ref]$ram) -or $ram -lt 1) { throw 'Nieprawidlowy RAM.' }
    $cpu=0
    if (-not [int]::TryParse((Read-Host 'Liczba vCPU [2]'),[ref]$cpu)) { $cpu=2 }
    if ($cpu -lt 1 -or $cpu -gt 256) { throw 'Liczba vCPU musi miescic sie w zakresie 1-256.' }

    $switches = @(Get-VMSwitch | Sort-Object Name)
    $switch = $null
    if ($switches.Count -gt 0) {
        Write-Host 'Przelaczniki sieciowe:'
        for ($i=0; $i -lt $switches.Count; $i++) { Write-Host ("[{0}] {1} ({2})" -f ($i+1),$switches[$i].Name,$switches[$i].SwitchType) }
        $switchAnswer = Read-Host 'Numer vSwitch (Enter = bez sieci)'
        if ($switchAnswer) {
            $sn=0
            if (-not [int]::TryParse($switchAnswer,[ref]$sn) -or $sn -lt 1 -or $sn -gt $switches.Count) { throw 'Nieprawidlowy wybor vSwitch.' }
            $switch=$switches[$sn-1].Name
        }
    }

    Write-Host ''
    Write-Host 'Konfiguracja dysku systemowego:' -ForegroundColor Cyan
    Write-Host '1. Utworz nowy dynamiczny VHDX'
    Write-Host '2. Podlacz istniejacy VHD/VHDX (wybor po folderach)'
    Write-Host '3. Nie dodawaj dysku'
    $diskMode = Read-Host 'Wybierz 1/2/3'
    $diskPath = $null
    $newDisk = $false
    switch ($diskMode) {
        '1' {
            $gb=0
            if (-not [int]::TryParse((Read-Host 'Pojemnosc dysku w GB'),[ref]$gb) -or $gb -lt 1) { throw 'Nieprawidlowy rozmiar dysku.' }
            $diskPath = Join-Path $vmDir ($name + '.vhdx')
            $newDisk = $true
        }
        '2' {
            $diskPath = Select-FileByBrowser -Title 'Wybierz istniejacy dysk VM'
            if (-not $diskPath) { Write-Host 'Anulowano wybor dysku.'; return }
            $vhd = Get-VHD -Path $diskPath
            Write-Host ("Wybrano: {0} | {1:N1} GB | {2}" -f $diskPath,($vhd.Size/1GB),$vhd.VhdType)
            if ($vhd.Attached) { throw 'Dysk jest juz podlaczony. Dla bezpieczenstwa nie mozna przypisac go ponownie.' }
            if (-not (Confirm-Action 'Uzyc tego istniejacego dysku bez kopiowania i konwersji?')) { return }
        }
        '3' { }
        default { throw 'Wybierz 1, 2 albo 3.' }
    }

    New-Item -ItemType Directory -Path $vmDir -Force | Out-Null
    if ($newDisk) { New-VHD -Path $diskPath -SizeBytes ($gb * 1GB) -Dynamic | Out-Null }
    $params = @{Name=$name;Generation=[int]$gen;MemoryStartupBytes=($ram * 1GB);Path=$vmDir}
    if ($switch) { $params.SwitchName=$switch }
    if ($diskPath) { $params.VHDPath=$diskPath }
    try {
        $created = New-VM @params
        Set-VMProcessor -VMName $name -Count $cpu
        Write-Host "Utworzono VM '$name' | vCPU: $cpu | RAM: $ram GB" -ForegroundColor Green
        if ($diskPath) { Write-Host "Dysk: $diskPath" -ForegroundColor Green } else { Write-Host 'VM utworzona bez dysku.' -ForegroundColor Yellow }
    }
    catch {
        if ($newDisk -and (Test-Path -LiteralPath $diskPath)) { Remove-Item -LiteralPath $diskPath -Force -ErrorAction SilentlyContinue }
        if (Get-VM -Name $name -ErrorAction SilentlyContinue) { Remove-VM -Name $name -Force -ErrorAction SilentlyContinue }
        throw
    }
}

function Add-ExistingDisk {
    $vm=Select-VM
    if (!$vm) { return }
    $path=Select-FileByBrowser -Title "Wybierz VHD/VHDX do VM $($vm.Name)"
    if (!$path) { return }
    $info=Get-VHD -Path $path
    Write-Host ("Dysk: {0} | {1:N1} GB | {2}" -f $path,($info.Size/1GB),$info.VhdType)
    if ($info.Attached) { throw 'Dysk jest juz podlaczony. Dla bezpieczenstwa nie mozna przypisac go ponownie.' }
    $ctl='SCSI'
    if ($vm.Generation -eq 1) {
        $ctl=Read-Host 'Kontroler SCSI lub IDE [SCSI]'
        if ([string]::IsNullOrWhiteSpace($ctl)) { $ctl='SCSI' }
    }
    if ($ctl -notin @('SCSI','IDE') -or ($ctl -eq 'IDE' -and $vm.Generation -eq 2)) { throw 'Nieprawidlowy kontroler dla generacji VM.' }
    if (-not (Confirm-Action "Podlaczyc wskazany dysk do '$($vm.Name)'?")) { return }
    Add-VMHardDiskDrive -VMName $vm.Name -ControllerType $ctl -Path $path
    Write-Host 'Podlaczono istniejacy dysk.' -ForegroundColor Green
}

function New-DataDisk {
    $vm=Select-VM
    if (!$vm) { return }
    $folder=Select-FolderByBrowser
    if (!$folder) { return }
    $name=Read-Required 'Nazwa pliku (bez rozszerzenia)'
    if ($name -match '[\\/:*?"<>|]' -or $name -match '[. ]    $path=Join-Path $folder ($name + '.vhdx')
    if (Test-Path -LiteralPath $path) { throw 'Plik juz istnieje - odmowa nadpisania.' }
    $gb=0
    if (-not [int]::TryParse((Read-Host 'Rozmiar w GB'),[ref]$gb) -or $gb -lt 1) { throw 'Nieprawidlowy rozmiar.' }
    New-VHD -Path $path -SizeBytes ($gb * 1GB) -Dynamic | Out-Null
    try { Add-VMHardDiskDrive -VMName $vm.Name -ControllerType SCSI -Path $path }
    catch { Remove-Item -LiteralPath $path -Force; throw }
    Write-Host 'Utworzono i podlaczono dysk.' -ForegroundColor Green
}

function Show-Disks {
    $vm=Select-VM
    if (!$vm) { return }
    $drives=@(Get-VMHardDiskDrive -VMName $vm.Name)
    if (!$drives.Count) { Write-Host 'Ta VM nie ma podlaczonych dyskow.'; return }
    $drives | Format-Table ControllerType,ControllerNumber,ControllerLocation,Path,DiskNumber -AutoSize
}
function Remove-VMDisk {
    $vm=Select-VM
    if (!$vm) { return }
    $drives=@(Get-VMHardDiskDrive -VMName $vm.Name)
    if (!$drives.Count) { Write-Host 'Brak dyskow.'; return }
    for ($i=0; $i -lt $drives.Count; $i++) { Write-Host ("[{0}] {1} | {2}:{3}" -f ($i+1),$drives[$i].Path,$drives[$i].ControllerType,$drives[$i].ControllerLocation) }
    $n=0
    if (-not [int]::TryParse((Read-Host 'Numer dysku do odlaczenia'),[ref]$n) -or $n -lt 1 -or $n -gt $drives.Count) { throw 'Nieprawidlowy wybor.' }
    $drive=$drives[$n-1]
    Write-Warning 'Odlaczenie usuwa tylko przypisanie do VM; plik VHD/VHDX nie zostanie skasowany.'
    if (Confirm-Action "Odlaczyc $($drive.Path) od $($vm.Name)?") {
        Remove-VMHardDiskDrive -VMHardDiskDrive $drive
        Write-Host 'Dysk odlaczony. Plik pozostal na miejscu.' -ForegroundColor Green
    }
}
function Set-VMResources {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host "Aktualnie: vCPU $($vm.ProcessorCount), RAM $([math]::Round($vm.MemoryStartup/1GB,2)) GB"
    $cpuText=Read-Host 'Nowa liczba vCPU (Enter = bez zmian)'
    if ($cpuText) {
        $cpu=0
        if (-not [int]::TryParse($cpuText,[ref]$cpu) -or $cpu -lt 1 -or $cpu -gt 256) { throw 'Liczba vCPU musi wynosic 1-256.' }
        Set-VMProcessor -VMName $vm.Name -Count $cpu
    }
    $ramText=Read-Host 'Nowy RAM w GB (Enter = bez zmian)'
    if ($ramText) {
        $ram=0
        if (-not [int]::TryParse($ramText,[ref]$ram) -or $ram -lt 1) { throw 'RAM musi wynosic co najmniej 1 GB.' }
        Set-VMMemory -VMName $vm.Name -StartupBytes ($ram * 1GB)
    }
    Write-Host 'Zapisano parametry VM.' -ForegroundColor Green
}
function Show-PhysicalDisks {
    Get-Disk | Sort-Object Number | Format-Table Number,FriendlyName,SerialNumber,BusType,PartitionStyle,OperationalStatus,IsOffline,IsBoot,IsSystem,Size -AutoSize
}

function Add-PassThroughDisk {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host 'Dyski fizyczne hosta:'
    Show-PhysicalDisks
    $n=0
    if (-not [int]::TryParse((Read-Host 'Numer fizycznego dysku'),[ref]$n)) { throw 'Nieprawidlowy numer.' }
    $d=Get-Disk -Number $n
    if ($d.IsBoot -or $d.IsSystem) { throw 'Odmowa: dysk systemowy/rozruchowy hosta.' }
    if ($d.IsClustered) { throw 'Odmowa: dysk nalezy do klastra.' }
    Write-Warning 'Pass-through przekazuje caly dysk fizyczny. Dysk musi byc Offline na hoscie.'
    if (-not (Confirm-Action "Przekazac dysk $n ($($d.FriendlyName), SN: $($d.SerialNumber)) do VM $($vm.Name)?")) { return }
    $wasOnline = -not $d.IsOffline
    if ($wasOnline) { Set-Disk -Number $n -IsOffline $true }
    try { Add-VMHardDiskDrive -VMName $vm.Name -DiskNumber $n }
    catch {
        if ($wasOnline) { Set-Disk -Number $n -IsOffline $false -ErrorAction SilentlyContinue }
        throw
    }
    Write-Host 'Podlaczono dysk fizyczny.' -ForegroundColor Green
}

function New-ExternalSwitch {
    $nics=@(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')
    if (!$nics.Count) { throw 'Nie znaleziono aktywnej fizycznej karty sieciowej.' }
    for ($i=0;$i -lt $nics.Count;$i++) { Write-Host ("[{0}] {1} - {2}" -f ($i+1),$nics[$i].Name,$nics[$i].InterfaceDescription) }
    $n=0
    if (-not [int]::TryParse((Read-Host 'Numer karty'),[ref]$n) -or $n -lt 1 -or $n -gt $nics.Count) { throw 'Nieprawidlowy wybor.' }
    $name=Read-Required 'Nazwa vSwitch'
    if (Get-VMSwitch -Name $name -ErrorAction SilentlyContinue) { throw 'Taki vSwitch juz istnieje.' }
    Write-Warning 'Zmiana przelacznika moze chwilowo przerwac polaczenie sieciowe hosta.'
    if (Confirm-Action "Utworzyc External vSwitch na $($nics[$n-1].Name) z dostepem sieciowym hosta?") {
        New-VMSwitch -Name $name -NetAdapterName $nics[$n-1].Name -AllowManagementOS $true | Out-Null
    }
}
function Configure-Vlan {
    $vm=Select-VM
    if (!$vm) { return }
    Get-VMNetworkAdapter -VMName $vm.Name | Format-Table Name,SwitchName -AutoSize
    $adapter=Read-Host 'Nazwa karty VM (Enter = wszystkie)'
    $nics=if ($adapter) {@(Get-VMNetworkAdapter -VMName $vm.Name -Name $adapter)} else {@(Get-VMNetworkAdapter -VMName $vm.Name)}
    if (!$nics.Count) { throw 'Nie znaleziono karty.' }
    Write-Host '1 Access | 2 Trunk | 3 Untagged'
    switch (Read-Host 'Tryb VLAN') {
        '1' { $id=0; if (-not [int]::TryParse((Read-Host 'VLAN ID 1-4094'),[ref]$id) -or $id -lt 1 -or $id -gt 4094) { throw 'VLAN musi byc 1-4094.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Access -VlanId $id } }
        '2' { $list=Read-Required 'Lista VLAN, np. 10,20-30'; if ($list -notmatch '^[0-9, -]+ if (-not [int]::TryParse((Read-Host 'Native VLAN (0 = brak)'),[ref]$native) -or $native -lt 0 -or $native -gt 4094) { throw 'Nieprawidlowy Native VLAN.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Trunk -AllowedVlanIdList $list -NativeVlanId $native } }
        '3' { foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Untagged } }
        default { throw 'Nieznany tryb.' }
    }
    Write-Host 'Zapisano VLAN.' -ForegroundColor Green
}
function VM-Power {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host '1 Start | 2 Shutdown | 3 Zapisz | 4 Force Off | 5 Restart'
    switch (Read-Host 'Operacja') {
        '1' { Start-VM -Name $vm.Name }
        '2' { Stop-VM -Name $vm.Name }
        '3' { Suspend-VM -Name $vm.Name }
        '4' { if (Confirm-Action 'Wymusic wylaczenie? Niezapisane dane moga zostac utracone.') { Stop-VM -Name $vm.Name -TurnOff } }
        '5' { Restart-VM -Name $vm.Name }
        default { throw 'Nieznana operacja.' }
    }
}
function Run-Menu([scriptblock]$Action) {
    try { & $Action } catch { Write-Host "BLAD: $($_.Exception.Message)" -ForegroundColor Red }
    Pause-Menu
}

try {
    if ($env:OS -ne 'Windows_NT') { throw 'Program dziala wylacznie w Windows.' }
    $admin=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Uruchom PowerShell jako Administrator.' }
    Check-Updates
    Require-HyperV
    while ($true) {
        Clear-Host
        Write-Host "========== HyperPS Manager v$AppVersion ==========" -ForegroundColor Cyan
        Write-Host '--- MASZYNY ---'
        Write-Host '1 Lista VM                 2 Kreator nowej VM'
        Write-Host '3 Zasilanie VM             4 Zmien CPU/RAM'
        Write-Host '--- DYSKI ---'
        Write-Host '5 Podlacz istniejacy VHD   6 Utworz i podlacz VHDX'
        Write-Host '7 Lista dyskow VM          8 Odlacz dysk od VM'
        Write-Host '9 Dyski fizyczne hosta     10 Pass-through dysku fizycznego'
        Write-Host '--- SIEC ---'
        Write-Host '11 Utworz External vSwitch 12 Konfiguruj VLAN VM'
        Write-Host '0 Wyjscie'
        switch (Read-Host 'Wybierz opcje') {
            '1' { Run-Menu { Show-VMs } }
            '2' { Run-Menu { New-ManagedVM } }
            '3' { Run-Menu { VM-Power } }
            '4' { Run-Menu { Set-VMResources } }
            '5' { Run-Menu { Add-ExistingDisk } }
            '6' { Run-Menu { New-DataDisk } }
            '7' { Run-Menu { Show-Disks } }
            '8' { Run-Menu { Remove-VMDisk } }
            '9' { Run-Menu { Show-PhysicalDisks } }
            '10' { Run-Menu { Add-PassThroughDisk } }
            '11' { Run-Menu { New-ExternalSwitch } }
            '12' { Run-Menu { Configure-Vlan } }
            '0' { return }
            default { Write-Warning 'Nieznana opcja.'; Start-Sleep 1 }
        }
    }
}
catch {
    Write-Host "BLAD KRYTYCZNY: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
) { throw 'Nieprawidlowy format listy VLAN.' }; $native=0; if (-not [int]::TryParse((Read-Host 'Native VLAN (0 = brak)'),[ref]$native) -or $native -lt 0 -or $native -gt 4094) { throw 'Nieprawidlowy Native VLAN.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Trunk -AllowedVlanIdList $list -NativeVlanId $native } }
        '3' { foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Untagged } }
        default { throw 'Nieznany tryb.' }
    }
    Write-Host 'Zapisano VLAN.' -ForegroundColor Green
}
function VM-Power {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host '1 Start | 2 Shutdown | 3 Zapisz | 4 Force Off | 5 Restart'
    switch (Read-Host 'Operacja') {
        '1' { Start-VM -Name $vm.Name }
        '2' { Stop-VM -Name $vm.Name }
        '3' { Suspend-VM -Name $vm.Name }
        '4' { if (Confirm-Action 'Wymusic wylaczenie? Niezapisane dane moga zostac utracone.') { Stop-VM -Name $vm.Name -TurnOff } }
        '5' { Restart-VM -Name $vm.Name }
        default { throw 'Nieznana operacja.' }
    }
}
function Run-Menu([scriptblock]$Action) {
    try { & $Action } catch { Write-Host "BLAD: $($_.Exception.Message)" -ForegroundColor Red }
    Pause-Menu
}

try {
    if ($env:OS -ne 'Windows_NT') { throw 'Program dziala wylacznie w Windows.' }
    $admin=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Uruchom PowerShell jako Administrator.' }
    Check-Updates
    Require-HyperV
    while ($true) {
        Clear-Host
        Write-Host "========== HyperPS Manager v$AppVersion ==========" -ForegroundColor Cyan
        Write-Host '--- MASZYNY ---'
        Write-Host '1 Lista VM                 2 Kreator nowej VM'
        Write-Host '3 Zasilanie VM             4 Zmien CPU/RAM'
        Write-Host '--- DYSKI ---'
        Write-Host '5 Podlacz istniejacy VHD   6 Utworz i podlacz VHDX'
        Write-Host '7 Lista dyskow VM          8 Odlacz dysk od VM'
        Write-Host '9 Dyski fizyczne hosta     10 Pass-through dysku fizycznego'
        Write-Host '--- SIEC ---'
        Write-Host '11 Utworz External vSwitch 12 Konfiguruj VLAN VM'
        Write-Host '0 Wyjscie'
        switch (Read-Host 'Wybierz opcje') {
            '1' { Run-Menu { Show-VMs } }
            '2' { Run-Menu { New-ManagedVM } }
            '3' { Run-Menu { VM-Power } }
            '4' { Run-Menu { Set-VMResources } }
            '5' { Run-Menu { Add-ExistingDisk } }
            '6' { Run-Menu { New-DataDisk } }
            '7' { Run-Menu { Show-Disks } }
            '8' { Run-Menu { Remove-VMDisk } }
            '9' { Run-Menu { Show-PhysicalDisks } }
            '10' { Run-Menu { Add-PassThroughDisk } }
            '11' { Run-Menu { New-ExternalSwitch } }
            '12' { Run-Menu { Configure-Vlan } }
            '0' { return }
            default { Write-Warning 'Nieznana opcja.'; Start-Sleep 1 }
        }
    }
}
catch {
    Write-Host "BLAD KRYTYCZNY: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
) { throw 'Nazwa zawiera niedozwolone znaki lub konczy sie kropka/spacja.' }
    $path=Join-Path $folder ($name + '.vhdx')
    if (Test-Path -LiteralPath $path) { throw 'Plik juz istnieje - odmowa nadpisania.' }
    $gb=0
    if (-not [int]::TryParse((Read-Host 'Rozmiar w GB'),[ref]$gb) -or $gb -lt 1) { throw 'Nieprawidlowy rozmiar.' }
    New-VHD -Path $path -SizeBytes ($gb * 1GB) -Dynamic | Out-Null
    try { Add-VMHardDiskDrive -VMName $vm.Name -ControllerType SCSI -Path $path }
    catch { Remove-Item -LiteralPath $path -Force; throw }
    Write-Host 'Utworzono i podlaczono dysk.' -ForegroundColor Green
}

function Show-Disks {
    $vm=Select-VM
    if (!$vm) { return }
    $drives=@(Get-VMHardDiskDrive -VMName $vm.Name)
    if (!$drives.Count) { Write-Host 'Ta VM nie ma podlaczonych dyskow.'; return }
    $drives | Format-Table ControllerType,ControllerNumber,ControllerLocation,Path,DiskNumber -AutoSize
}
function Remove-VMDisk {
    $vm=Select-VM
    if (!$vm) { return }
    $drives=@(Get-VMHardDiskDrive -VMName $vm.Name)
    if (!$drives.Count) { Write-Host 'Brak dyskow.'; return }
    for ($i=0; $i -lt $drives.Count; $i++) { Write-Host ("[{0}] {1} | {2}:{3}" -f ($i+1),$drives[$i].Path,$drives[$i].ControllerType,$drives[$i].ControllerLocation) }
    $n=0
    if (-not [int]::TryParse((Read-Host 'Numer dysku do odlaczenia'),[ref]$n) -or $n -lt 1 -or $n -gt $drives.Count) { throw 'Nieprawidlowy wybor.' }
    $drive=$drives[$n-1]
    Write-Warning 'Odlaczenie usuwa tylko przypisanie do VM; plik VHD/VHDX nie zostanie skasowany.'
    if (Confirm-Action "Odlaczyc $($drive.Path) od $($vm.Name)?") {
        Remove-VMHardDiskDrive -VMHardDiskDrive $drive
        Write-Host 'Dysk odlaczony. Plik pozostal na miejscu.' -ForegroundColor Green
    }
}
function Set-VMResources {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host "Aktualnie: vCPU $($vm.ProcessorCount), RAM $([math]::Round($vm.MemoryStartup/1GB,2)) GB"
    $cpuText=Read-Host 'Nowa liczba vCPU (Enter = bez zmian)'
    if ($cpuText) {
        $cpu=0
        if (-not [int]::TryParse($cpuText,[ref]$cpu) -or $cpu -lt 1 -or $cpu -gt 256) { throw 'Liczba vCPU musi wynosic 1-256.' }
        Set-VMProcessor -VMName $vm.Name -Count $cpu
    }
    $ramText=Read-Host 'Nowy RAM w GB (Enter = bez zmian)'
    if ($ramText) {
        $ram=0
        if (-not [int]::TryParse($ramText,[ref]$ram) -or $ram -lt 1) { throw 'RAM musi wynosic co najmniej 1 GB.' }
        Set-VMMemory -VMName $vm.Name -StartupBytes ($ram * 1GB)
    }
    Write-Host 'Zapisano parametry VM.' -ForegroundColor Green
}
function Show-PhysicalDisks {
    Get-Disk | Sort-Object Number | Format-Table Number,FriendlyName,SerialNumber,BusType,PartitionStyle,OperationalStatus,IsOffline,IsBoot,IsSystem,Size -AutoSize
}

function Add-PassThroughDisk {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host 'Dyski fizyczne hosta:'
    Show-PhysicalDisks
    $n=0
    if (-not [int]::TryParse((Read-Host 'Numer fizycznego dysku'),[ref]$n)) { throw 'Nieprawidlowy numer.' }
    $d=Get-Disk -Number $n
    if ($d.IsBoot -or $d.IsSystem) { throw 'Odmowa: dysk systemowy/rozruchowy hosta.' }
    if ($d.IsClustered) { throw 'Odmowa: dysk nalezy do klastra.' }
    Write-Warning 'Pass-through przekazuje caly dysk fizyczny. Dysk musi byc Offline na hoscie.'
    if (-not (Confirm-Action "Przekazac dysk $n ($($d.FriendlyName), SN: $($d.SerialNumber)) do VM $($vm.Name)?")) { return }
    $wasOnline = -not $d.IsOffline
    if ($wasOnline) { Set-Disk -Number $n -IsOffline $true }
    try { Add-VMHardDiskDrive -VMName $vm.Name -DiskNumber $n }
    catch {
        if ($wasOnline) { Set-Disk -Number $n -IsOffline $false -ErrorAction SilentlyContinue }
        throw
    }
    Write-Host 'Podlaczono dysk fizyczny.' -ForegroundColor Green
}

function New-ExternalSwitch {
    $nics=@(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')
    if (!$nics.Count) { throw 'Nie znaleziono aktywnej fizycznej karty sieciowej.' }
    for ($i=0;$i -lt $nics.Count;$i++) { Write-Host ("[{0}] {1} - {2}" -f ($i+1),$nics[$i].Name,$nics[$i].InterfaceDescription) }
    $n=0
    if (-not [int]::TryParse((Read-Host 'Numer karty'),[ref]$n) -or $n -lt 1 -or $n -gt $nics.Count) { throw 'Nieprawidlowy wybor.' }
    $name=Read-Required 'Nazwa vSwitch'
    if (Get-VMSwitch -Name $name -ErrorAction SilentlyContinue) { throw 'Taki vSwitch juz istnieje.' }
    Write-Warning 'Zmiana przelacznika moze chwilowo przerwac polaczenie sieciowe hosta.'
    if (Confirm-Action "Utworzyc External vSwitch na $($nics[$n-1].Name) z dostepem sieciowym hosta?") {
        New-VMSwitch -Name $name -NetAdapterName $nics[$n-1].Name -AllowManagementOS $true | Out-Null
    }
}
function Configure-Vlan {
    $vm=Select-VM
    if (!$vm) { return }
    Get-VMNetworkAdapter -VMName $vm.Name | Format-Table Name,SwitchName -AutoSize
    $adapter=Read-Host 'Nazwa karty VM (Enter = wszystkie)'
    $nics=if ($adapter) {@(Get-VMNetworkAdapter -VMName $vm.Name -Name $adapter)} else {@(Get-VMNetworkAdapter -VMName $vm.Name)}
    if (!$nics.Count) { throw 'Nie znaleziono karty.' }
    Write-Host '1 Access | 2 Trunk | 3 Untagged'
    switch (Read-Host 'Tryb VLAN') {
        '1' { $id=0; if (-not [int]::TryParse((Read-Host 'VLAN ID 1-4094'),[ref]$id) -or $id -lt 1 -or $id -gt 4094) { throw 'VLAN musi byc 1-4094.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Access -VlanId $id } }
        '2' { $list=Read-Required 'Lista VLAN, np. 10,20-30'; if ($list -notmatch '^[0-9, -]+ if (-not [int]::TryParse((Read-Host 'Native VLAN (0 = brak)'),[ref]$native) -or $native -lt 0 -or $native -gt 4094) { throw 'Nieprawidlowy Native VLAN.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Trunk -AllowedVlanIdList $list -NativeVlanId $native } }
        '3' { foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Untagged } }
        default { throw 'Nieznany tryb.' }
    }
    Write-Host 'Zapisano VLAN.' -ForegroundColor Green
}
function VM-Power {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host '1 Start | 2 Shutdown | 3 Zapisz | 4 Force Off | 5 Restart'
    switch (Read-Host 'Operacja') {
        '1' { Start-VM -Name $vm.Name }
        '2' { Stop-VM -Name $vm.Name }
        '3' { Suspend-VM -Name $vm.Name }
        '4' { if (Confirm-Action 'Wymusic wylaczenie? Niezapisane dane moga zostac utracone.') { Stop-VM -Name $vm.Name -TurnOff } }
        '5' { Restart-VM -Name $vm.Name }
        default { throw 'Nieznana operacja.' }
    }
}
function Run-Menu([scriptblock]$Action) {
    try { & $Action } catch { Write-Host "BLAD: $($_.Exception.Message)" -ForegroundColor Red }
    Pause-Menu
}

try {
    if ($env:OS -ne 'Windows_NT') { throw 'Program dziala wylacznie w Windows.' }
    $admin=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Uruchom PowerShell jako Administrator.' }
    Check-Updates
    Require-HyperV
    while ($true) {
        Clear-Host
        Write-Host "========== HyperPS Manager v$AppVersion ==========" -ForegroundColor Cyan
        Write-Host '--- MASZYNY ---'
        Write-Host '1 Lista VM                 2 Kreator nowej VM'
        Write-Host '3 Zasilanie VM             4 Zmien CPU/RAM'
        Write-Host '--- DYSKI ---'
        Write-Host '5 Podlacz istniejacy VHD   6 Utworz i podlacz VHDX'
        Write-Host '7 Lista dyskow VM          8 Odlacz dysk od VM'
        Write-Host '9 Dyski fizyczne hosta     10 Pass-through dysku fizycznego'
        Write-Host '--- SIEC ---'
        Write-Host '11 Utworz External vSwitch 12 Konfiguruj VLAN VM'
        Write-Host '0 Wyjscie'
        switch (Read-Host 'Wybierz opcje') {
            '1' { Run-Menu { Show-VMs } }
            '2' { Run-Menu { New-ManagedVM } }
            '3' { Run-Menu { VM-Power } }
            '4' { Run-Menu { Set-VMResources } }
            '5' { Run-Menu { Add-ExistingDisk } }
            '6' { Run-Menu { New-DataDisk } }
            '7' { Run-Menu { Show-Disks } }
            '8' { Run-Menu { Remove-VMDisk } }
            '9' { Run-Menu { Show-PhysicalDisks } }
            '10' { Run-Menu { Add-PassThroughDisk } }
            '11' { Run-Menu { New-ExternalSwitch } }
            '12' { Run-Menu { Configure-Vlan } }
            '0' { return }
            default { Write-Warning 'Nieznana opcja.'; Start-Sleep 1 }
        }
    }
}
catch {
    Write-Host "BLAD KRYTYCZNY: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
) { throw 'Nieprawidlowy format listy VLAN.' }; $native=0; if (-not [int]::TryParse((Read-Host 'Native VLAN (0 = brak)'),[ref]$native) -or $native -lt 0 -or $native -gt 4094) { throw 'Nieprawidlowy Native VLAN.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Trunk -AllowedVlanIdList $list -NativeVlanId $native } }
        '3' { foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Untagged } }
        default { throw 'Nieznany tryb.' }
    }
    Write-Host 'Zapisano VLAN.' -ForegroundColor Green
}
function VM-Power {
    $vm=Select-VM
    if (!$vm) { return }
    Write-Host '1 Start | 2 Shutdown | 3 Zapisz | 4 Force Off | 5 Restart'
    switch (Read-Host 'Operacja') {
        '1' { Start-VM -Name $vm.Name }
        '2' { Stop-VM -Name $vm.Name }
        '3' { Suspend-VM -Name $vm.Name }
        '4' { if (Confirm-Action 'Wymusic wylaczenie? Niezapisane dane moga zostac utracone.') { Stop-VM -Name $vm.Name -TurnOff } }
        '5' { Restart-VM -Name $vm.Name }
        default { throw 'Nieznana operacja.' }
    }
}
function Run-Menu([scriptblock]$Action) {
    try { & $Action } catch { Write-Host "BLAD: $($_.Exception.Message)" -ForegroundColor Red }
    Pause-Menu
}

try {
    if ($env:OS -ne 'Windows_NT') { throw 'Program dziala wylacznie w Windows.' }
    $admin=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Uruchom PowerShell jako Administrator.' }
    Check-Updates
    Require-HyperV
    while ($true) {
        Clear-Host
        Write-Host "========== HyperPS Manager v$AppVersion ==========" -ForegroundColor Cyan
        Write-Host '--- MASZYNY ---'
        Write-Host '1 Lista VM                 2 Kreator nowej VM'
        Write-Host '3 Zasilanie VM             4 Zmien CPU/RAM'
        Write-Host '--- DYSKI ---'
        Write-Host '5 Podlacz istniejacy VHD   6 Utworz i podlacz VHDX'
        Write-Host '7 Lista dyskow VM          8 Odlacz dysk od VM'
        Write-Host '9 Dyski fizyczne hosta     10 Pass-through dysku fizycznego'
        Write-Host '--- SIEC ---'
        Write-Host '11 Utworz External vSwitch 12 Konfiguruj VLAN VM'
        Write-Host '0 Wyjscie'
        switch (Read-Host 'Wybierz opcje') {
            '1' { Run-Menu { Show-VMs } }
            '2' { Run-Menu { New-ManagedVM } }
            '3' { Run-Menu { VM-Power } }
            '4' { Run-Menu { Set-VMResources } }
            '5' { Run-Menu { Add-ExistingDisk } }
            '6' { Run-Menu { New-DataDisk } }
            '7' { Run-Menu { Show-Disks } }
            '8' { Run-Menu { Remove-VMDisk } }
            '9' { Run-Menu { Show-PhysicalDisks } }
            '10' { Run-Menu { Add-PassThroughDisk } }
            '11' { Run-Menu { New-ExternalSwitch } }
            '12' { Run-Menu { Configure-Vlan } }
            '0' { return }
            default { Write-Warning 'Nieznana opcja.'; Start-Sleep 1 }
        }
    }
}
catch {
    Write-Host "BLAD KRYTYCZNY: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
