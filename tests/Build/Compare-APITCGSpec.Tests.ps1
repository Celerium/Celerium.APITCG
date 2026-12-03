<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Compare-APITCGSpec.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the build\Compare-APITCGSpec.ps1 script

.DESCRIPTION
    Pester tests for the Compare-APITCGSpec.ps1 script

    No online requests are made, small spec files are compared with the -ReferencePath parameter. The tests run
    against a copy of the repository layout in the temp folder so -UpdateLocal never changes the real spec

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

    $ScriptPath = Join-Path -Path (Join-Path -Path (Get-TestRootPath) -ChildPath 'build') -ChildPath 'Compare-APITCGSpec.ps1'

    # The spec of the repository, it is only read
    $RealSpecPath       = Join-Path -Path (Join-Path -Path (Get-TestRootPath) -ChildPath 'docs') -ChildPath 'apitcg.json'
    $RealSpecHashBefore = if (Test-Path -Path $RealSpecPath) { (Get-FileHash -Path $RealSpecPath).Hash } else { $null }

    # A copy of the repository layout so that -UpdateLocal never touches the real spec
    $RepoPath = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "Celerium.APITCG_SpecTest_$([guid]::NewGuid().ToString('N'))"
    New-Item -Path (Join-Path $RepoPath 'build'), (Join-Path $RepoPath 'docs') -ItemType Directory -Force > $null
    Copy-Item -Path $ScriptPath -Destination (Join-Path $RepoPath 'build')
    $TestScript = Join-Path -Path (Join-Path $RepoPath 'build') -ChildPath 'Compare-APITCGSpec.ps1'

    $BaseSpec = @'
{
  "openapi": "3.0.3",
  "info": { "title": "APITCG", "version": "1.0.0", "description": "Long text" },
  "servers": [ { "url": "https://api.apitcg.com" } ],
  "paths": {
    "/api/tcgs": {
      "get": { "operationId": "listTcgs", "summary": "List the games", "parameters": [ { "$ref": "#/components/parameters/Limit" }, { "name": "sortBy", "in": "query", "schema": { "type": "string" } } ], "responses": { "200": { "description": "ok" } } }
    },
    "/api/products": {
      "get": { "operationId": "listProducts", "summary": "Search products", "parameters": [ { "name": "name", "in": "query", "schema": { "type": "string" } } ], "responses": { "200": { "description": "ok" } } },
      "post": { "operationId": "createProduct", "summary": "Create a product", "responses": { "201": { "description": "created" } } }
    },
    "/api/products/{id}": {
      "get": { "operationId": "getProductById", "summary": "Get a product", "responses": { "200": { "description": "ok" } } }
    }
  },
  "components": {
    "parameters": {
      "Limit": { "name": "limit", "in": "query", "schema": { "type": "integer", "minimum": 1, "maximum": 100 } },
      "Page": { "name": "page", "in": "query", "schema": { "type": "integer", "minimum": 1 } }
    },
    "schemas": { "Product": { "type": "object", "properties": { "_id": { "type": "integer" } } } }
  }
}
'@

    $LocalPath = Join-Path -Path (Join-Path -Path $RepoPath -ChildPath 'docs') -ChildPath 'apitcg.json'
    [System.IO.File]::WriteAllText($LocalPath, $BaseSpec)

    function Write-ReferenceSpec {
        # Creates a changed copy of the base spec & returns its path
        param ([string]$Name, [scriptblock]$Change)

        $Spec = $BaseSpec | ConvertFrom-Json
        & $Change $Spec
        $Path = Join-Path -Path $RepoPath -ChildPath $Name
        [System.IO.File]::WriteAllText($Path, ($Spec | ConvertTo-Json -Depth 20))
        return $Path
    }

    function Write-TextSpec {
        # Creates a spec from a changed copy of the base spec text & returns its path
        param ([string]$Name, [string]$Old, [string]$New)

        if (-not $BaseSpec.Contains($Old)) { throw "The text [ $Old ] is not part of the base spec" }
        $Path = Join-Path -Path $RepoPath -ChildPath $Name
        [System.IO.File]::WriteAllText($Path, $BaseSpec.Replace($Old, $New))
        return $Path
    }

}

AfterAll {
    if ($RepoPath -and (Test-Path -Path $RepoPath)) { Remove-Item -Path $RepoPath -Recurse -Force -ErrorAction SilentlyContinue }
}

