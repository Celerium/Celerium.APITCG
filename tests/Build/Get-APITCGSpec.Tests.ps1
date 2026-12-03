<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Get-APITCGSpec.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the build\Get-APITCGSpec.ps1 script

.DESCRIPTION
    Pester tests for the Get-APITCGSpec.ps1 script

    No online requests are made, small spec files are used with the -ReferencePath parameter. The tests run
    against a copy of the repository layout in the temp folder so the docs folder of the repository is never changed

.PARAMETER ModuleName
    The name of the local module to import

    Not used by these tests, the parameter exists because every test file receives the same data

.PARAMETER Version
    The version of the local module to import

    Not used by these tests

.PARAMETER BuildTarget
    Which version of the module to run tests against

    Not used by these tests

.LINK
    https://celerium.org

#>

#Requires -Version 5.1
#Requires -Modules @{ ModuleName='Pester'; ModuleVersion='6.0.0' }

[CmdletBinding()]
param (
    [Parameter(Mandatory = $false)]
    [string]$ModuleName = 'Celerium.APITCG',

    [Parameter(Mandatory = $false)]
    [string]$Version,

    [Parameter(Mandatory = $false)]
    [string]$BuildTarget
)

BeforeDiscovery {
    $PesterTestName = (Get-Item -Path $PSCommandPath).Name
}

BeforeAll {

    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    $BuildPath = Join-Path -Path (Get-TestRootPath) -ChildPath 'build'

    # The spec of the repository, it is only read
    $RealSpecPath       = Join-Path -Path (Join-Path -Path (Get-TestRootPath) -ChildPath 'docs') -ChildPath 'apitcg.json'
    $RealSpecHashBefore = if (Test-Path -Path $RealSpecPath) { (Get-FileHash -Path $RealSpecPath).Hash } else { $null }

    # A copy of the repository layout so that the real docs folder is never changed
    $RepoPath = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "Celerium.APITCG_GetSpecTest_$([guid]::NewGuid().ToString('N'))"
    New-Item -Path (Join-Path $RepoPath 'build'), (Join-Path $RepoPath 'docs') -ItemType Directory -Force > $null
    Copy-Item -Path (Join-Path $BuildPath 'Get-APITCGSpec.ps1'), (Join-Path $BuildPath 'Compare-APITCGSpec.ps1') -Destination (Join-Path $RepoPath 'build')

    $GetScript      = Join-Path -Path (Join-Path $RepoPath 'build') -ChildPath 'Get-APITCGSpec.ps1'
    $CompareScript  = Join-Path -Path (Join-Path $RepoPath 'build') -ChildPath 'Compare-APITCGSpec.ps1'
    $DocsPath       = Join-Path -Path $RepoPath -ChildPath 'docs'
    $DefaultSpec    = Join-Path -Path $DocsPath -ChildPath 'apitcg.json'
    $ArchiveRoot    = Join-Path -Path (Join-Path $RepoPath 'build') -ChildPath 'Archive'

    function Write-SpecFile {
        # Creates a small spec file & returns its path
        param ([string]$Name, [string]$SpecVersion = '1.0.0', [string]$Extra = '')

        $Json = '{ "openapi": "3.0.3", "info": { "title": "APITCG", "version": "' + $SpecVersion + '" }, "paths": { "/api/tcgs": { "get": { "summary": "List TCGs' + $Extra + '" } }, "/api/products/{id}": { "get": { "summary": "Get a product" }, "post": { "summary": "Create a product" } } } }'
        $Path = Join-Path -Path $RepoPath -ChildPath $Name
        [System.IO.File]::WriteAllText($Path, $Json)
        return $Path
    }

}

