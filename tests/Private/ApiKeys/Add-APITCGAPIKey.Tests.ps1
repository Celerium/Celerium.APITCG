<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Add-APITCGAPIKey.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the Add-APITCGAPIKey, Get-APITCGAPIKey, & Remove-APITCGAPIKey functions

.DESCRIPTION
    Pester tests for the Add-APITCGAPIKey, Get-APITCGAPIKey, & Remove-APITCGAPIKey functions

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

Describe "Testing the API key functions with [ $PesterTestName ]" -Tag @('apiKeys') {

    BeforeEach {
        Remove-APITCGAPIKey -WarningAction SilentlyContinue
    }

    Context "[ Add-APITCGAPIKey ] testing function" {

        It "Should have an alias of [ Set-APITCGAPIKey ]" {
            Get-Alias -Name Set-APITCGAPIKey | Should -Not -BeNullOrEmpty
        }

        It "Stores the API key as a SecureString" {
            Add-APITCGAPIKey -ApiKey 'key123'
            $APITCGModuleApiKey | Should -BeOfType [System.Security.SecureString]
            Get-APITCGAPIKey | Should -BeOfType [System.Security.SecureString]
        }

        It "Does not store the API key as plain text" {
            Add-APITCGAPIKey -ApiKey 'key123'
            Get-Variable -Scope Global -Name 'APITCGModule*' | ForEach-Object { $_.Value } | Where-Object { $_ -is [string] -and $_ -eq 'key123' } | Should -BeNullOrEmpty
        }

        It "Does not use a secret key or an access token" {
            Add-APITCGAPIKey -ApiKey 'key123'
            Get-Variable -Name APITCGModuleApiSecretKey -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            Get-Variable -Name APITCGModuleAccessToken -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
            (Get-Command -Name Add-APITCGAPIKey).Parameters.Keys | Should -Not -Contain 'ApiSecretKey'
        }

        It "Should accept the API key from the pipeline" {
            'key123' | Add-APITCGAPIKey
            Get-APITCGAPIKey -AsPlainText | Should -Be 'key123'
        }

        It "Should accept the API key by position" {
            Add-APITCGAPIKey 'key123'
            Get-APITCGAPIKey -AsPlainText | Should -Be 'key123'
        }

        It "Should accept a SecureString API key" {
            $Secure = ConvertTo-SecureString 'secure123' -AsPlainText -Force
            Add-APITCGAPIKey -ApiKeySecureString $Secure
            Get-APITCGAPIKey -AsPlainText | Should -Be 'secure123'
        }

        It "Removes spaces around the API key" {
            Add-APITCGAPIKey -ApiKey '  key123 '
            Get-APITCGAPIKey -AsPlainText | Should -Be 'key123'
        }

        It "Prompts for the API key when none is provided" {
            Mock Read-Host -ModuleName $ModuleName { ConvertTo-SecureString 'prompted' -AsPlainText -Force }
            Add-APITCGAPIKey
            Get-APITCGAPIKey -AsPlainText | Should -Be 'prompted'
            Should -Invoke Read-Host -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Prompts for the API key when an empty value is provided" {
            Mock Read-Host -ModuleName $ModuleName { ConvertTo-SecureString 'prompted' -AsPlainText -Force }
            Add-APITCGAPIKey -ApiKey ''
            Get-APITCGAPIKey -AsPlainText | Should -Be 'prompted'
        }

        It "Throws when the prompted API key is empty" {
            Mock Read-Host -ModuleName $ModuleName { [System.Security.SecureString]::new() }
            { Add-APITCGAPIKey } | Should -Throw '*empty*'
            Get-APITCGAPIKey -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It "Replaces an existing API key" {
            Add-APITCGAPIKey -ApiKey 'first'
            Add-APITCGAPIKey -ApiKey 'second'
            Get-APITCGAPIKey -AsPlainText | Should -Be 'second'
        }

    }

    Context "[ Get-APITCGAPIKey ] testing function" {

        It "Warns when no key is set" {
            Get-APITCGAPIKey -WarningVariable KeyWarning -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            $KeyWarning | Should -Not -BeNullOrEmpty
        }

        It "Returns a SecureString by default" {
            Add-APITCGAPIKey -ApiKey 'key123'
            Get-APITCGAPIKey | Should -BeOfType [System.Security.SecureString]
        }

        It "Returns plain text with -AsPlainText" {
            Add-APITCGAPIKey -ApiKey 'key123'
            Get-APITCGAPIKey -AsPlainText | Should -BeExactly 'key123'
        }

    }

    Context "[ Remove-APITCGAPIKey ] testing function" {

        It "Removes the API key" {
            Add-APITCGAPIKey -ApiKey 'key123'
            Remove-APITCGAPIKey
            Get-APITCGAPIKey -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            Get-Variable -Name APITCGModuleApiKey -Scope Global -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }

        It "Warns when there is nothing to remove" {
            Remove-APITCGAPIKey -WarningVariable RemoveWarning -WarningAction SilentlyContinue
            $RemoveWarning | Should -Not -BeNullOrEmpty
        }

        It "Honors -WhatIf" {
            Add-APITCGAPIKey -ApiKey 'key123'
            Remove-APITCGAPIKey -WhatIf
            Get-APITCGAPIKey -AsPlainText | Should -Be 'key123'
        }

    }

}
