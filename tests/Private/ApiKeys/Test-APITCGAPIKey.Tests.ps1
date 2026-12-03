<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Test-APITCGAPIKey.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the Test-APITCGAPIKey function

.DESCRIPTION
    Pester tests for the Test-APITCGAPIKey function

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

Describe "Testing [ $CommandName ] function with [ $PesterTestName ]" -Tag @('apiKeys') {

    BeforeEach {
        Remove-Variable -Name APITCGModuleRateLimit -Scope Global -Force -ErrorAction SilentlyContinue
        Add-APITCGBaseURI -BaseUri 'https://api.example.org'
        Add-APITCGAPIKey -ApiKey 'unit-test-key'
    }

    Context "[ $CommandName ] testing function" {

        It "Writes an error when the base uri or API key are not set" {
            Remove-APITCGAPIKey -WarningAction SilentlyContinue
            Remove-APITCGBaseURI -WarningAction SilentlyContinue
            Test-APITCGAPIKey -ErrorVariable TestError -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            $TestError | Should -Not -BeNullOrEmpty
        }

        It "Makes a single GET request to /api/tcgs?limit=1 with the API key" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                [PSCustomObject]@{ StatusCode = 200; StatusDescription = 'OK'; Headers = @{ 'RateLimit' = 'limit=300, remaining=299, reset=60'; 'RateLimit-Policy' = '300;w=60' } }
            }

            $Result = Test-APITCGAPIKey
            $Result.StatusCode | Should -Be 200
            $Result.StatusDescription | Should -Be 'OK'
            $Result.URI | Should -Be 'https://api.example.org/api/tcgs?limit=1'

            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'GET' -and $Uri.AbsoluteUri -eq 'https://api.example.org/api/tcgs?limit=1' -and $Headers['x-api-key'] -eq 'unit-test-key' -and -not $Headers.ContainsKey('Authorization')
            }
        }

        It "Returns the rate limit & saves it" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                [PSCustomObject]@{ StatusCode = 200; StatusDescription = 'OK'; Headers = @{ 'RateLimit' = 'limit=300, remaining=299, reset=60'; 'RateLimit-Policy' = '300;w=60' } }
            }

            $Result = Test-APITCGAPIKey
            $Result.RateLimit.Limit | Should -Be 300
            $Result.RateLimit.Remaining | Should -Be 299
            $Result.RateLimit.Policy | Should -Be '300;w=60'
            (Get-APITCGRateLimit).Remaining | Should -Be 299
        }

        It "Returns no rate limit when the response does not have the headers" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { [PSCustomObject]@{ StatusCode = 200; StatusDescription = 'OK'; Headers = @{} } }
            (Test-APITCGAPIKey).RateLimit | Should -BeNullOrEmpty
        }

        It "Returns the status code when the API key is not accepted" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Ex = [FakeHttpException]::new('Unauthorized')
                $Ex.Response = [PSCustomObject]@{ StatusCode = 401; StatusDescription = 'Unauthorized'; ReasonPhrase = 'Unauthorized'; Headers = @{ 'RateLimit' = 'limit=300, remaining=298, reset=10' } }
                throw $Ex
            }

            $Result = Test-APITCGAPIKey
            $Result.StatusCode | Should -Be 401
            $Result.Method | Should -Be 'GET'
            $Result.URI | Should -Be 'https://api.example.org/api/tcgs?limit=1'
            (Get-APITCGRateLimit).Remaining | Should -Be 298
        }

        It "Returns a result without a status code when there is no response" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw [System.InvalidOperationException]::new('No such host is known') }
            $Result = Test-APITCGAPIKey
            $Result.StatusCode | Should -BeNullOrEmpty
            $Result.Message | Should -Match 'No such host'
        }

        It "Allows a custom base uri" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { [PSCustomObject]@{ StatusCode = 200; StatusDescription = 'OK'; Headers = @{} } }
            (Test-APITCGAPIKey -BaseUri 'https://custom.example.org/').URI | Should -Be 'https://custom.example.org/api/tcgs?limit=1'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Uri.AbsoluteUri -eq 'https://custom.example.org/api/tcgs?limit=1' }
        }

    }

}
