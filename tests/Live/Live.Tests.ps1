<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Live.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Optional read-only integration tests against the real APITCG API

.DESCRIPTION
    Pester tests that make real GET requests against the APITCG API

    These tests are tagged with 'Live' and are excluded by default. They are skipped unless
    the following environment variable is set:

        APITCG_API_KEY      An APITCG API key

    APITCG_BASE_URI can optionally be set to use another base uri than https://api.apitcg.com

    Every request is a read-only GET request, no write function is ever called. The API key has a monthly
    request quota (Free plan = 1,000 requests per month), so the tests make at most 8 requests with page
    sizes of 1 item & never use -AllResults. Tests that need data are skipped when the API does not return any

    Requests made by the tests:
        1. Get-APITCGHealth
        2. Get-APITCGTcg -Limit 1
        3. Get-APITCGSet -Tcg <first tcg>
        4. Get-APITCGProduct -Tcg <first tcg> -Limit 1
        5. Get-APITCGProduct -Id <first product>
        6. Get-APITCGHistoryPrice -ProductId <first product> -Limit 1
        7. Test-APITCGAPIKey
        8. Get-APITCGTcg with an invalid API key (errors do not count against the quota)

.PARAMETER ModuleName
    The name of the local module to import

.PARAMETER Version
    The version of the local module to import

.PARAMETER BuildTarget
    Which version of the module to run tests against

    Allowed values:
        'built', 'notBuilt'

.EXAMPLE
    .\build\Invoke-PesterTests.ps1 -Version 1.0.0 -IncludeTag Live -ExcludeTag Online

    Runs only the live tests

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
    $PesterTestName     = (Get-Item -Path $PSCommandPath).Name
    $LiveConfigured     = [bool]$env:APITCG_API_KEY
}

BeforeAll {

    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    if ($env:APITCG_API_KEY) {

        Import-TestModule -ModuleName $ModuleName -Version $Version -BuildTarget $BuildTarget -KeepEnvironment

        # Data used by the tests that need an existing item, requested once (requests 1 - 6)
        $Health         = Get-APITCGHealth
        $TcgPage        = Get-APITCGTcg -Limit 1 -Raw
        $FirstTcg       = @($TcgPage.data) | Select-Object -First 1

        $Sets           = if ($FirstTcg) { @(Get-APITCGSet -Tcg $FirstTcg._id) } else { @() }

        $ProductPage    = if ($FirstTcg) { Get-APITCGProduct -Tcg $FirstTcg._id -Limit 1 -Raw }
        $FirstProduct   = if ($ProductPage) { @($ProductPage.data) | Select-Object -First 1 }

        $ProductById    = if ($FirstProduct) { Get-APITCGProduct -Id $FirstProduct._id }
        $History        = if ($FirstProduct) { @(Get-APITCGHistoryPrice -ProductId $FirstProduct._id -Limit 1) } else { @() }

    }

}

AfterAll {
    Remove-TestModule -ModuleName $ModuleName
}

Describe "Testing the live read-only functions of [ $ModuleName ] with [ $PesterTestName ]" -Tag @('Live') -Skip:(-not $LiveConfigured) {

    Context "Health" {

        It "Get-APITCGHealth returns the API version" {
            $Health.version | Should -Not -BeNullOrEmpty
            $Health.message | Should -Not -BeNullOrEmpty
        }

    }

    Context "TCGs & sets" {

        It "Get-APITCGTcg -Limit 1 returns one TCG & the wrapped response with -Raw" {
            $TcgPage.success | Should -BeTrue
            @($TcgPage.data).Count | Should -Be 1
            $FirstTcg._id | Should -Not -BeNullOrEmpty
            $FirstTcg.name | Should -Not -BeNullOrEmpty
        }

        It "Get-APITCGSet returns the sets of a TCG" {
            if (-not $FirstTcg) { Set-ItResult -Skipped -Because 'the API did not return a TCG'; return }
            $Sets.Count | Should -BeGreaterThan 0
            $Sets[0]._id | Should -Not -BeNullOrEmpty
        }

    }

    Context "Products & price history" {

        It "Get-APITCGProduct -Limit 1 -Raw returns one product & the total number of products" {
            if (-not $FirstProduct) { Set-ItResult -Skipped -Because 'the TCG does not have a product'; return }
            @($ProductPage.data).Count | Should -Be 1
            [long]$ProductPage.total | Should -BeGreaterOrEqual 1
            $FirstProduct._id | Should -Not -BeNullOrEmpty
        }

        It "Get-APITCGProduct -Id returns the product" {
            if (-not $FirstProduct) { Set-ItResult -Skipped -Because 'the TCG does not have a product'; return }
            $ProductById._id | Should -Be $FirstProduct._id
            $ProductById.name | Should -Be $FirstProduct.name
        }

        It "Get-APITCGHistoryPrice returns at most the requested number of price records" {
            if (-not $FirstProduct) { Set-ItResult -Skipped -Because 'the TCG does not have a product'; return }
            $History.Count | Should -BeLessOrEqual 1
        }

    }

    Context "Authentication & rate limit" {

        It "Test-APITCGAPIKey returns a 200 status code & the rate limit" {
            $Result = Test-APITCGAPIKey
            $Result.StatusCode | Should -Be 200
            $Result.RateLimit | Should -Not -BeNullOrEmpty
            $Result.RateLimit.Limit | Should -BeGreaterThan 0
        }

        It "Saves the rate limit of the responses" {
            $RateLimit = Get-APITCGRateLimit
            $RateLimit | Should -Not -BeNullOrEmpty
            $RateLimit.Limit | Should -BeGreaterThan 0
            $RateLimit.Remaining | Should -BeLessOrEqual $RateLimit.Limit
            $RateLimit.ResetSeconds | Should -BeLessOrEqual 60
            $RateLimit.Policy | Should -Match 'w=\d+'
        }

        It "Rejects an invalid API key with a 401 error" {
            $ValidKey = Get-APITCGAPIKey
            try {
                Add-APITCGAPIKey -ApiKey 'invalid-key-for-the-live-test'
                { Get-APITCGTcg -Limit 1 -WarningAction SilentlyContinue } | Should -Throw '*401*'
            }
            finally { Add-APITCGAPIKey -ApiKeySecureString $ValidKey }
        }

    }

}