Describe "Testing the [ Compare-APITCGSpec ] script with [ $PesterTestName ]" -Tag @('build') {

    Context "Identical specs" {

        It "Uses docs\apitcg.json as the local spec" {
            $Copy = Join-Path -Path $RepoPath -ChildPath 'copy.json'
            Copy-Item -Path $LocalPath -Destination $Copy
            $Result = & $TestScript -ReferencePath $Copy
            $Result.LocalPath | Should -Be $LocalPath
        }

        It "Reports a copy of the spec as identical" {
            $Copy = Join-Path -Path $RepoPath -ChildPath 'copy.json'
            Copy-Item -Path $LocalPath -Destination $Copy -Force
            $Result = & $TestScript -ReferencePath $Copy
            $Result.Identical | Should -BeTrue
            $Result.LocalVersion | Should -Be '1.0.0'
            $Result.OnlineVersion | Should -Be '1.0.0'
            @($Result.AddedEndpoints).Count | Should -Be 0
            @($Result.ChangedSchemas).Count | Should -Be 0
        }

        It "Reports a spec that only has different formatting as identical" {
            $Reformatted = Write-ReferenceSpec -Name 'reformatted.json' -Change { param($S) }
            (Get-FileHash -Path $Reformatted).Hash | Should -Not -Be (Get-FileHash -Path $LocalPath).Hash
            $Result = & $TestScript -ReferencePath $Reformatted
            $Result.Identical | Should -BeTrue
        }

        It "Reports a spec that only has a different description or build number as identical" {
            $Path = Write-ReferenceSpec -Name 'build.json' -Change { param($S) $S.info.version = '1.0.0 (Build 999)'; $S.info.description = 'Other text' }
            $Result = & $TestScript -ReferencePath $Path
            $Result.Identical | Should -BeTrue
            $Result.OnlineVersion | Should -Be '1.0.0 (Build 999)'
        }

    }

    Context "Different specs" {

        It "Compares specs with property names that only differ by case (OID & oid)" {
            $Case = $BaseSpec.Replace('"_id": { "type": "integer" }', '"OID": { "type": "string" }, "oid": { "type": "string" }')
            $LocalCase = Join-Path -Path $RepoPath -ChildPath 'case-local.json'
            $OnlineCase = Join-Path -Path $RepoPath -ChildPath 'case-online.json'
            [System.IO.File]::WriteAllText($LocalCase, $Case)
            [System.IO.File]::WriteAllText($OnlineCase, $Case.Replace('"summary": "Get a product"', '"summary": "Changed"'))

            $Result = & $TestScript -LocalPath $LocalCase -ReferencePath $OnlineCase
            $Result.Identical | Should -BeFalse
            $Result.ChangedEndpoints[0].Endpoint | Should -Be 'GET /api/products/{id}'
            @($Result.ChangedSchemas).Count | Should -Be 0
        }

        It "Finds an added endpoint" {
            $Path = Write-ReferenceSpec -Name 'added.json' -Change { param($S) $S.paths | Add-Member -NotePropertyName '/api/history-prices/{productId}' -NotePropertyValue ([PSCustomObject]@{ get = [PSCustomObject]@{ summary = 'prices' } }) }
            $Result = & $TestScript -ReferencePath $Path
            $Result.Identical | Should -BeFalse
            $Result.AddedEndpoints | Should -Be @('GET /api/history-prices/{productId}')
            @($Result.RemovedEndpoints).Count | Should -Be 0
        }

        It "Finds an added HTTP method of an existing path" {
            $Path = Write-ReferenceSpec -Name 'method.json' -Change { param($S) $S.paths.'/api/tcgs' | Add-Member -NotePropertyName 'delete' -NotePropertyValue ([PSCustomObject]@{ summary = 'remove' }) }
            $Result = & $TestScript -ReferencePath $Path
            $Result.AddedEndpoints | Should -Be @('DELETE /api/tcgs')
        }

        It "Finds a removed endpoint" {
            $Path = Write-ReferenceSpec -Name 'removed.json' -Change { param($S) $S.paths.PSObject.Properties.Remove('/api/products/{id}') }
            $Result = & $TestScript -ReferencePath $Path
            $Result.RemovedEndpoints | Should -Be @('GET /api/products/{id}')
        }

        It "Finds a changed endpoint & which part changed" {
            $Path = Write-ReferenceSpec -Name 'changed.json' -Change { param($S) $S.paths.'/api/products'.get.summary = 'Changed'; $S.paths.'/api/products'.get.parameters[0].name = 'title' }
            $Result = & $TestScript -ReferencePath $Path
            @($Result.ChangedEndpoints).Count | Should -Be 1
            $Result.ChangedEndpoints[0].Endpoint | Should -Be 'GET /api/products'
            $Result.ChangedEndpoints[0].Changes | Should -Contain 'summary'
            $Result.ChangedEndpoints[0].Changes | Should -Contain 'parameters'
            $Result.ChangedEndpoints[0].Changes | Should -Not -Contain 'responses'
        }

        It "Finds a change of the case of a value" {
            $Path = Write-TextSpec -Name 'casing.json' -Old '"summary": "Get a product"' -New '"summary": "get a product"'
            $Result = & $TestScript -ReferencePath $Path
            $Result.ChangedEndpoints[0].Endpoint | Should -Be 'GET /api/products/{id}'
            $Result.ChangedEndpoints[0].Changes | Should -Contain 'summary'
        }

        It "Finds a changed schema" {
            $Path = Write-ReferenceSpec -Name 'schema.json' -Change { param($S) $S.components.schemas.Product.properties | Add-Member -NotePropertyName 'name' -NotePropertyValue ([PSCustomObject]@{ type = 'string' }) }
            $Result = & $TestScript -ReferencePath $Path
            $Result.ChangedSchemas | Should -Be @('schemas/Product')
            @($Result.ChangedEndpoints).Count | Should -Be 0
        }

        It "Finds a changed shared parameter (components.parameters)" {
            $Path = Write-TextSpec -Name 'sharedparam.json' -Old '"maximum": 100' -New '"maximum": 250'
            $Result = & $TestScript -ReferencePath $Path
            $Result.Identical | Should -BeFalse
            $Result.ChangedSchemas | Should -Be @('parameters/Limit')
            @($Result.ChangedEndpoints).Count | Should -Be 0
        }

        It "Finds an added & a removed shared parameter" {
            $Path = Write-ReferenceSpec -Name 'sharedparam2.json' -Change { param($S)
                $S.components.parameters.PSObject.Properties.Remove('Page')
                $S.components.parameters | Add-Member -NotePropertyName 'SortBy' -NotePropertyValue ([PSCustomObject]@{ name = 'sortBy'; in = 'query' })
            }
            $Result = & $TestScript -ReferencePath $Path
            $Result.AddedSchemas | Should -Be @('parameters/SortBy')
            $Result.RemovedSchemas | Should -Be @('parameters/Page')
        }

        It "Compares a spec without components" {
            $Path = Write-ReferenceSpec -Name 'nocomponents.json' -Change { param($S) $S.PSObject.Properties.Remove('components') }
            $Result = & $TestScript -ReferencePath $Path
            $Result.Identical | Should -BeFalse
            $Result.RemovedSchemas | Should -Contain 'schemas/Product'
            $Result.RemovedSchemas | Should -Contain 'parameters/Limit'
        }

        It "Finds a changed server (metadata)" {
            $Path = Write-TextSpec -Name 'server.json' -Old 'https://api.apitcg.com' -New 'https://api.example.com'
            $Result = & $TestScript -ReferencePath $Path
            $Result.Identical | Should -BeFalse
            $Result.ChangedMetadata | Should -Be @('servers')
            @($Result.ChangedEndpoints).Count | Should -Be 0
        }

        It "Finds a new version number (metadata)" {
            $Path = Write-TextSpec -Name 'version.json' -Old '"version": "1.0.0"' -New '"version": "1.1.0"'
            $Result = & $TestScript -ReferencePath $Path
            $Result.Identical | Should -BeFalse
            $Result.ChangedMetadata | Should -Be @('info')
            $Result.LocalVersion | Should -Be '1.0.0'
            $Result.OnlineVersion | Should -Be '1.1.0'
        }

        It "Throws with -FailOnDifference after the result is returned" {
            $Path = Write-ReferenceSpec -Name 'fail.json' -Change { param($S) $S.paths.PSObject.Properties.Remove('/api/products/{id}') }

            $Output = [System.Collections.Generic.List[object]]::new()
            $Thrown = $null
            try { & $TestScript -ReferencePath $Path -FailOnDifference | ForEach-Object { $Output.Add($_) } } catch { $Thrown = $_ }

            $Thrown | Should -Not -BeNullOrEmpty
            $Thrown.Exception.Message | Should -BeLike '*different*'
            $Output.Count | Should -Be 1
            $Output[0].Identical | Should -BeFalse
            $Output[0].RemovedEndpoints | Should -Be @('GET /api/products/{id}')
        }

        It "Does not throw with -FailOnDifference when the specs are identical" {
            $Copy = Join-Path -Path $RepoPath -ChildPath 'copy2.json'
            Copy-Item -Path $LocalPath -Destination $Copy
            { & $TestScript -ReferencePath $Copy -FailOnDifference } | Should -Not -Throw
        }

        It "Throws when the reference spec does not exist" {
            { & $TestScript -ReferencePath (Join-Path $RepoPath 'missing.json') } | Should -Throw '*not found*'
        }

        It "Throws when the reference is not a JSON document" {
            $Path = Join-Path -Path $RepoPath -ChildPath 'page.html'
            [System.IO.File]::WriteAllText($Path, '<html>not a spec</html>')
            { & $TestScript -ReferencePath $Path } | Should -Throw '*not a JSON document*'
        }

        It "Throws when the local spec does not exist" {
            { & $TestScript -LocalPath (Join-Path $RepoPath 'nolocal.json') -ReferencePath $LocalPath } | Should -Throw '*local spec was not found*'
        }

    }

    Context "Updating the local spec" {

        It "Does not change anything with -WhatIf" {
            $Before = (Get-FileHash -Path $LocalPath).Hash
            $Path = Write-ReferenceSpec -Name 'whatif.json' -Change { param($S) $S.paths.PSObject.Properties.Remove('/api/products/{id}') }
            $Result = & $TestScript -ReferencePath $Path -UpdateLocal -WhatIf
            $Result.Updated | Should -BeFalse
            (Get-FileHash -Path $LocalPath).Hash | Should -Be $Before
            (Join-Path (Join-Path $RepoPath 'build') 'Archive') | Should -Not -Exist
        }

        It "Does not update an identical spec" {
            $Before = (Get-FileHash -Path $LocalPath).Hash
            $Copy = Join-Path -Path $RepoPath -ChildPath 'copy3.json'
            Copy-Item -Path $LocalPath -Destination $Copy
            $Result = & $TestScript -ReferencePath $Copy -UpdateLocal
            $Result.Updated | Should -BeFalse
            (Get-FileHash -Path $LocalPath).Hash | Should -Be $Before
        }

        It "Replaces the local spec & copies the old spec to the archive" {
            $Before = (Get-FileHash -Path $LocalPath).Hash
            $Path = Write-ReferenceSpec -Name 'update.json' -Change { param($S) $S.paths.PSObject.Properties.Remove('/api/products/{id}') }

            $Result = & $TestScript -ReferencePath $Path -UpdateLocal

            $Result.Updated | Should -BeTrue
            (Get-FileHash -Path $LocalPath).Hash | Should -Be (Get-FileHash -Path $Path).Hash
            $Result.ArchivePath | Should -Exist
            (Split-Path -Path $Result.ArchivePath -Leaf) | Should -Be 'apitcg.json'
            (Get-FileHash -Path $Result.ArchivePath).Hash | Should -Be $Before
        }

        It "Does not touch the spec of the repository" {
            $RealSpecPath | Should -Exist
            (Get-Item -Path $RealSpecPath).Length | Should -BeGreaterThan 50000
            (Get-FileHash -Path $RealSpecPath).Hash | Should -Be $RealSpecHashBefore
        }

    }

    Context "Spec of the repository" {

        It "Is identical to a copy of itself" {
            $Result = & $TestScript -LocalPath $RealSpecPath -ReferencePath $RealSpecPath
            $Result.Identical | Should -BeTrue
            $Result.LocalVersion | Should -Not -BeNullOrEmpty
        }

        It "Finds a change of a shared parameter in the spec of the repository" {
            $Text = [System.IO.File]::ReadAllText($RealSpecPath, [System.Text.Encoding]::UTF8)
            $Spec = $Text | ConvertFrom-Json
            $Spec.components.parameters.Limit.schema.maximum = 250
            $Changed = Join-Path -Path $RepoPath -ChildPath 'real-changed.json'
            [System.IO.File]::WriteAllText($Changed, ($Spec | ConvertTo-Json -Depth 50))

            $Result = & $TestScript -LocalPath $RealSpecPath -ReferencePath $Changed

            $Result.Identical | Should -BeFalse
            $Result.ChangedSchemas | Should -Contain 'parameters/Limit'
        }

    }

}