AfterAll {
    if ($RepoPath -and (Test-Path -Path $RepoPath)) { Remove-Item -Path $RepoPath -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe "Testing the [ Get-APITCGSpec ] script with [ $PesterTestName ]" -Tag @('build') {

    BeforeEach {
        # Every test starts without a saved spec & without an archive
        Remove-Item -Path $DefaultSpec -Force -ErrorAction SilentlyContinue
        Remove-Item -Path $ArchiveRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    Context "Default location" {

        It "Saves the spec as docs\apitcg.json" {
            $Result = & $GetScript -ReferencePath (Write-SpecFile -Name 'ref1.json')
            $Result.Status | Should -Be 'Created'
            $Result.Path | Should -Be $DefaultSpec
            $DefaultSpec | Should -Exist
        }

        It "Does not use the version of the spec in the file name" {
            $Result = & $GetScript -ReferencePath (Write-SpecFile -Name 'ref2.json' -SpecVersion '2.3.1')
            (Split-Path -Path $Result.Path -Leaf) | Should -Be 'apitcg.json'
            $Result.SpecVersion | Should -Be '2.3.1'
            @(Get-ChildItem -Path $DocsPath -File).Count | Should -Be 1
        }

        It "Returns the title & the number of endpoints (methods) of the spec" {
            $Result = & $GetScript -ReferencePath (Write-SpecFile -Name 'ref3.json')
            $Result.Title | Should -Be 'APITCG'
            $Result.Endpoints | Should -Be 3
            $Result.Source | Should -Be (Join-Path -Path $RepoPath -ChildPath 'ref3.json')
        }

        It "Saves the spec to another path with -Path & creates the folder" {
            $Target = Join-Path -Path (Join-Path -Path $RepoPath -ChildPath 'other') -ChildPath 'spec.json'
            $Result = & $GetScript -ReferencePath (Write-SpecFile -Name 'ref4.json') -Path $Target
            $Result.Path | Should -Be $Target
            $Target | Should -Exist
            $DefaultSpec | Should -Not -Exist
        }

        It "Saves the spec exactly as it was downloaded" {
            $Reference = Write-SpecFile -Name 'ref5.json' -SpecVersion '4.0.0'
            $Result = & $GetScript -ReferencePath $Reference
            (Get-FileHash -Path $Result.Path).Hash | Should -Be (Get-FileHash -Path $Reference).Hash
        }

        It "Saves the spec without a byte order mark" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'bom.json'
            [System.IO.File]::WriteAllText($Path, '{ "openapi": "3.0.3", "info": { "title": "x", "version": "1.0.0" }, "paths": { "/a": { "get": {} } } }', [System.Text.UTF8Encoding]::new($true))
            $Result = & $GetScript -ReferencePath $Path
            $Bytes = [System.IO.File]::ReadAllBytes($Result.Path)
            $Bytes[0] | Should -Be ([byte][char]'{')
        }

        It "Reads a spec with property names that only differ by case (OID & oid)" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'case.json'
            [System.IO.File]::WriteAllText($Path, '{ "openapi": "3.0.3", "info": { "title": "x", "version": "4.1.0" }, "paths": { "/a": { "get": {} } }, "components": { "schemas": { "S": { "properties": { "OID": { "type": "string" }, "oid": { "type": "string" } } } } } }')
            (& $GetScript -ReferencePath $Path).Status | Should -Be 'Created'
        }

        It "Saves the spec of the repository (docs\apitcg.json) without changing it" {
            $RealSpecPath | Should -Exist
            $Result = & $GetScript -ReferencePath $RealSpecPath
            $Result.Status | Should -Be 'Created'
            $Result.Endpoints | Should -BeGreaterThan 0
            $Result.Title | Should -Be 'APITCG'
            (Get-FileHash -Path $RealSpecPath).Hash | Should -Be $RealSpecHashBefore
        }

    }

    Context "Existing files" {

        It "Does not change a file that is identical" {
            $Reference = Write-SpecFile -Name 'ref6.json'
            & $GetScript -ReferencePath $Reference > $null
            (Get-Item -Path $DefaultSpec).LastWriteTimeUtc = [datetime]'2020-01-01'

            $Result = & $GetScript -ReferencePath $Reference

            $Result.Status | Should -Be 'Unchanged'
            $Result.ArchivePath | Should -BeNullOrEmpty
            (Get-Item -Path $DefaultSpec).LastWriteTimeUtc | Should -Be ([datetime]'2020-01-01')
            $ArchiveRoot | Should -Not -Exist
        }

        It "Ignores a trailing line break & Windows line endings" {
            $Lines = '{', '  "openapi": "3.0.3",', '  "info": { "title": "x", "version": "1.0.0" },', '  "paths": { "/a": { "get": {} } }', '}'

            $First = Join-Path -Path $RepoPath -ChildPath 'ref7-lf.json'
            [System.IO.File]::WriteAllText($First, ($Lines -join "`n"))
            & $GetScript -ReferencePath $First > $null

            $Second = Join-Path -Path $RepoPath -ChildPath 'ref7-crlf.json'
            [System.IO.File]::WriteAllText($Second, (($Lines -join "`r`n") + "`r`n"))

            (& $GetScript -ReferencePath $Second).Status | Should -Be 'Unchanged'
        }

        It "Copies a different file to the archive before it is replaced" {
            & $GetScript -ReferencePath (Write-SpecFile -Name 'ref8a.json') > $null
            $Original = (Get-FileHash -Path $DefaultSpec).Hash

            $New    = Write-SpecFile -Name 'ref8b.json' -Extra ' changed'
            $Result = & $GetScript -ReferencePath $New

            $Result.Status | Should -Be 'Replaced'
            (Get-FileHash -Path $DefaultSpec).Hash | Should -Be (Get-FileHash -Path $New).Hash
            $Result.ArchivePath | Should -Exist
            (Split-Path -Path $Result.ArchivePath -Leaf) | Should -Be 'apitcg.json'
            (Split-Path -Path (Split-Path -Path (Split-Path -Path $Result.ArchivePath -Parent) -Parent) -Leaf) | Should -Be 'Archive'
            (Get-FileHash -Path $Result.ArchivePath).Hash | Should -Be $Original
        }

        It "Does not write anything with -WhatIf" {
            & $GetScript -ReferencePath (Write-SpecFile -Name 'ref9.json') -WhatIf > $null
            $DefaultSpec | Should -Not -Exist
        }

        It "Does not replace or archive anything with -WhatIf" {
            & $GetScript -ReferencePath (Write-SpecFile -Name 'ref10a.json') > $null
            $Original = (Get-FileHash -Path $DefaultSpec).Hash

            $Result = & $GetScript -ReferencePath (Write-SpecFile -Name 'ref10b.json' -Extra ' changed') -WhatIf

            $Result.Status | Should -Be 'Replaced'
            $Result.ArchivePath | Should -BeNullOrEmpty
            (Get-FileHash -Path $DefaultSpec).Hash | Should -Be $Original
            $ArchiveRoot | Should -Not -Exist
        }

    }

    Context "Validation" {

        It "Throws when the reference file does not exist" {
            { & $GetScript -ReferencePath (Join-Path $RepoPath 'missing.json') } | Should -Throw '*not found*'
        }

        It "Throws when the file is not valid JSON" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'bad.json'
            [System.IO.File]::WriteAllText($Path, '{ "openapi": "3.0.3", ')
            { & $GetScript -ReferencePath $Path } | Should -Throw '*not valid JSON*'
        }

        It "Throws when an HTML page is returned instead of a spec" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'page.html'
            [System.IO.File]::WriteAllText($Path, '<html>not a spec</html>')
            { & $GetScript -ReferencePath $Path } | Should -Throw '*not a JSON document*'
        }

        It "Throws when the file is not an OpenAPI spec" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'notspec.json'
            [System.IO.File]::WriteAllText($Path, '{ "hello": "world" }')
            { & $GetScript -ReferencePath $Path } | Should -Throw '*not an OpenAPI spec*'
        }

        It "Throws when the spec does not have a version" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'noversion.json'
            [System.IO.File]::WriteAllText($Path, '{ "openapi": "3.0.3", "info": { "title": "x" }, "paths": { "/a": { "get": {} } } }')
            { & $GetScript -ReferencePath $Path } | Should -Throw '*info.version*'
        }

        It "Throws when the spec does not have paths" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'nopaths.json'
            [System.IO.File]::WriteAllText($Path, '{ "openapi": "3.0.3", "info": { "title": "x", "version": "1.0.0" }, "paths": {} }')
            { & $GetScript -ReferencePath $Path } | Should -Throw '*any paths*'
        }

        It "Does not save an invalid spec" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'notspec2.json'
            [System.IO.File]::WriteAllText($Path, '{ "hello": "world" }')
            { & $GetScript -ReferencePath $Path } | Should -Throw
            $DefaultSpec | Should -Not -Exist
        }

    }

    Context "Compare-APITCGSpec.ps1" {

        It "Uses docs\apitcg.json as the local spec" {
            $Reference = Write-SpecFile -Name 'ref11.json'
            & $GetScript -ReferencePath $Reference > $null

            $Result = & $CompareScript -ReferencePath $Reference

            $Result.LocalPath | Should -Be $DefaultSpec
            $Result.Identical | Should -BeTrue
        }

    }

    Context "Repository" {

        It "The spec of the repository was not changed by these tests" {
            if ($RealSpecHashBefore) { (Get-FileHash -Path $RealSpecPath).Hash | Should -Be $RealSpecHashBefore }
        }

        It "The spec of the repository has the shared parameters of the API" {
            $Spec = [System.IO.File]::ReadAllText($RealSpecPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            @($Spec.paths.PSObject.Properties).Count | Should -BeGreaterThan 0
            $Names = @($Spec.components.parameters.PSObject.Properties.Name)
            foreach ($Name in 'TcgSlug', 'Limit', 'Page', 'SortBy', 'SortOrder') { $Names | Should -Contain $Name }
        }

    }

}
