<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Export-APITCGModuleSettings.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the Export, Import, Get, & Remove APITCGModuleSettings functions

.DESCRIPTION
    Pester tests for the module settings functions

    The SecureString encryption cmdlets are mocked so that the tests behave the same on
    Windows, Linux, & macOS. A real DPAPI round trip is only tested on Windows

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

    $ExportPath = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "Celerium.APITCG_Test_$([guid]::NewGuid().ToString('N'))"
}

AfterAll {
    if (Test-Path -Path $ExportPath) { Remove-Item -Path $ExportPath -Recurse -Force }
    Remove-TestModule -ModuleName $ModuleName
}

BeforeDiscovery {
    $PesterTestName = (Get-Item -Path $PSCommandPath).Name
    $IsWindowsPlatform = ($PSEdition -eq 'Desktop' -or $IsWindows)
}

Describe "Testing the module settings functions with [ $PesterTestName ]" -Tag @('moduleSettings') {

    BeforeEach {
        # The environment variables of the user must not change the result of the tests
        $Script:SavedEnvironment = @{}
        foreach ($Name in 'APITCG_BASE_URI', 'APITCG_API_KEY') {
            $Script:SavedEnvironment[$Name] = [Environment]::GetEnvironmentVariable($Name)
            [Environment]::SetEnvironmentVariable($Name, $null)
        }

        Remove-APITCGAPIKey -WarningAction SilentlyContinue
        Remove-APITCGBaseURI -WarningAction SilentlyContinue
        if (Test-Path -Path $ExportPath) { Remove-Item -Path $ExportPath -Recurse -Force }

        Mock ConvertFrom-SecureString -ModuleName $ModuleName { 'ENCRYPTEDVALUE' }
        Mock ConvertTo-SecureString -ModuleName $ModuleName { Microsoft.PowerShell.Security\ConvertTo-SecureString @PesterBoundParameters }
        Mock ConvertTo-SecureString -ModuleName $ModuleName -ParameterFilter { -not $AsPlainText } {
            Microsoft.PowerShell.Security\ConvertTo-SecureString -String 'restored-key' -AsPlainText -Force
        }
    }

    AfterEach {
        foreach ($Name in $Script:SavedEnvironment.Keys) { [Environment]::SetEnvironmentVariable($Name, $Script:SavedEnvironment[$Name]) }
    }

    Context "[ Export-APITCGModuleSettings ] testing function" {

        It "Throws when the required settings are not set" {
            { Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue } | Should -Throw '*not set*'
            Test-Path -Path $ExportPath | Should -BeFalse
        }

        It "Should export successfully" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'key-12345'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue
            Join-Path -Path $ExportPath -ChildPath 'config.psd1' | Should -Exist
        }

        It "Configuration directory should be hidden on Windows" -Skip:(-not $IsWindowsPlatform) {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'key-12345'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue
            (Get-Item -Path $ExportPath -Force).Attributes | Should -BeLike '*Hidden*'
        }

        It "Configuration file should contain required values & no plain text API key" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'plain-text-token'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue

            $ConfigFile = Import-PowerShellDataFile -Path (Join-Path -Path $ExportPath -ChildPath 'config.psd1')
            $ConfigFile.APITCGModuleBaseUri                | Should -Be 'https://api.example.org'
            $ConfigFile.APITCGModuleApiKey                 | Should -Be 'ENCRYPTEDVALUE'
            $ConfigFile.Keys                               | Should -Not -Contain 'APITCGModuleBaseApiUri'
            $ConfigFile.Keys                               | Should -Not -Contain 'APITCGModuleApiSecretKey'
            $ConfigFile.APITCGModuleJSONConversionDepth    | Should -Not -BeNullOrEmpty

            Get-Content -Path (Join-Path -Path $ExportPath -ChildPath 'config.psd1') -Raw | Should -Not -Match 'plain-text-token'
        }

        It "Uses a custom configuration file name" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'key-12345'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -APITCGConfigFile 'MyConfig.psd1' -WarningAction SilentlyContinue
            Join-Path -Path $ExportPath -ChildPath 'MyConfig.psd1' | Should -Exist
        }

    }

    Context "[ Get-APITCGModuleSettings ] testing function" {

        It "Returns nothing when there is no configuration file" {
            Get-APITCGModuleSettings -APITCGConfigPath $ExportPath | Should -BeNullOrEmpty
        }

        It "Returns the stored configuration" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'key-12345'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue

            (Get-APITCGModuleSettings -APITCGConfigPath $ExportPath).APITCGModuleBaseUri | Should -Be 'https://api.example.org'
        }

    }

    Context "[ Import-APITCGModuleSettings ] testing function" {

        It "Sets the user agent, JSON depth, & the production base URI when there is no configuration file" {
            Import-APITCGModuleSettings -APITCGConfigPath $ExportPath
            $APITCGModuleUserAgent | Should -Match '^Celerium.APITCG/\d+\.\d+\.\d+'
            $APITCGModuleJSONConversionDepth | Should -Be 100
            Get-APITCGBaseURI | Should -Be 'https://api.apitcg.com'
        }

        It "Does not make any request when the settings are imported" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw 'Unexpected request' }
            Mock Invoke-RestMethod -ModuleName $ModuleName { throw 'Unexpected request' }
            { Import-APITCGModuleSettings -APITCGConfigPath $ExportPath } | Should -Not -Throw
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 0 -Exactly
            Should -Invoke Invoke-RestMethod -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Replaces the base uri of the configuration file with the environment variable" {
            Add-APITCGBaseURI -BaseUri 'https://file.example.org'
            Add-APITCGAPIKey -ApiKey 'file-key'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue
            $SavedBase = $env:APITCG_BASE_URI
            try {
                $env:APITCG_BASE_URI = 'https://env.example.org'
                Import-APITCGModuleSettings -APITCGConfigPath $ExportPath
                Get-APITCGBaseURI | Should -Be 'https://env.example.org'
            }
            finally { $env:APITCG_BASE_URI = $SavedBase }
        }

        It "Imports the stored configuration" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'key-12345'
            Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue

            Remove-APITCGAPIKey
            Remove-APITCGBaseURI
            Import-APITCGModuleSettings -APITCGConfigPath $ExportPath

            Get-APITCGBaseURI | Should -Be 'https://api.example.org'
            Get-APITCGAPIKey -AsPlainText | Should -Be 'restored-key'
        }

        It "Warns instead of failing when the configuration file is corrupt" {
            New-Item -Path $ExportPath -ItemType Directory -Force > $null
            Set-Content -Path (Join-Path -Path $ExportPath -ChildPath 'config.psd1') -Value 'this is not a data file'
            Import-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningVariable importWarning -WarningAction SilentlyContinue
            $ImportWarning | Should -Not -BeNullOrEmpty
        }

        It "Uses the environment variables" {
            $SavedBase = $env:APITCG_BASE_URI
            $SavedKey  = $env:APITCG_API_KEY
            try {
                $env:APITCG_BASE_URI    = 'https://env.example.org/'
                $env:APITCG_API_KEY     = 'env-key'
                Import-APITCGModuleSettings -APITCGConfigPath $ExportPath

                Get-APITCGBaseURI | Should -Be 'https://env.example.org'
                Get-APITCGAPIKey -AsPlainText | Should -Be 'env-key'
                Get-APITCGAPIKey | Should -BeOfType [System.Security.SecureString]
            }
            finally {
                $env:APITCG_BASE_URI    = $SavedBase
                $env:APITCG_API_KEY     = $SavedKey
            }
        }

        It "Does not set an API key when the environment variable is not set" {
            $SavedKey = $env:APITCG_API_KEY
            try {
                $env:APITCG_API_KEY = $null
                Import-APITCGModuleSettings -APITCGConfigPath $ExportPath
                Get-APITCGAPIKey -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            }
            finally { $env:APITCG_API_KEY = $SavedKey }
        }

        It "Accepts the parameter names of the configuration path & file aliases" {
            { Import-APITCGModuleSettings -APITCGConfPath $ExportPath -APITCGConfFile 'config.psd1' } | Should -Not -Throw
        }

        It "Warns when the base uri environment variable is not valid" {
            $SavedBase = $env:APITCG_BASE_URI
            try {
                $env:APITCG_BASE_URI = 'http://insecure.example.org'
                Import-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningVariable envWarning -WarningAction SilentlyContinue
                $EnvWarning | Should -Not -BeNullOrEmpty
                Get-APITCGBaseURI | Should -Be 'https://api.apitcg.com'
            }
            finally { $env:APITCG_BASE_URI = $SavedBase }
        }

    }

    Context "[ Remove-APITCGModuleSettings ] testing function" {

        It "Warns when the configuration folder does not exist" {
            Remove-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningVariable removeWarning -WarningAction SilentlyContinue
            $RemoveWarning | Should -Not -BeNullOrEmpty
        }

        It "Honors -WhatIf" {
            New-Item -Path $ExportPath -ItemType Directory -Force > $null
            Remove-APITCGModuleSettings -APITCGConfigPath $ExportPath -WhatIf
            Test-Path -Path $ExportPath | Should -BeTrue
        }

        It "Does not remove the folder or call the variable removal functions with -WhatIf & -AndVariables" {
            $WhatIfPath = Join-Path -Path $TestDrive -ChildPath 'WhatIfSettings'
            New-Item -Path $WhatIfPath -ItemType Directory -Force > $null
            Mock Remove-APITCGAPIKey -ModuleName $ModuleName { }
            Mock Remove-APITCGBaseURI -ModuleName $ModuleName { }

            Remove-APITCGModuleSettings -APITCGConfigPath $WhatIfPath -AndVariables -WhatIf *> $null

            $WhatIfPath | Should -Exist
            Should -Invoke Remove-APITCGAPIKey -ModuleName $ModuleName -Times 0 -Exactly
            Should -Invoke Remove-APITCGBaseURI -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Removes the folder & calls the variable removal functions with -AndVariables" {
            $RemovePath = Join-Path -Path $TestDrive -ChildPath 'RemoveSettings'
            New-Item -Path $RemovePath -ItemType Directory -Force > $null
            Mock Remove-APITCGAPIKey -ModuleName $ModuleName { }
            Mock Remove-APITCGBaseURI -ModuleName $ModuleName { }

            Remove-APITCGModuleSettings -APITCGConfigPath $RemovePath -AndVariables | Out-Null

            $RemovePath | Should -Not -Exist
            Should -Invoke Remove-APITCGAPIKey -ModuleName $ModuleName -Times 1 -Exactly
            Should -Invoke Remove-APITCGBaseURI -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Removes the configuration folder" {
            New-Item -Path $ExportPath -ItemType Directory -Force > $null
            Remove-APITCGModuleSettings -APITCGConfigPath $ExportPath | Out-Null
            Test-Path -Path $ExportPath | Should -BeFalse
        }

        It "Removes the module variables with -AndVariables" {
            Add-APITCGBaseURI -BaseURI 'https://api.example.org'
            Add-APITCGAPIKey -ApiKey 'key-12345'
            New-Item -Path $ExportPath -ItemType Directory -Force > $null

            Remove-APITCGModuleSettings -APITCGConfigPath $ExportPath -AndVariables | Out-Null

            Get-APITCGBaseURI -WarningAction SilentlyContinue | Should -BeNullOrEmpty
            Get-APITCGAPIKey -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        }

    }

}

