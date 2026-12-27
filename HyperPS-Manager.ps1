# HyperPS Manager
# Version: 1.0.0
#requires -Version 5.1
#requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'
$AppVersion = '1.0.0'
$Repo = 'mariuszjarota/hyperps-manager'
$RawScript = 'https://raw.githubusercontent.com/mariuszjarota/hyperps-manager/main/HyperPS-Manager.ps1'

function Confirm-Action([string]$Text) {
    (Read-Host "$Text [t/N]") -match '^(t|tak|y|yes)$'
}
function Read-Required([string]$Text) {
    do { $v = (Read-Host $Text).Trim() } while ([string]::IsNullOrWhiteSpace($v))
    $v
}
function Pause-Menu { [void](Read-Host 'Enter - powrót do menu') }
function Check-Updates {
    Write-Host 'Sprawdzam GitHub...' -ForegroundColor DarkGray
    try {
        $r = Invoke-WebRequest -Uri $RawScript -UseBasicParsing -TimeoutSec 15
        $remote = [string]$r.Content
        if ($remote.Length -lt 1000 -or $remote -notmatch '(?m)^# Version:\s*\d') { throw 'Nieprawidłowy plik aktualizacji.' }
        $local = $PSCommandPath
        if (-not $local) { return }
        $remoteFile = Join-Path $env:TEMP ('HyperPS-' + [guid]::NewGuid().ToString('N') + '.ps1')
        [IO.File]::WriteAllText($remoteFile, $remote, (New-Object Text.UTF8Encoding($true)))
        $localHash = (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash
        $remoteHash = (Get-FileHash -LiteralPath $remoteFile -Algorithm SHA256).Hash
        if ($localHash -eq $remoteHash) {
            Remove-Item $remoteFile -Force
            Write-Host "Wersja $AppVersion jest aktualna." -ForegroundColor Green
            return
        }
        $v = 'nowsza'
        if ($remote -match '(?m)^# Version:\s*(\S+)') { $v = $Matches[1] }
        Write-Host "Dostępna wersja: $v" -ForegroundColor Yellow
        if (-not (Confirm-Action 'Pobrać i uruchomić nową wersję?')) { Remove-Item $remoteFile -Force; return }
        $backup = "$local.bak"
        Copy-Item $local $backup -Force
        try { Copy-Item $remoteFile $local -Force }
        catch { Copy-Item $backup $local -Force; throw }
        Remove-Item $remoteFile -Force
        Write-Host 'Aktualizacja zainstalowana. Uruchamiam nową wersję.' -ForegroundColor Green
        Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "' + $local + '"')
        exit
    } catch { Write-Warning "Aktualizacja niedostępna: $($_.Exception.Message). Pracuję na lokalnej wersji." }
}
function Require-HyperV {
    if (-not (Get-Command Get-VM -ErrorAction SilentlyContinue)) { throw 'Brak modułu Hyper-V. Zainstaluj rolę i narzędzia Hyper-V.' }
}
function Select-VM {
    $items = @(Get-VM | Sort-Object Name)
    if (!$items.Count) { Write-Warning 'Brak maszyn.'; return $null }
    for ($i=0; $i -lt $items.Count; $i++) { Write-Host ("[{0}] {1} - {2}" -f ($i+1),$items[$i].Name,$items[$i].State) }
    $n = 0
    if (-not [int]::TryParse((Read-Host 'Numer VM'),[ref]$n) -or $n -lt 1 -or $n -gt $items.Count) { throw 'Nieprawidłowy wybór VM.' }
    $items[$n-1]
}
function Show-VMs {
    $v = @(Get-VM | Sort-Object Name)
    if (!$v.Count) { Write-Host 'Brak maszyn.'; return }
    $v | Format-Table Name,State,Generation,CPUUsage,MemoryAssigned,Uptime -AutoSize
}
function New-ManagedVM {
    $name = Read-Required 'Nazwa VM'
    if (Get-VM -Name $name -ErrorAction SilentlyContinue) { throw 'VM o tej nazwie już istnieje.' }
    $root = Read-Required 'Katalog VM (np. D:\Hyper-V)'
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    $gen = Read-Host 'Generacja 1 lub 2 [2]'
    if (!$gen) { $gen='2' }; if ($gen -notin @('1','2')) { throw 'Generacja musi wynosić 1 albo 2.' }
    $ram=0; if (-not [int]::TryParse((Read-Host 'RAM w GB'),[ref]$ram) -or $ram -lt 1) { throw 'Nieprawidłowy RAM.' }
    $switch = Read-Host 'Nazwa istniejącego vSwitch (Enter = bez sieci)'
    if ($switch -and -not (Get-VMSwitch -Name $switch -ErrorAction SilentlyContinue)) { throw 'Nie znaleziono vSwitch.' }
    $makeDisk = Confirm-Action 'Utworzyć nowy dysk systemowy VHDX?'
    $vmDir = Join-Path $root $name
    New-Item -ItemType Directory -Path $vmDir -Force | Out-Null
    $p = @{Name=$name;Generation=[int]$gen;MemoryStartupBytes=($ram * 1GB);Path=$vmDir}
    if ($switch) { $p.SwitchName=$switch }
    if ($makeDisk) {
        $gb=0; if (-not [int]::TryParse((Read-Host 'Pojemność dysku w GB'),[ref]$gb) -or $gb -lt 1) { throw 'Nieprawidłowy rozmiar.' }
        $disk = Join-Path $vmDir ($name + '.vhdx')
        New-VHD -Path $disk -SizeBytes ($gb * 1GB) -Dynamic | Out-Null
        $p.VHDPath=$disk
    }
    New-VM @p | Out-Null
    Write-Host "Utworzono VM: $name" -ForegroundColor Green
}
function Add-ExistingDisk {
    $vm=Select-VM; if (!$vm) { return }
    $path=Read-Required 'Pełna ścieżka istniejącego VHD/VHDX'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'Plik nie istnieje.' }
    $info=Get-VHD -Path $path
    Write-Host ("Dysk: {0} | {1:N1} GB | {2}" -f $path,($info.Size/1GB),$info.VhdType)
    if ($info.Attached) { Write-Warning 'Dysk jest oznaczony jako Attached. Sprawdź, czy nie używa go inna VM.' }
    $ctl='SCSI'; if ($vm.Generation -eq 1) { $ctl=Read-Host 'Kontroler SCSI lub IDE [SCSI]'; if (!$ctl) {$ctl='SCSI'} }
    if ($ctl -notin @('SCSI','IDE') -or ($ctl -eq 'IDE' -and $vm.Generation -eq 2)) { throw 'Nieprawidłowy kontroler dla generacji VM.' }
    Add-VMHardDiskDrive -VMName $vm.Name -ControllerType $ctl -Path $path
    Write-Host 'Podłączono istniejący dysk.' -ForegroundColor Green
}
function New-DataDisk {
    $vm=Select-VM; if (!$vm) { return }
    $path=Read-Required 'Pełna ścieżka nowego VHDX'
    if (Test-Path -LiteralPath $path) { throw 'Plik już istnieje - odmowa nadpisania.' }
    $gb=0; if (-not [int]::TryParse((Read-Host 'Rozmiar w GB'),[ref]$gb) -or $gb -lt 1) { throw 'Nieprawidłowy rozmiar.' }
    $dir=Split-Path -Parent $path; if (!(Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    New-VHD -Path $path -SizeBytes ($gb * 1GB) -Dynamic | Out-Null
    try { Add-VMHardDiskDrive -VMName $vm.Name -ControllerType SCSI -Path $path }
    catch { Remove-Item $path -Force; throw }
    Write-Host 'Utworzono i podłączono dysk.' -ForegroundColor Green
}
function Show-Disks {
    $vm=Select-VM; if (!$vm) { return }
    Get-VMHardDiskDrive -VMName $vm.Name | Format-Table ControllerType,ControllerNumber,ControllerLocation,Path,DiskNumber -AutoSize
}
function Add-PassThroughDisk {
    $vm=Select-VM; if (!$vm) { return }
    Get-Disk | Format-Table Number,FriendlyName,SerialNumber,Size,OperationalStatus,IsOffline,IsBoot,IsSystem -AutoSize
    $n=0; if (-not [int]::TryParse((Read-Host 'Numer fizycznego dysku'),[ref]$n)) { throw 'Nieprawidłowy numer.' }
    $d=Get-Disk -Number $n
    if ($d.IsBoot -or $d.IsSystem) { throw 'Odmowa: dysk systemowy/rozruchowy hosta.' }
    if ($d.IsClustered) { throw 'Odmowa: dysk należy do klastra.' }
    Write-Warning 'Dysk pass-through musi być Offline na hoście. Gość VM uzyska bezpośredni dostęp do danych.'
    if (-not (Confirm-Action "Przekazać dysk $n ($($d.FriendlyName), $($d.SerialNumber)) do VM $($vm.Name)?")) { return }
    if (-not $d.IsOffline) { Set-Disk -Number $n -IsOffline $true }
    Add-VMHardDiskDrive -VMName $vm.Name -DiskNumber $n
    Write-Host 'Podłączono dysk fizyczny.' -ForegroundColor Green
}
function New-ExternalSwitch {
    $nics=@(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')
    if (!$nics.Count) { throw 'Nie znaleziono aktywnej fizycznej karty sieciowej.' }
    for ($i=0;$i -lt $nics.Count;$i++) { Write-Host ("[{0}] {1} - {2}" -f ($i+1),$nics[$i].Name,$nics[$i].InterfaceDescription) }
    $n=0; if (-not [int]::TryParse((Read-Host 'Numer karty'),[ref]$n) -or $n -lt 1 -or $n -gt $nics.Count) { throw 'Nieprawidłowy wybór.' }
    $name=Read-Required 'Nazwa vSwitch'
    if (Get-VMSwitch -Name $name -ErrorAction SilentlyContinue) { throw 'Taki vSwitch już istnieje.' }
    Write-Warning 'Zmiana przełącznika może chwilowo przerwać połączenie sieciowe hosta.'
    if (Confirm-Action "Utworzyć External vSwitch na $($nics[$n-1].Name) z dostępem sieciowym hosta?") {
        New-VMSwitch -Name $name -NetAdapterName $nics[$n-1].Name -AllowManagementOS $true | Out-Null
    }
}
function Configure-Vlan {
    $vm=Select-VM; if (!$vm) { return }
    Get-VMNetworkAdapter -VMName $vm.Name | Format-Table Name,SwitchName -AutoSize
    $adapter=Read-Host 'Nazwa karty VM (Enter = wszystkie)'
    $nics=if ($adapter) {@(Get-VMNetworkAdapter -VMName $vm.Name -Name $adapter)} else {@(Get-VMNetworkAdapter -VMName $vm.Name)}
    if (!$nics.Count) { throw 'Nie znaleziono karty.' }
    Write-Host '1 Access | 2 Trunk | 3 Untagged'
    switch (Read-Host 'Tryb VLAN') {
        '1' { $id=0; if (-not [int]::TryParse((Read-Host 'VLAN ID 1-4094'),[ref]$id) -or $id -lt 1 -or $id -gt 4094) { throw 'VLAN musi być 1-4094.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Access -VlanId $id } }
        '2' { $list=Read-Required 'Lista VLAN, np. 10,20-30'; $native=0; if (-not [int]::TryParse((Read-Host 'Native VLAN (0 = brak)'),[ref]$native) -or $native -lt 0 -or $native -gt 4094) { throw 'Nieprawidłowy Native VLAN.' }; foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Trunk -AllowedVlanIdList $list -NativeVlanId $native } }
        '3' { foreach($a in $nics) { Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Untagged } }
        default { throw 'Nieznany tryb.' }
    }
    Write-Host 'Zapisano VLAN.' -ForegroundColor Green
}
function VM-Power {
    $vm=Select-VM; if (!$vm) { return }
    Write-Host '1 Start | 2 Shutdown | 3 Zapisz | 4 Force Off | 5 Restart'
    switch (Read-Host 'Operacja') {
        '1' { Start-VM -Name $vm.Name }
        '2' { Stop-VM -Name $vm.Name -Shutdown }
        '3' { Suspend-VM -Name $vm.Name }
        '4' { if (Confirm-Action 'Wymusić wyłączenie? Niezapisane dane mogą zostać utracone.') { Stop-VM -Name $vm.Name -TurnOff } }
        '5' { Restart-VM -Name $vm.Name }
        default { throw 'Nieznana operacja.' }
    }
}
function Run-Menu([scriptblock]$Action) {
    try { & $Action } catch { Write-Host "BŁĄD: $($_.Exception.Message)" -ForegroundColor Red }
    Pause-Menu
}
try {
    if ($env:OS -ne 'Windows_NT') { throw 'Program działa wyłącznie w Windows.' }
    $admin=[Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $admin.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Uruchom PowerShell jako Administrator.' }
    Check-Updates
    Require-HyperV
    while ($true) {
        Clear-Host
        Write-Host "========== HyperPS Manager v$AppVersion ==========" -ForegroundColor Cyan
        Write-Host '1 Lista VM                 2 Utwórz VM'
        Write-Host '3 Zasilanie VM             4 Podłącz istniejący VHD/VHDX'
        Write-Host '5 Utwórz i podłącz VHDX    6 Lista dysków VM'
        Write-Host '7 Podłącz dysk fizyczny    8 Utwórz External vSwitch'
        Write-Host '9 Konfiguruj VLAN          0 Wyjście'
        switch (Read-Host 'Wybierz') {
            '1' { Run-Menu { Show-VMs } }
            '2' { Run-Menu { New-ManagedVM } }
            '3' { Run-Menu { VM-Power } }
            '4' { Run-Menu { Add-ExistingDisk } }
            '5' { Run-Menu { New-DataDisk } }
            '6' { Run-Menu { Show-Disks } }
            '7' { Run-Menu { Add-PassThroughDisk } }
            '8' { Run-Menu { New-ExternalSwitch } }
            '9' { Run-Menu { Configure-Vlan } }
            '0' { return }
            default { Write-Warning 'Nieznana opcja.'; Start-Sleep 1 }
        }
    }
} catch {
    Write-Host "BŁĄD KRYTYCZNY: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
