<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Examples.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the scripts in the examples folder

.DESCRIPTION
    Pester tests for the scripts in the examples folder

    Every example is checked for valid syntax, comment based help, & PascalCase parameters. The examples
    that make API requests are run with the module functions mocked, no API requests are made

    The Save-APITCGCardImage.ps1 script has its own test file

.PARAMETER ModuleName
    The name of the local module to import

.PARAMETER Version
    The version of the local module to import

.PARAMETER BuildTarget
    Which version of the module to run tests against

    Allowed values:
        'built', 'notBuilt'

.LINK
    https://celerium.org

#>

#Requires -Version 5.1
#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='6.0.0' }

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$ModuleName = 'Celerium.APITCG',

    [Parameter(Mandatory=$true)]
    [ValidateNotNullOrEmpty()]
    [string]$Version,

    [Parameter(Mandatory=$true)]
    [ValidateSet('built','notBuilt')]
    [string]$BuildTarget
)

BeforeDiscovery {
    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    $PesterTestName = (Get-Item -Path $PSCommandPath).Name

    $ExamplesPath   = Join-Path -Path (Get-TestRootPath) -ChildPath 'examples'
    $ExampleFiles   = @(Get-ChildItem -Path $ExamplesPath -Filter '*.ps1' -File | Sort-Object -Property Name | ForEach-Object { @{ ExampleName = $_.Name; ExamplePath = $_.FullName } })
}

BeforeAll {
    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    Import-TestModule -ModuleName $ModuleName -Version $Version -BuildTarget $BuildTarget

    $ExamplesPath = Join-Path -Path (Get-TestRootPath) -ChildPath 'examples'
}

AfterAll {
    Remove-TestModule -ModuleName $ModuleName
}