Describe "Testing the module settings round trip using the Windows Data Protection API with [ $PesterTestName ]" -Tag @('moduleSettings') -Skip:(-not $IsWindowsPlatform) {

    BeforeEach {
        # The environment variables of the user must not change the result of the tests
        $Script:SavedEnvironment = @{}
        foreach ($Name in 'APITCG_BASE_URI', 'APITCG_API_KEY') {
            $Script:SavedEnvironment[$Name] = [Environment]::GetEnvironmentVariable($Name)
            [Environment]::SetEnvironmentVariable($Name, $null)
        }

        Remove-APITCGAPIKey -WarningAction SilentlyContinue
        Remove-APITCGBaseURI -WarningAction SilentlyContinue
        if (Test-Path -Path $ExportPath) { Remove-Item -Path $ExportPath -Recurse -Force }
    }

    AfterEach {
        foreach ($Name in $Script:SavedEnvironment.Keys) { [Environment]::SetEnvironmentVariable($Name, $Script:SavedEnvironment[$Name]) }
    }

    It "Encrypts & restores the API key without mocks" {
        Add-APITCGBaseURI -BaseURI 'https://api.example.org'
        Add-APITCGAPIKey -ApiKey 'dpapi-token'

        Export-APITCGModuleSettings -APITCGConfigPath $ExportPath -WarningAction SilentlyContinue
        Get-Content -Path (Join-Path -Path $ExportPath -ChildPath 'config.psd1') -Raw | Should -Not -Match 'dpapi-token'

        Remove-APITCGAPIKey
        Remove-APITCGBaseURI
        Import-APITCGModuleSettings -APITCGConfigPath $ExportPath

        Get-APITCGAPIKey -AsPlainText | Should -Be 'dpapi-token'
        Get-APITCGBaseURI | Should -Be 'https://api.example.org'
    }

}
