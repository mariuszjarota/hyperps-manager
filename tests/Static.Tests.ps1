Describe 'HyperPS Manager - static checks' {
    BeforeAll {
        $scriptPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'HyperPS-Manager.ps1'
        $tokens = $null
        $errors = $null
        $script:ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors)
    }

    It 'has no PowerShell parser errors' {
        $errors.Count | Should -Be 0
    }

    It 'declares the core VM and disk operations' {
        $functions = @($script:ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true).Name)
        $functions | Should -Contain 'New-ManagedVM'
        $functions | Should -Contain 'Add-ExistingDisk'
        $functions | Should -Contain 'Add-PassThroughDisk'
        $functions | Should -Contain 'New-ExternalSwitch'
        $functions | Should -Contain 'Configure-Vlan'
        $functions | Should -Contain 'Check-Updates'
    }

    It 'contains safeguards for boot and system disks' {
        $source = Get-Content -LiteralPath $scriptPath -Raw
        $source | Should -Match '\$d\.IsBoot'
        $source | Should -Match '\$d\.IsSystem'
        $source | Should -Match 'Set-Disk -Number \$n -IsOffline \$true'
    }

    It 'does not overwrite an existing VHDX when creating a data disk' {
        $source = Get-Content -LiteralPath $scriptPath -Raw
        $source | Should -Match 'Test-Path -LiteralPath \$path'
        $source | Should -Match 'Plik już istnieje'
    }
}
