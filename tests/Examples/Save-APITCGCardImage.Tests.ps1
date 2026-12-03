<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Save-APITCGCardImage.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the examples\Save-APITCGCardImage.ps1 script

.DESCRIPTION
    Pester tests for the Save-APITCGCardImage.ps1 script

    No network requests are made, Get-APITCGProduct, Get-APITCGTcg, & Invoke-WebRequest are mocked & the
    images are saved to the Pester TestDrive. -ThrottleLimit 1 is used so the script downloads the images
    on the current runspace (where the mocks work) on both PowerShell editions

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

BeforeAll {
    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    Import-TestModule -ModuleName $ModuleName -Version $Version -BuildTarget $BuildTarget

    # A fake key so the script passes its prerequisite check, nothing is sent anywhere
    Add-APITCGAPIKey -ApiKey 'unit-test-fake-key'

    $ScriptPath = Join-Path -Path (Join-Path -Path (Get-TestRootPath) -ChildPath 'examples') -ChildPath 'Save-APITCGCardImage.ps1'

    $CdnUrl = 'https://tcgplayer-cdn.tcgplayer.com/product'
    $SilhouetteUrl = 'https://api.apitcg.com/api/silhouettes'

    function New-TestImage {
        param ([string]$Id)
        [PSCustomObject]@{ small = "$CdnUrl/$($Id)_200w.jpg"; medium = "$CdnUrl/$($Id)_400w.jpg"; large = "$CdnUrl/$($Id)_in_1000x1000.jpg" }
    }

    # A card with characters that are not allowed in file names, a silhouette, & a card without a set or images
    $TestProducts = @(
        [PSCustomObject]@{
            _id     = 100
            name    = 'Luffy: "The <Pirate>" / Hunter?*|'
            code    = 'OP01/001'
            tcg     = [PSCustomObject]@{ _id = 'one-piece' }
            set     = [PSCustomObject]@{ _id = 'one-piece-romance-dawn' }
            images  = @(New-TestImage -Id 100)
        },
        [PSCustomObject]@{
            _id     = 101
            name    = 'No Photo'
            code    = 'OP01/002'
            tcg     = [PSCustomObject]@{ _id = 'one-piece' }
            set     = [PSCustomObject]@{ _id = 'one-piece-romance-dawn' }
            images  = @([PSCustomObject]@{ small = "$SilhouetteUrl/101.svg?v=1"; medium = "$SilhouetteUrl/101.svg?v=1"; large = "$SilhouetteUrl/101.svg?v=1" })
        },
        [PSCustomObject]@{
            _id     = 102
            name    = 'Sealed Thing'
            tcg     = 'one-piece'
            set     = $null
            images  = @()
        }
    )
}

AfterAll {
    Remove-TestModule -ModuleName $ModuleName
}

BeforeDiscovery {
    $PesterTestName = (Get-Item -Path $PSCommandPath).Name
}

