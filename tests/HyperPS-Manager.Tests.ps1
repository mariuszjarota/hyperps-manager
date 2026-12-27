$scriptPath = Join-Path $PSScriptRoot '..\HyperPS-Manager.ps1'
$scriptPath = [System.IO.Path]::GetFullPath($scriptPath)

Describe 'HyperPS Manager - static validation' {
    It 'exists at repository root' {
        Test-Path -LiteralPath $scriptPath | Should -BeTrue
    }

    It 'contains only ASCII bytes for Windows PowerShell 5.1 compatibility' {
        $bytes = [System.IO.File]::ReadAllBytes($scriptPath)
        @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
    }

    It 'parses without errors in Windows PowerShell 5.1' {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile(
            $scriptPath,
            [ref]$tokens,
            [ref]$errors
        )
        @($errors).Count | Should -Be 0
    }

    It 'declares the expected application version' {
        $source = [System.IO.File]::ReadAllText($scriptPath)
        $source | Should -Match '(?m)^# Version: 1\.2\.0$'
        $source | Should -Match '(?m)^\$AppVersion = ''1\.2\.0''$'
    }

    It 'contains the main management entry points' {
        $source = [System.IO.File]::ReadAllText($scriptPath)
        foreach ($functionName in @(
            'New-ManagedVM',
            'Add-ExistingDisk',
            'New-DataDisk',
            'Add-PassThroughDisk',
            'New-ExternalSwitch',
            'Configure-Vlan',
            'VM-Power'
        )) {
            $source | Should -Match ("(?m)^function " + [regex]::Escape($functionName) + '\b')
        }
    }
}
