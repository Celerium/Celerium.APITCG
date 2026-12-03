<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Add-APITCGBaseURI.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the Add-APITCGBaseURI, Get-APITCGBaseURI, & Remove-APITCGBaseURI functions

.DESCRIPTION
    Pester tests for the Add-APITCGBaseURI, Get-APITCGBaseURI, & Remove-APITCGBaseURI functions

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

Describe "Testing the base uri functions with [ $PesterTestName ]" -Tag @('baseUri') {

    BeforeEach {
        Remove-APITCGBaseURI -WarningAction SilentlyContinue
    }

    Context "[ Add-APITCGBaseURI ] testing function" {

        It "Should have an alias of [ Set-APITCGBaseURI ]" {
            Get-Alias -Name Set-APITCGBaseURI | Should -Not -BeNullOrEmpty
        }

        It "Uses the production host by default" {
            Add-APITCGBaseURI
            Get-APITCGBaseURI | Should -BeExactly 'https://api.apitcg.com'
        }

        It "Does not have a data center or an API path" {
            $Parameters = (Get-Command -Name Add-APITCGBaseURI).Parameters.Keys
            $Parameters | Should -Not -Contain 'DataCenter'
            $Parameters | Should -Not -Contain 'BaseApiUri'
            Get-Variable -Name APITCGModuleBaseApiUri -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It "Sets the base uri" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
        }

        It "Should accept a value from the pipeline" {
            'https://api.example.org' | Add-APITCGBaseURI
            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
        }

        It "Should accept a value by position" {
            Add-APITCGBaseURI 'https://api.example.org'
            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
        }

        It "Removes a trailing slash" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org/'
            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
        }

        It "Only keeps the scheme & host" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org/api/products?limit=1'
            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
        }

        It "Keeps a custom port" {
            Add-APITCGBaseURI -BaseURI 'https://localhost:8443/api'
            Get-APITCGBaseURI | Should -Be 'https://localhost:8443'
        }

        It "Rejects an invalid uri <_>" -ForEach 'http://api.example.org', 'api.example.org', 'ftp://api.example.org', 'not a uri' {
            { Add-APITCGBaseURI -BaseURI $_ } | Should -Throw '*not valid*'
            Get-APITCGBaseURI -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        }

    }

    Context "[ Get-APITCGBaseURI ] testing function" {

        It "Warns when the base uri is not set" {
            Get-APITCGBaseURI -WarningVariable UriWarning -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            $UriWarning | Should -Not -BeNullOrEmpty
        }

    }

    Context "[ Remove-APITCGBaseURI ] testing function" {

        It "Removes the base uri" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Remove-APITCGBaseURI
            Get-APITCGBaseURI -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It "Warns when there is nothing to remove" {
            Remove-APITCGBaseURI -WarningVariable RemoveWarning -WarningAction SilentlyContinue
            $RemoveWarning | Should -Not -BeNullOrEmpty
        }

        It "Honors -WhatIf" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Remove-APITCGBaseURI -WhatIf
            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
        }

    }

}