Describe "Testing the Save-APITCGCardImage example with [ $PesterTestName ]" -Tag @('examples') {

    BeforeEach {
        $OutputPath = Join-Path -Path $TestDrive -ChildPath "images_$([guid]::NewGuid().ToString('N'))"

        # The estimate (-Raw) returns the total, the products are returned with -AllResults
        Mock Get-APITCGProduct { [PSCustomObject]@{ success = $true; total = 250; data = @($TestProducts[0]) } } -ParameterFilter { $Raw }
        Mock Get-APITCGProduct { $TestProducts } -ParameterFilter { $AllResults }
        Mock Get-APITCGTcg { @([PSCustomObject]@{ _id = 'one-piece' }, [PSCustomObject]@{ _id = 'lorcana' }) }
        Mock Invoke-WebRequest { Set-Content -LiteralPath $OutFile -Value 'image' }
    }

    Context "Estimate & confirmation" {

        It "Downloads nothing with -WhatIf" {
            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -WhatIf

            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
            Should -Invoke Get-APITCGProduct -Times 0 -Exactly -ParameterFilter { $AllResults }
            Test-Path -Path $OutputPath | Should -BeFalse
            $Result.Downloaded | Should -Be 0
        }

        It "Estimates the API requests with one small -Raw request per game" {
            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -WhatIf

            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Raw -and $Limit -eq 1 -and $Tcg -eq 'one-piece' -and $Type -eq 'card' }
            $Result.EstimatedProducts | Should -Be 250
            $Result.EstimatedRequests | Should -Be 3
        }

        It "Estimates every combination of games & sets" {
            $null = & $ScriptPath -Tcg 'one-piece', 'lorcana' -Set 'set-a', 'set-b' -OutputPath $OutputPath -ThrottleLimit 1 -WhatIf

            Should -Invoke Get-APITCGProduct -Times 4 -Exactly -ParameterFilter { $Raw }
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Raw -and $Tcg -eq 'lorcana' -and $Set -eq 'set-b' }
        }

        It "Uses only the set when no game is given" {
            $null = & $ScriptPath -Set 'one-piece-romance-dawn' -OutputPath $OutputPath -ThrottleLimit 1 -WhatIf

            Should -Invoke Get-APITCGTcg -Times 0 -Exactly
            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $Raw -and $Set -eq 'one-piece-romance-dawn' -and -not $Tcg }
        }

        It "Lists every game when no game or set is given" {
            $null = & $ScriptPath -OutputPath $OutputPath -ThrottleLimit 1 -WhatIf

            Should -Invoke Get-APITCGTcg -Times 1 -Exactly
            Should -Invoke Get-APITCGProduct -Times 2 -Exactly -ParameterFilter { $Raw }
        }

        It "Does not read the products of a game without products" {
            Mock Get-APITCGProduct { [PSCustomObject]@{ success = $true; total = 0; data = @() } } -ParameterFilter { $Raw }

            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            Should -Invoke Get-APITCGProduct -Times 0 -Exactly -ParameterFilter { $AllResults }
            $Result.Downloaded | Should -Be 0
        }

        It "Reads the products with the cursor (-AllResults)" {
            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            Should -Invoke Get-APITCGProduct -Times 1 -Exactly -ParameterFilter { $AllResults -and $Tcg -eq 'one-piece' }
        }

    }

    Context "Downloads" {

        It "Downloads the large image of a card to <tcg>\<set>\<id>_<code>_<name>.jpg" {
            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.Downloaded | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq "$CdnUrl/100_in_1000x1000.jpg" }
            $Files = @(Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.jpg')
            $Files.Count | Should -Be 1
            $Files[0].Directory.Name | Should -Be 'one-piece-romance-dawn'
            $Files[0].Directory.Parent.Name | Should -Be 'one-piece'
        }

        It "Sanitizes the file names" {
            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Name = (Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.jpg').Name
            $Name | Should -Match '^100_OP01_001_Luffy'
            $Name | Should -Not -Match '[\\/:*?"<>|]'
            $Name | Should -Not -Match '\s'
            $Name | Should -Not -Match '\.part'
        }

        It "Saves sizes of every image with the size in the name with -Size All" {
            $Result = & $ScriptPath -Tcg 'one-piece' -Size All -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.Downloaded | Should -Be 3
            $Names = @(Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.jpg' | Select-Object -ExpandProperty Name)
            ($Names -like '*_small.jpg').Count | Should -Be 1
            ($Names -like '*_medium.jpg').Count | Should -Be 1
            ($Names -like '*_large.jpg').Count | Should -Be 1
        }

        It "Downloads only the requested size" {
            $null = & $ScriptPath -Tcg 'one-piece' -Size small -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq "$CdnUrl/100_200w.jpg" }
        }

        It "Uses the product tcg & set folders of products without a set" {
            Mock Get-APITCGProduct { @([PSCustomObject]@{ _id = 7; name = 'Loose'; code = 'X1'; tcg = 'lorcana'; set = $null; images = @(New-TestImage -Id 7) }) } -ParameterFilter { $AllResults }

            $null = & $ScriptPath -Tcg 'lorcana' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $File = Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.jpg'
            $File.Directory.Name | Should -Be 'no-set'
            $File.Directory.Parent.Name | Should -Be 'lorcana'
        }

        It "Neutralizes path characters in the folder names" {
            Mock Get-APITCGProduct { @([PSCustomObject]@{ _id = 8; name = '..\..\evil'; code = '../x'; tcg = [PSCustomObject]@{ _id = '..' }; set = [PSCustomObject]@{ _id = '../../outside' }; images = @(New-TestImage -Id 8) }) } -ParameterFilter { $AllResults }

            $Base = Join-Path -Path $TestDrive -ChildPath "traversal_$([guid]::NewGuid().ToString('N'))"
            $OutputPath = Join-Path -Path $Base -ChildPath 'out'

            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Files = @(Get-ChildItem -Path $Base -Recurse -File -Filter '*.jpg')
            $Files.Count | Should -Be 1
            $Files[0].FullName.StartsWith($OutputPath) | Should -BeTrue
        }

        It "Never sends the x-api-key header (or any header) to the image hosts" {
            $null = & $ScriptPath -Tcg 'one-piece' -Size All -IncludeSilhouette -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            Should -Invoke Invoke-WebRequest -Times 0 -Exactly -ParameterFilter { $Headers -and $Headers.Count -gt 0 }
            Should -Invoke Invoke-WebRequest -Times 0 -Exactly -ParameterFilter { $Authentication -or $Token -or $Credential }
            Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter { $Uri -like 'https://api.apitcg.com/api/silhouettes/*' }
        }

        It "Does not contain code that sets request headers" {
            $Text = [System.IO.File]::ReadAllText($ScriptPath)
            $Text | Should -Not -Match '(?i)-Headers\b'
            $Text | Should -Not -Match '(?i)Headers\s*='
            $Text | Should -Not -Match '(?i)Get-APITCGAPIKey\s+[^\r\n]*-AsPlainText'
        }

        It "Only downloads https urls" {
            Mock Get-APITCGProduct { @([PSCustomObject]@{ _id = 9; name = 'Http'; code = 'H1'; tcg = [PSCustomObject]@{ _id = 'one-piece' }; set = $null; images = @([PSCustomObject]@{ small = 'http://example.com/a.jpg'; medium = 'http://example.com/a.jpg'; large = 'http://example.com/a.jpg' }) }) } -ParameterFilter { $AllResults }

            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false -WarningAction SilentlyContinue

            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
            $Result.Failed | Should -Be 1
        }

    }

    Context "Silhouettes & existing files" {

        It "Skips silhouettes by default" {
            $Result = & $ScriptPath -Tcg 'one-piece' -Size All -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.SkippedSilhouette | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 0 -Exactly -ParameterFilter { $Uri -like '*/api/silhouettes/*' }
            @(Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.svg').Count | Should -Be 0
        }

        It "Downloads silhouettes with -IncludeSilhouette" {
            $Result = & $ScriptPath -Tcg 'one-piece' -IncludeSilhouette -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.SkippedSilhouette | Should -Be 0
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -like '*/api/silhouettes/101.svg*' }
            @(Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.svg').Count | Should -Be 1
        }

        It "Skips files that already exist" {
            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false
            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.Existing | Should -Be 1
            $Result.Downloaded | Should -Be 0
            Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        }

        It "Downloads files that already exist again with -Force" {
            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false
            $Result = & $ScriptPath -Tcg 'one-piece' -Force -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.Downloaded | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 2 -Exactly
        }

    }

    Context "Retries & failures" {

        It "Retries a failed download" {
            $script:Calls = 0
            Mock Invoke-WebRequest {
                $script:Calls++
                if ($script:Calls -lt 3) { throw 'The connection was closed' }
                Set-Content -LiteralPath $OutFile -Value 'image'
            }

            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -RetryCount 3 -RetryDelaySeconds 0 -Confirm:$false

            $Result.Downloaded | Should -Be 1
            Should -Invoke Invoke-WebRequest -Times 3 -Exactly
            @(Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.part').Count | Should -Be 0
        }

        It "Reports a download that keeps failing & leaves no partial file" {
            Mock Invoke-WebRequest { Set-Content -LiteralPath $OutFile -Value 'partial'; throw 'The connection was closed' }

            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -RetryCount 2 -RetryDelaySeconds 0 -Confirm:$false -WarningAction SilentlyContinue

            $Result.Failed | Should -Be 1
            $Result.Downloaded | Should -Be 0
            Should -Invoke Invoke-WebRequest -Times 3 -Exactly
            @(Get-ChildItem -Path $OutputPath -Recurse -File -Filter '*.jpg*').Count | Should -Be 0
            (Import-Csv -Path (Join-Path -Path $OutputPath -ChildPath 'manifest.csv') | Where-Object ProductId -eq '100').Status | Should -Be 'Failed'
        }

    }

    Context "manifest.csv" {

        It "Writes a manifest with the result of every image" {
            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $ManifestPath = Join-Path -Path $OutputPath -ChildPath 'manifest.csv'
            $ManifestPath | Should -Exist

            $Rows = @(Import-Csv -Path $ManifestPath)
            ($Rows[0].PSObject.Properties.Name) -join ',' | Should -Be 'ProductId,Name,Code,Tcg,Set,Url,Path,Status'
            $Rows.Count | Should -Be 3

            $Card = $Rows | Where-Object ProductId -eq '100'
            $Card.Status | Should -Be 'Downloaded'
            $Card.Tcg | Should -Be 'one-piece'
            $Card.Set | Should -Be 'one-piece-romance-dawn'
            $Card.Code | Should -Be 'OP01/001'
            $Card.Url | Should -Be "$CdnUrl/100_in_1000x1000.jpg"
            $Card.Path | Should -Exist

            ($Rows | Where-Object ProductId -eq '101').Status | Should -Be 'SkippedSilhouette'
            ($Rows | Where-Object ProductId -eq '102').Status | Should -Be 'NoImage'
        }

        It "Keeps the rows of earlier runs & updates the rows of the same images" {
            $ManifestPath = Join-Path -Path $OutputPath -ChildPath 'manifest.csv'

            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            Mock Get-APITCGProduct { @([PSCustomObject]@{ _id = 7; name = 'Loose'; code = 'X1'; tcg = 'lorcana'; set = $null; images = @(New-TestImage -Id 7) }) } -ParameterFilter { $AllResults }
            $null = & $ScriptPath -Tcg 'lorcana' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Rows = @(Import-Csv -Path $ManifestPath)
            $Rows.Count | Should -Be 4
            @($Rows | Where-Object Tcg -eq 'lorcana').Count | Should -Be 1

            # Running the first game again changes the status of its card to Exists, without adding rows
            Mock Get-APITCGProduct { $TestProducts } -ParameterFilter { $AllResults }
            $null = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false
            $Rows = @(Import-Csv -Path $ManifestPath)
            $Rows.Count | Should -Be 4
            ($Rows | Where-Object ProductId -eq '100').Status | Should -Be 'Exists'
        }

        It "Returns a summary" {
            $Result = & $ScriptPath -Tcg 'one-piece' -OutputPath $OutputPath -ThrottleLimit 1 -Confirm:$false

            $Result.Products | Should -Be 3
            $Result.Downloaded | Should -Be 1
            $Result.SkippedSilhouette | Should -Be 1
            $Result.NoImage | Should -Be 1
            $Result.Failed | Should -Be 0
            $Result.ManifestPath | Should -Be (Join-Path -Path $OutputPath -ChildPath 'manifest.csv')
        }

    }

}
