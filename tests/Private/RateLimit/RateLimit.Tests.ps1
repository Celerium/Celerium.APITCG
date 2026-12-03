<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: RateLimit.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the ConvertTo-APITCGRateLimit & Get-APITCGRateLimit functions

.DESCRIPTION
    Pester tests for the ConvertTo-APITCGRateLimit & Get-APITCGRateLimit functions

    No real API calls are made, Invoke-WebRequest is mocked or not used in every test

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
    Add-FakeHttpException
}

AfterAll {
    Remove-TestModule -ModuleName $ModuleName
}

BeforeDiscovery {
    $PesterTestName = (Get-Item -Path $PSCommandPath).Name
    $CommandName = $PesterTestName -replace '.Tests.ps1',''
}

Describe "Testing the rate limit functions with [ $PesterTestName ]" -Tag @('rateLimit') {

    BeforeEach {
        Remove-Variable -Name APITCGModuleRateLimit -Scope Global -Force -ErrorAction SilentlyContinue
    }

    Context "[ ConvertTo-APITCGRateLimit ] testing function" {

        It "Converts the RateLimit & RateLimit-Policy headers" {
            $Result = ConvertTo-APITCGRateLimit -Headers @{ 'RateLimit' = 'limit=300, remaining=292, reset=28'; 'RateLimit-Policy' = '300;w=60' }
            $Result.Limit | Should -Be 300
            $Result.Remaining | Should -Be 292
            $Result.ResetSeconds | Should -Be 28
            $Result.Policy | Should -Be '300;w=60'
        }

        It "Returns UTC dates" {
            $Before = [datetime]::UtcNow
            $Result = ConvertTo-APITCGRateLimit -Headers @{ 'RateLimit' = 'limit=300, remaining=292, reset=28' }
            $Result.RetrievedAt.Kind | Should -Be 'Utc'
            $Result.RetrievedAt | Should -BeGreaterOrEqual $Before
            ($Result.ResetAt - $Result.RetrievedAt).TotalSeconds | Should -Be 28
        }

        It "Returns the properties of the rate limit object" {
            $Result = ConvertTo-APITCGRateLimit -Headers @{ 'RateLimit' = 'limit=300, remaining=292, reset=28' }
            ($Result.PSObject.Properties.Name) -join ',' | Should -Be 'Limit,Remaining,ResetSeconds,Policy,ResetAt,RetrievedAt'
        }

        It "Returns `$null without a RateLimit header" {
            ConvertTo-APITCGRateLimit -Headers @{ 'Content-Type' = 'application/json' } | Should -BeNullOrEmpty
            ConvertTo-APITCGRateLimit -Headers $null | Should -BeNullOrEmpty
        }

        It "Returns `$null when the RateLimit header can not be read" {
            ConvertTo-APITCGRateLimit -Headers @{ 'RateLimit' = 'something-else' } | Should -BeNullOrEmpty
        }

        It "Reads the header of a PowerShell 7+ response" {
            $Headers = [System.Collections.Generic.Dictionary[string, string[]]]::new()
            $Headers['RateLimit'] = [string[]]@('limit=300, remaining=0, reset=60')
            (ConvertTo-APITCGRateLimit -Headers $Headers).Remaining | Should -Be 0
        }

    }

    Context "[ Get-APITCGRateLimit ] testing function" {

        It "Warns when no rate limit was observed" {
            Get-APITCGRateLimit -WarningVariable RateWarning -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            $RateWarning | Should -Not -BeNullOrEmpty
        }

        It "Returns the last rate limit without making a request" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw 'Unexpected request' }
            Set-Variable -Name APITCGModuleRateLimit -Value ([PSCustomObject]@{ Limit = 300; Remaining = 12 }) -Scope Global -Force
            (Get-APITCGRateLimit).Remaining | Should -Be 12
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

    }

}