Describe "Testing the examples with [ $PesterTestName ]" -Tag @('examples') {

    Context "The examples folder" {

        It "Has the scripts that endpoints.csv expects" {
            foreach ($Name in 'Invoke-ExampleAPITCGTcg', 'Invoke-ExampleAPITCGProduct', 'Invoke-ExampleAPITCGPriceHistory', 'Save-APITCGCardImage') {
                Join-Path -Path $ExamplesPath -ChildPath "$Name.ps1" | Should -Exist
            }
        }

        It "Has a README.md" {
            Join-Path -Path $ExamplesPath -ChildPath 'README.md' | Should -Exist
        }

        It "Has every example named in endpoints.csv" {
            $Data       = Get-TestEndpointData
            $Examples   = @($Data.Rows | Where-Object { $_.Category -ne 'Internal' -and $_.Example } | Select-Object -ExpandProperty Example -Unique)
            foreach ($Example in $Examples) {
                Join-Path -Path $ExamplesPath -ChildPath "$Example.ps1" | Should -Exist
            }
        }

        It "Does not contain the examples of the template module" {
            @(Get-ChildItem -Path $ExamplesPath -Recurse -File | Where-Object { $_.Name -match 'DeviceInventory|Account|ActivityLog' }) | Should -BeNullOrEmpty
        }

    }

    Context "[ <ExampleName> ] script" -ForEach $ExampleFiles {

        BeforeAll {
            $Tokens = $null
            $Errors = $null
            $Ast    = [System.Management.Automation.Language.Parser]::ParseFile($ExamplePath, [ref]$Tokens, [ref]$Errors)
            $Help   = Get-Help -Name $ExamplePath -Full
            $Text   = [System.IO.File]::ReadAllText($ExamplePath)
        }

        It "Has valid PowerShell syntax" {
            $Errors | Should -BeNullOrEmpty
        }

        It "Has a synopsis" {
            $Help.Synopsis.Trim() | Should -Not -BeNullOrEmpty
            $Help.Synopsis | Should -Not -BeLike "$ExampleName*"
        }

        It "Has a description" {
            ($Help.description.Text -join '').Trim() | Should -Not -BeNullOrEmpty
        }

        It "Has at least one example" {
            @($Help.Examples.Example).Count | Should -BeGreaterOrEqual 1
        }

        It "Describes every parameter" {
            $Missing = @($Help.parameters.parameter | Where-Object { $_.Name -notin 'WhatIf', 'Confirm' -and -not (($_.description.Text -join '').Trim()) } | Select-Object -ExpandProperty Name)
            $Missing | Should -BeNullOrEmpty
        }

        It "Has a link" {
            @($Help.relatedLinks.navigationLink.uri | Where-Object { $_ }) | Should -Not -BeNullOrEmpty
        }

        It "Uses PascalCase parameters" {
            $Names = @($Ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            $Names | Should -Not -BeNullOrEmpty
            foreach ($Name in $Names) { $Name | Should -MatchExactly '^[A-Z][A-Za-z0-9]*$' }
        }

        It "Requires PowerShell 5.1" {
            $Text | Should -Match '#Requires -Version 5\.1'
        }

        It "Does not use aliases of cmdlets" {
            $Commands = $Ast.FindAll({ param($Node) $Node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ }
            foreach ($Command in $Commands) {
                $Found = Get-Command -Name $Command -ErrorAction SilentlyContinue
                if ($Found -and $Found.CommandType -eq 'Alias') { "$Command is an alias" | Should -BeNullOrEmpty }
            }
        }

    }

}

Describe "Running the examples with mocked module functions with [ $PesterTestName ]" -Tag @('examples') {

    BeforeAll {
        # A fake key so the examples pass their prerequisite check, nothing is sent anywhere
        Add-APITCGAPIKey -ApiKey 'unit-test-fake-key'

        $Product = [PSCustomObject]@{
            _id         = 9804
            type        = 'card'
            name        = 'Monkey.D.Luffy'
            code        = 'OP03-070'
            tcg         = [PSCustomObject]@{ _id = 'one-piece'; name = 'One Piece' }
            set         = [PSCustomObject]@{ _id = 'one-piece-test-set' }
            attributes  = [PSCustomObject]@{ Rarity = 'R'; Description = '<p>A box&nbsp;of <b>cards</b></p>' }
            markets     = [PSCustomObject]@{ tcgplayer = [PSCustomObject]@{ prices = [PSCustomObject]@{ market = 0.31 } } }
            updatedAt   = '2026-12-01T00:00:00.000Z'
        }
    }

    BeforeEach {
        Mock Get-APITCGProduct { $Product }
    }

    Context "[ Invoke-ExampleAPITCGTcg.ps1 ]" {

        BeforeEach {
            Mock Get-APITCGHealth { [PSCustomObject]@{ message = 'ok'; version = '1.0.0' } }
            Mock Get-APITCGTcg { @([PSCustomObject]@{ _id = 'one-piece'; name = 'One Piece'; description = 'd1' }, [PSCustomObject]@{ _id = 'lorcana'; name = 'Lorcana'; description = 'd2' }) }
            Mock Get-APITCGSet { @([PSCustomObject]@{ _id = "$Tcg-set-1"; name = 'Set 1'; code = 'S1'; release_date = '2026-01-01' }) }
        }

        It "Checks the health & lists the sets of every game" {
            $Result = @(& (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGTcg.ps1'))
            Should -Invoke Get-APITCGHealth -Times 1 -Exactly
            Should -Invoke Get-APITCGSet -Times 2 -Exactly
            $Result.Count | Should -Be 2
            $Result[0].SetId | Should -Be 'one-piece-set-1'
        }

        It "Only lists the sets of the games in -Tcg" {
            $Result = @(& (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGTcg.ps1') -Tcg 'lorcana')
            Should -Invoke Get-APITCGSet -Times 1 -Exactly -ParameterFilter { $Tcg -eq 'lorcana' }
            $Result.Tcg | Should -Be 'lorcana'
        }

        It "Does not request sets with -SkipSets" {
            $Result = @(& (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGTcg.ps1') -SkipSets)
            Should -Invoke Get-APITCGSet -Times 0 -Exactly
            $Result.Count | Should -Be 2
            $Result[1].Name | Should -Be 'Lorcana'
        }

    }

    Context "[ Invoke-ExampleAPITCGProduct.ps1 ]" {

        It "Searches by name" {
            $Result = & (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGProduct.ps1') -Tcg 'one-piece' -Name 'luffy'
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Tcg -eq 'one-piece' -and $Name -eq 'luffy' -and -not $AllResults }
            $Result.Id | Should -Be 9804
            $Result.Tcg | Should -Be 'one-piece'
            $Result.Set | Should -Be 'one-piece-test-set'
            $Result.Market | Should -Be 0.31
        }

        It "Searches by code" {
            $null = & (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGProduct.ps1') -Scenario Code -Code 'OP03-070'
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Code -eq 'OP03-070' -and -not $Tcg }
        }

        It "Searches the released Naruto cards" {
            $null = & (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGProduct.ps1') -Scenario Naruto
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Tcg -eq 'naruto-card-game' -and $NarutoStatus -eq 'released' }
        }

        It "Returns the plain text description of sealed products" {
            $Result = & (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGProduct.ps1') -Scenario Sealed
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Type -eq 'sealed' }
            $Result.Description | Should -Be 'A box of cards'
        }

        It "Syncs the products updated since a date with -AllResults & saves a CSV file" {
            $Path = Join-Path -Path $TestDrive -ChildPath 'Sync.csv'
            $null = & (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGProduct.ps1') -Scenario Sync -Days 2 -Path $Path
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $AllResults -and $UpdatedSince -gt (Get-Date).AddDays(-3) -and $UpdatedSince -lt (Get-Date).AddDays(-1) }
            $Rows = @(Import-Csv -Path $Path)
            $Rows.Count | Should -Be 1
            $Rows[0].Id | Should -Be '9804'
        }

    }

    Context "[ Invoke-ExampleAPITCGPriceHistory.ps1 ]" {

        BeforeEach {
            Mock Get-APITCGHistoryPrice {
                @([PSCustomObject]@{ date = '2026-12-01T00:00:00.000Z'; markets = [PSCustomObject]@{ tcgplayer = [PSCustomObject]@{ printing = 'Normal'; prices = [PSCustomObject]@{ low = 0.1; mid = 0.3; high = 2; market = 0.31 } } } })
            }
        }

        It "Finds the product by name & returns its price history" {
            $Result = @(& (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGPriceHistory.ps1') -Tcg 'one-piece' -Name 'luffy' -Days 10)
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Tcg -eq 'one-piece' -and $Name -eq 'luffy' }
            Should -Invoke Get-APITCGHistoryPrice -Times 1 -Exactly -ParameterFilter { $ProductId -eq 9804 }
            $Result.Count | Should -Be 1
            $Result[0].Date | Should -Be '2026-12-01'
            $Result[0].Market | Should -Be 0.31
        }

        It "Uses -ProductId without searching & saves a CSV file" {
            $Path = Join-Path -Path $TestDrive -ChildPath 'History.csv'
            Mock Get-APITCGProduct { [PSCustomObject]@{ _id = 5; name = 'By id' } } -ParameterFilter { $Id -eq 5 }
            $null = & (Join-Path -Path $ExamplesPath -ChildPath 'Invoke-ExampleAPITCGPriceHistory.ps1') -ProductId 5 -Path $Path
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Id -eq 5 }
            @(Import-Csv -Path $Path).Count | Should -Be 1
        }

    }

}
