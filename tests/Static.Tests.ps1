Describe 'HyperPS Manager - static checks' {
    BeforeAll {
        $scriptPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'HyperPS-Manager.ps1'
        $tokens = $null
        $errors = $null
        $script:ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors)
        $script:source = Get-Content -LiteralPath $scriptPath -Raw
    }

    It 'has no PowerShell parser errors' {
        $errors.Count | Should -Be 0
    }

    It 'declares VM, disk, browser and update operations' {
        $functions = @($script:ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true).Name)
        foreach ($name in @('New-ManagedVM','Add-ExistingDisk','Add-PassThroughDisk','New-ExternalSwitch','Configure-Vlan','Check-Updates','Select-FileByBrowser','Select-FolderByBrowser','Remove-VMDisk','Set-VMResources')) {
            $functions | Should -Contain $name
        }
    }

    It 'offers all three disk choices in the VM wizard' {
        $script:source | Should -Match 'Utwórz nowy dynamiczny VHDX'
        $script:source | Should -Match 'Podłącz istniejący VHD/VHDX'
        $script:source | Should -Match 'Nie dodawaj dysku'
    }

    It 'uses a folder browser for existing virtual disks' {
        $script:source | Should -Match 'Select-FileByBrowser -Title'
        $script:source | Should -Match 'Get-ChildItem -LiteralPath \$current -File'
    }

    It 'contains safeguards for physical boot and system disks' {
        $script:source | Should -Match '\$d\.IsBoot'
        $script:source | Should -Match '\$d\.IsSystem'
        $script:source | Should -Match 'Set-Disk -Number \$n -IsOffline \$true'
    }

    It 'does not overwrite an existing data VHDX' {
        $script:source | Should -Match 'Test-Path -LiteralPath \$path'
        $script:source | Should -Match 'Plik już istnieje'
    }

    It 'contains update version markers' {
        $script:source | Should -Match '# Version: 1\.1\.0'
        $script:source | Should -Match '\$AppVersion = ''1\.1\.0'''
    }
}
