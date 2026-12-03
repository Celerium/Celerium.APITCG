<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Get-APITCGResponseHeader.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the Get-APITCGResponseHeader function

.DESCRIPTION
    Pester tests for the Get-APITCGResponseHeader function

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

Describe "Testing [ $CommandName ] function with [ $PesterTestName ]" -Tag @('apiCalls') {

    BeforeAll {
        if ($PSEdition -eq 'Desktop') { Add-Type -AssemblyName System.Net.Http }
    }

    Context "[ $CommandName ] header shapes of Windows PowerShell & PowerShell 7+" {

        It "Reads a hashtable" {
            Get-APITCGResponseHeader -Headers @{ 'RateLimit' = 'limit=300, remaining=1, reset=2' } -Name 'RateLimit' | Should -Be 'limit=300, remaining=1, reset=2'
        }

        It "Reads a Dictionary[string,string] (Windows PowerShell response)" {
            $Headers = [System.Collections.Generic.Dictionary[string, string]]::new()
            $Headers['RateLimit'] = 'limit=300, remaining=1, reset=2'
            Get-APITCGResponseHeader -Headers $Headers -Name 'RateLimit' | Should -Be 'limit=300, remaining=1, reset=2'
        }

        It "Reads a Dictionary[string,string[]] (PowerShell 7+ response)" {
            $Headers = [System.Collections.Generic.Dictionary[string, string[]]]::new()
            $Headers['RateLimit'] = [string[]]@('limit=300, remaining=1, reset=2')
            Get-APITCGResponseHeader -Headers $Headers -Name 'RateLimit' | Should -Be 'limit=300, remaining=1, reset=2'
        }

        It "Reads a WebHeaderCollection (Windows PowerShell error response)" {
            $Headers = [System.Net.WebHeaderCollection]::new()
            $Headers.Add('Retry-After', '7')
            Get-APITCGResponseHeader -Headers $Headers -Name 'Retry-After' | Should -Be '7'
        }

        It "Reads HttpResponseHeaders (PowerShell 7+ error response)" {
            $Message = [System.Net.Http.HttpResponseMessage]::new()
            $Message.Headers.Add('Retry-After', '7')
            [void]$Message.Headers.TryAddWithoutValidation('RateLimit', 'limit=300, remaining=0, reset=9')
            Get-APITCGResponseHeader -Headers $Message.Headers -Name 'Retry-After' | Should -Be '7'
            Get-APITCGResponseHeader -Headers $Message.Headers -Name 'RateLimit' | Should -Be 'limit=300, remaining=0, reset=9'
            $Message.Dispose()
        }

        It "Does not care about the case of the name" {
            $Dictionary = [System.Collections.Generic.Dictionary[string, string]]::new()
            $Dictionary['RATELIMIT'] = 'value'
            $Collection = [System.Net.WebHeaderCollection]::new()
            $Collection.Add('RateLimit', 'value')

            Get-APITCGResponseHeader -Headers @{ 'ratelimit' = 'value' } -Name 'RateLimit' | Should -Be 'value'
            Get-APITCGResponseHeader -Headers $Dictionary -Name 'RateLimit' | Should -Be 'value'
            Get-APITCGResponseHeader -Headers $Collection -Name 'ratelimit' | Should -Be 'value'
        }

        It "Joins multiple values" {
            Get-APITCGResponseHeader -Headers @{ 'X-Test' = [string[]]@('a', 'b') } -Name 'X-Test' | Should -Be 'a, b'
        }

        It "Returns `$null for a header that does not exist" {
            $Message = [System.Net.Http.HttpResponseMessage]::new()
            Get-APITCGResponseHeader -Headers @{ 'a' = 'b' } -Name 'RateLimit' | Should -BeNullOrEmpty
            Get-APITCGResponseHeader -Headers ([System.Collections.Generic.Dictionary[string, string[]]]::new()) -Name 'RateLimit' | Should -BeNullOrEmpty
            Get-APITCGResponseHeader -Headers ([System.Net.WebHeaderCollection]::new()) -Name 'RateLimit' | Should -BeNullOrEmpty
            Get-APITCGResponseHeader -Headers $Message.Headers -Name 'RateLimit' | Should -BeNullOrEmpty
            $Message.Dispose()
        }

        It "Returns `$null when there are no headers" {
            Get-APITCGResponseHeader -Headers $null -Name 'RateLimit' | Should -BeNullOrEmpty
        }

    }

}
