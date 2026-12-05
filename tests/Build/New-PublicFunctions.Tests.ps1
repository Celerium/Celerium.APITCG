<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: New-PublicFunctions.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the build\New-PublicFunctions.ps1 script

.DESCRIPTION
    Pester tests that run the public function generator against a fixture OpenAPI spec that has
    GET, POST, PUT, PATCH, & DELETE endpoints, to prove the verb mapping of the generator:

        GET = Get, POST = New, PUT & PATCH = Set, DELETE = Remove

    The generator runs in a PowerShell 7 process (it requires PowerShell 7+) & always writes to a temporary
    copy of the module (-RootPath), the real module, manifest, & endpoints.csv are never changed. No API
    calls are made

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

BeforeDiscovery {

    $PesterTestName = (Get-Item -Path $PSCommandPath).Name

    # The generator requires PowerShell 7+, Windows PowerShell runs it in a PowerShell 7 process when there is one
    $Pwsh = if ($PSVersionTable.PSVersion.Major -ge 7) { (Get-Process -Id $PID).Path } else { (Get-Command -Name pwsh -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
    $PwshAvailable = [bool]$Pwsh

}

BeforeAll {

    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    $RootPath       = Get-TestRootPath
    $Generator      = Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'build') -ChildPath 'New-PublicFunctions.ps1'
    $SourceModule   = Join-Path -Path $RootPath -ChildPath $ModuleName

    $Pwsh = if ($PSVersionTable.PSVersion.Major -ge 7) { (Get-Process -Id $PID).Path } else { (Get-Command -Name pwsh -ErrorAction SilentlyContinue | Select-Object -First 1).Source }

    $TempBase = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "Celerium.APITCG_Generator_$([guid]::NewGuid().ToString('N'))"
    New-Item -Path $TempBase -ItemType Directory -Force > $null

    $FixtureSpec = @'
{
  "openapi": "3.0.3",
  "info": { "title": "Fixture", "version": "9.9.9" },
  "servers": [ { "url": "https://api.example.org" } ],
  "paths": {
    "/": {
      "get": { "tags": ["Health"], "summary": "Health check", "operationId": "health", "responses": { "200": { "description": "ok" } } }
    },
    "/api/widgets": {
      "get": {
        "tags": ["Widgets"],
        "summary": "List widgets",
        "description": "Returns the **widgets**.\n\n```\nGET /api/widgets?limit=1\n```\n\nSee [the docs](#description/widgets).",
        "operationId": "listWidgets",
        "parameters": [
          { "$ref": "#/components/parameters/Limit" },
          { "$ref": "#/components/parameters/Page" },
          { "name": "afterId", "in": "query", "schema": { "type": "integer", "minimum": 0 }, "description": "Cursor" },
          { "name": "name", "in": "query", "schema": { "type": "string" }, "description": "Widget name" },
          { "name": "color", "in": "query", "schema": { "type": "string", "enum": ["red", "blue"] }, "description": "Widget color" },
          { "name": "updatedSince", "in": "query", "schema": { "type": "string", "format": "date-time" }, "description": "Changed since" },
          { "name": "from", "in": "query", "schema": { "type": "string", "format": "date" }, "description": "From day" },
          { "name": "includeOld", "in": "query", "schema": { "type": "boolean", "default": false }, "description": "Include old widgets" }
        ],
        "responses": { "200": { "description": "ok" } }
      },
      "post": {
        "tags": ["Widgets"],
        "summary": "Create a widget",
        "operationId": "createWidget",
        "requestBody": {
          "required": true,
          "content": { "application/json": { "schema": { "type": "object", "required": ["name"], "properties": {
            "name": { "type": "string", "description": "Widget name" },
            "color": { "type": "string", "enum": ["red", "blue"] },
            "count": { "type": "integer" },
            "shiny": { "type": "boolean" }
          } } } }
        },
        "responses": { "201": { "description": "created" } }
      }
    },
    "/api/widgets/{id}": {
      "get": {
        "tags": ["Widgets"],
        "summary": "Get a widget",
        "operationId": "getWidget",
        "parameters": [ { "name": "id", "in": "path", "required": true, "schema": { "type": "integer" }, "description": "Widget id" } ],
        "responses": { "200": { "description": "ok" } }
      },
      "put": {
        "tags": ["Widgets"],
        "summary": "Replace a widget",
        "operationId": "replaceWidget",
        "parameters": [ { "name": "id", "in": "path", "required": true, "schema": { "type": "integer" }, "description": "Widget id" } ],
        "requestBody": { "required": true, "content": { "application/json": { "schema": { "type": "object", "properties": { "name": { "type": "string" } } } } } },
        "responses": { "200": { "description": "ok" } }
      },
      "patch": {
        "tags": ["Widgets"],
        "summary": "Change a widget",
        "operationId": "changeWidget",
        "parameters": [ { "name": "id", "in": "path", "required": true, "schema": { "type": "integer" }, "description": "Widget id" } ],
        "requestBody": { "required": true, "content": { "application/json": { "schema": { "type": "object", "properties": { "color": { "type": "string" } } } } } },
        "responses": { "200": { "description": "ok" } }
      },
      "delete": {
        "tags": ["Widgets"],
        "summary": "Delete a widget",
        "operationId": "deleteWidget",
        "parameters": [ { "name": "id", "in": "path", "required": true, "schema": { "type": "integer" }, "description": "Widget id" } ],
        "responses": { "204": { "description": "deleted" } }
      }
    },
    "/api/widgets/bulk": {
      "post": {
        "tags": ["Widgets"],
        "summary": "Create many widgets",
        "operationId": "createWidgets",
        "requestBody": { "required": true, "content": { "application/json": { "schema": { "type": "array", "items": { "type": "object", "properties": { "name": { "type": "string" } } } } } } },
        "responses": { "201": { "description": "created" } }
      }
    }
  },
  "components": {
    "parameters": {
      "Limit": { "name": "limit", "in": "query", "description": "Maximum number of results (1-100).", "schema": { "type": "integer", "default": 25, "minimum": 1, "maximum": 100 } },
      "Page": { "name": "page", "in": "query", "description": "Results page.", "schema": { "type": "integer", "default": 1, "minimum": 1 } }
    }
  }
}
'@

    function New-GeneratorRoot {
        # A temporary copy of the module (manifest & private functions), the docs folder with the fixture spec, & the build folder
        param ([string]$Name)

        $Root = Join-Path -Path $TempBase -ChildPath $Name
        New-Item -Path (Join-Path -Path $Root -ChildPath $ModuleName), (Join-Path -Path $Root -ChildPath 'docs'), (Join-Path -Path $Root -ChildPath 'build') -ItemType Directory -Force > $null
        Copy-Item -Path (Join-Path -Path $SourceModule -ChildPath "$ModuleName.psd1") -Destination (Join-Path -Path $Root -ChildPath $ModuleName)
        Copy-Item -Path (Join-Path -Path $SourceModule -ChildPath "$ModuleName.psm1") -Destination (Join-Path -Path $Root -ChildPath $ModuleName)
        Copy-Item -Path (Join-Path -Path $SourceModule -ChildPath 'Private') -Destination (Join-Path -Path $Root -ChildPath $ModuleName) -Recurse
        [System.IO.File]::WriteAllText((Join-Path -Path (Join-Path -Path $Root -ChildPath 'docs') -ChildPath 'fixture.json'), $FixtureSpec, [System.Text.UTF8Encoding]::new($false))
        return $Root
    }

    function Invoke-Generator {
        param ([string]$Root, [string]$JsonSpec, [switch]$WhatIf)

        if (-not $JsonSpec) { $JsonSpec = Join-Path -Path (Join-Path -Path $Root -ChildPath 'docs') -ChildPath 'fixture.json' }
        $Arguments = @('-NoProfile', '-File', $Generator, '-RootPath', $Root, '-JsonSpec', $JsonSpec)
        if ($WhatIf) { $Arguments += '-WhatIf' }

        # Windows PowerShell 5.1 turns each stderr line of a native command into an error record, with the 'Stop' preference
        # that GitHub Actions sets the first line throws, so the preference is 'Continue' here & stderr is read as text
        # PowerShell 7 writes its errors with ANSI escape codes, they are removed because the NUnit report cannot hold them
        $ErrorActionPreference = 'Continue'
        $Output = & $Pwsh @Arguments 2>&1 | ForEach-Object { "$_" -replace '\x1B\[[0-9;?]*[ -/]*[@-~]', '' }
        [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = ($Output -join "`n") }
    }

    function Get-TreeHash {
        # The hash of every file except the archive, relative to the root
        param ([string]$Root)
        Get-ChildItem -Path $Root -Recurse -File | Where-Object { $_.FullName -notlike '*build*Archive*' -and $_.Name -ne 'fixture.json' } | Sort-Object FullName | ForEach-Object {
            "$($_.FullName.Substring($Root.Length)) $((Get-FileHash -Path $_.FullName -Algorithm SHA256).Hash)"
        }
    }

    # The generated files that every test uses
    $GenRoot    = New-GeneratorRoot -Name 'main'
    $StaleFile  = Join-Path -Path (Join-Path -Path (Join-Path -Path $GenRoot -ChildPath $ModuleName) -ChildPath 'Public') -ChildPath 'Old\Get-APITCGOld.ps1'
    New-Item -Path (Split-Path -Path $StaleFile -Parent) -ItemType Directory -Force > $null
    Set-Content -Path $StaleFile -Value 'function Get-APITCGOld { }'

    $Run1       = Invoke-Generator -Root $GenRoot
    $Hash1      = @(Get-TreeHash -Root $GenRoot)
    $Run2       = Invoke-Generator -Root $GenRoot
    $Hash2      = @(Get-TreeHash -Root $GenRoot)

    $PublicPath = Join-Path -Path (Join-Path -Path $GenRoot -ChildPath $ModuleName) -ChildPath 'Public'
    $GenManifest = Join-Path -Path (Join-Path -Path $GenRoot -ChildPath $ModuleName) -ChildPath "$ModuleName.psd1"
    $Csv        = @(Import-Csv -Path (Join-Path -Path (Join-Path -Path $GenRoot -ChildPath 'docs') -ChildPath 'endpoints.csv'))
    $Generated  = @(Get-ChildItem -Path $PublicPath -Filter '*.ps1' -Recurse -File)

}

AfterAll {
    if ($TempBase -and (Test-Path -Path $TempBase)) { Remove-Item -Path $TempBase -Recurse -Force -ErrorAction SilentlyContinue }
    if (Get-Module -Name $ModuleName) { Remove-Module -Name $ModuleName -Force }
}

Describe "Testing the public function generator with [ $PesterTestName ]" -Tag @('build', 'generator') -Skip:(-not $PwshAvailable) {

    Context "[ New-PublicFunctions.ps1 ] script" {

        It "Runs without an error" {
            $Run1.ExitCode | Should -Be 0 -Because $Run1.Output
            $Run1.Output | Should -Match 'Generated \[ 7 \] functions \(\[ 5 \] write, \[ 1 \] combined\) across \[ 2 \] categories, tracked \[ 8 \] endpoints'
        }

        It "Never changes the real module, manifest, or endpoints.csv" {
            $RealPublic = Join-Path -Path $SourceModule -ChildPath 'Public'
            Get-ChildItem -Path $RealPublic -Recurse -File | Where-Object { $_.Name -like '*Widgets*' } | Should -BeNullOrEmpty
            (Get-Content -Path (Join-Path -Path $SourceModule -ChildPath "$ModuleName.psd1") -Raw) | Should -Not -Match 'Widgets'
            (Get-Content -Path (Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'docs') -ChildPath 'endpoints.csv') -Raw) | Should -Not -Match 'Widgets'
        }

        It "Generates one file per function in a folder for the category of the tag" {
            ($Generated | ForEach-Object { "$($_.Directory.Name)/$($_.Name)" } | Sort-Object) -join ',' | Should -Be (@(
                'Health/Get-APITCGHealth.ps1', 'Widgets/Get-APITCGWidgets.ps1', 'Widgets/New-APITCGWidgets.ps1', 'Widgets/New-APITCGWidgetsBulk.ps1',
                'Widgets/Remove-APITCGWidgetsById.ps1', 'Widgets/Set-APITCGWidgetsByIdPatch.ps1', 'Widgets/Set-APITCGWidgetsByIdPut.ps1'
            ) -join ',')
        }

        It "Warns about an endpoint that is not in the function name map" {
            $Run1.Output | Should -Match 'is not in the function name map'
        }

        It "Generates files that are valid in this edition of PowerShell" {
            foreach ($File in $Generated) {
                $Errors = $null
                [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$Errors) > $null
                $Errors | Should -BeNullOrEmpty -Because $File.Name
            }
        }

        It "Generates one function with the name of the file in every file" {
            foreach ($File in $Generated) {
                $Ast = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$null)
                $Functions = @($Ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] })
                $Functions.Count | Should -Be 1
                $Functions[0].Name | Should -Be $File.BaseName
            }
        }

        It "Writes LF line endings without a byte order mark" {
            foreach ($File in $Generated) {
                $Bytes = [System.IO.File]::ReadAllBytes($File.FullName)
                $Bytes[0] | Should -Not -Be 0xEF
                [System.Text.Encoding]::UTF8.GetString($Bytes) | Should -Not -Match "`r"
            }
        }

    }

    Context "[ New-PublicFunctions.ps1 ] verb mapping" {

        It "Maps the method [ <Method> ] of every endpoint to the verb [ <Verb> ]" -ForEach @(
            @{ Method = 'GET';      Verb = 'Get' }
            @{ Method = 'POST';     Verb = 'New' }
            @{ Method = 'PUT';      Verb = 'Set' }
            @{ Method = 'PATCH';    Verb = 'Set' }
            @{ Method = 'DELETE';   Verb = 'Remove' }
        ) {
            $Rows = @($Csv | Where-Object { $_.Category -ne 'Internal' -and $_.Method -eq $Method })
            $Rows.Count | Should -BeGreaterThan 0
            foreach ($Row in $Rows) { ($Row.Function -split '-')[0] | Should -Be $Verb -Because "$($Row.Method) $($Row.EndpointUri) = $($Row.Function)" }
        }

        It "Names the functions of the fixture endpoints" {
            $Names = @{}
            foreach ($Row in $Csv | Where-Object { $_.Category -ne 'Internal' }) { $Names["$($Row.Method) $($Row.EndpointUri)"] = $Row.Function }

            $Names['GET /']                     | Should -Be 'Get-APITCGHealth'
            $Names['GET /api/widgets']          | Should -Be 'Get-APITCGWidgets'
            $Names['GET /api/widgets/{id}']     | Should -Be 'Get-APITCGWidgets'
            $Names['POST /api/widgets']         | Should -Be 'New-APITCGWidgets'
            $Names['POST /api/widgets/bulk']    | Should -Be 'New-APITCGWidgetsBulk'
            $Names['PUT /api/widgets/{id}']     | Should -Be 'Set-APITCGWidgetsByIdPut'
            $Names['PATCH /api/widgets/{id}']   | Should -Be 'Set-APITCGWidgetsByIdPatch'
            $Names['DELETE /api/widgets/{id}']  | Should -Be 'Remove-APITCGWidgetsById'
        }

        It "Uses the method of the endpoint in every generated function" -ForEach @(
            @{ Function = 'New-APITCGWidgets';              Method = 'POST' }
            @{ Function = 'New-APITCGWidgetsBulk';          Method = 'POST' }
            @{ Function = 'Set-APITCGWidgetsByIdPut';       Method = 'PUT' }
            @{ Function = 'Set-APITCGWidgetsByIdPatch';     Method = 'PATCH' }
            @{ Function = 'Remove-APITCGWidgetsById';       Method = 'DELETE' }
            @{ Function = 'Get-APITCGWidgets';              Method = 'GET' }
            @{ Function = 'Get-APITCGHealth';               Method = 'GET' }
        ) {
            $File = $Generated | Where-Object { $_.BaseName -eq $Function }
            (Get-Content -Path $File.FullName -Raw) | Should -Match "Method\s+=\s+'$Method'"
        }

        It "Generates write functions with -WhatIf & -Confirm (ConfirmImpact High) & read functions without" {
            foreach ($File in $Generated) {
                $Content = Get-Content -Path $File.FullName -Raw
                if ($File.BaseName -like 'Get-*') { $Content | Should -Not -Match 'SupportsShouldProcess' }
                else { $Content | Should -Match "SupportsShouldProcess = \`$true, ConfirmImpact = 'High'" }
            }
        }

        It "Tracks the write endpoints with the Write note" {
            foreach ($Row in $Csv | Where-Object { $_.Category -ne 'Internal' }) {
                if ($Row.Method -eq 'GET') { $Row.Notes | Should -Not -Match 'Write' }
                else { $Row.Notes | Should -Match 'Write' }
            }
        }

    }

    Context "[ New-PublicFunctions.ps1 ] generated parameters" {

        It "Generates the parameters from the spec" {
            $Content = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'Get-APITCGWidgets.ps1') -Raw

            # Shared parameters ($ref) are resolved, integers are [int] (ids [long]), booleans are switches, dates are [datetime]
            $Content | Should -Match '\[ValidateRange\(1, 100\)\]\s+\[int\]\$Limit'
            $Content | Should -Match '\[ValidateRange\(1, \[int\]::MaxValue\)\]\s+\[int\]\$Page'
            $Content | Should -Match '\[ValidateRange\(0, \[long\]::MaxValue\)\]\s+\[long\]\$AfterId'
            $Content | Should -Match "\[ValidateSet\('red', 'blue'\)\]\s+\[string\]\`$Color"
            $Content | Should -Match '\[datetime\]\$UpdatedSince'
            $Content | Should -Match '\[datetime\]\$From'
            $Content | Should -Match '\[switch\]\$IncludeOld'
            $Content | Should -Match '\[long\]\$Id'
        }

        It "Sends a date (format date) as yyyy-MM-dd" {
            $Content = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'Get-APITCGWidgets.ps1') -Raw
            $Content | Should -Match "\`$UriParameters\['from'\] = \`$From\.ToString\('yyyy-MM-dd'"
            $Content | Should -Not -Match "UriParameters\['updatedSince'\]"
        }

        It "Combines an endpoint & its item endpoint into one function with an Index like parameter set" {
            $Content = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'Get-APITCGWidgets.ps1') -Raw
            $Content | Should -Match "DefaultParameterSetName = 'List'"
            $Content | Should -Match "ParameterSetName = 'ById'"
        }

        It "Only generates -AllResults for paged endpoints & uses a cursor for an afterId parameter" {
            $Widgets = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'Get-APITCGWidgets.ps1') -Raw
            $Widgets | Should -Match '\[switch\]\$AllResults'
            $Widgets | Should -Match 'CursorPaging\s+=\s+\$true'
            foreach ($File in $Generated | Where-Object { $_.BaseName -ne 'Get-APITCGWidgets' }) { (Get-Content -Path $File.FullName -Raw) | Should -Not -Match 'AllResults' }
        }

        It "Generates the properties of a flat request body as parameters & a -Data parameter" {
            $Content = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'New-APITCGWidgets.ps1') -Raw
            $Content | Should -Match "\[Parameter\(Mandatory = \`$true, ParameterSetName = 'Parameters'\)\]\s+\[ValidateNotNullOrEmpty\(\)\]\s+\[string\]\`$Name"
            $Content | Should -Match '\[switch\]\$Shiny'
            $Content | Should -Match "ParameterSetName = 'Data'"
        }

        It "Generates only a -Data parameter for a body that is not an object" {
            $Content = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'New-APITCGWidgetsBulk.ps1') -Raw
            $Content | Should -Match '\[object\]\$Data'
            $Content | Should -Not -Match '\$Name'
        }

        It "Converts the markdown of the spec to plain text help" {
            $Content = Get-Content -Path (Join-Path -Path (Join-Path -Path $PublicPath -ChildPath 'Widgets') -ChildPath 'Get-APITCGWidgets.ps1') -Raw
            $Content | Should -Match 'Returns the widgets\.'
            $Content | Should -Not -Match '\*\*'
            $Content | Should -Not -Match '```'
            $Content | Should -Not -Match '\[the docs\]'
            $Content | Should -Match '(?m)^\s+GET /api/widgets\?limit=1$'
        }

        It "Generates help with a link, a note, & an example for every function" {
            foreach ($File in $Generated) {
                $Content = Get-Content -Path $File.FullName -Raw
                $Content | Should -Match "\.LINK\s+https://celerium.github.io/Celerium.APITCG/site/(Health|Widgets)/$($File.BaseName)\.html"
                $Content | Should -Match '\.NOTES\s+Endpoint : '
                $Content | Should -Match '\.EXAMPLE'
            }
        }

    }

    Context "[ New-PublicFunctions.ps1 ] manifest & endpoints.csv" {

        It "Lists every file of the module in NestedModules" {
            $Manifest = Import-PowerShellDataFile -Path $GenManifest
            $Manifest.NestedModules | Should -Contain 'Public/Widgets/New-APITCGWidgets.ps1'
            $Manifest.NestedModules | Should -Contain 'Public/Health/Get-APITCGHealth.ps1'
            $Manifest.NestedModules | Should -Contain 'Private/ApiCalls/Invoke-APITCGRequest.ps1'
            $Manifest.NestedModules | Should -Not -Contain 'Public/Old/Get-APITCGOld.ps1'
            $Manifest.NestedModules.Count | Should -Be (@(Get-ChildItem -Path (Join-Path -Path $GenRoot -ChildPath $ModuleName) -Filter '*.ps1' -Recurse -File).Count)
        }

        It "Exports every public & private function without a wildcard" {
            $Manifest = Import-PowerShellDataFile -Path $GenManifest
            $Manifest.FunctionsToExport | Should -Not -Contain '*'
            foreach ($Name in 'New-APITCGWidgets', 'Set-APITCGWidgetsByIdPut', 'Set-APITCGWidgetsByIdPatch', 'Remove-APITCGWidgetsById', 'Get-APITCGWidgets', 'Get-APITCGHealth', 'Invoke-APITCGRequest', 'Add-APITCGAPIKey') {
                $Manifest.FunctionsToExport | Should -Contain $Name
            }
            $Manifest.FunctionsToExport | Should -Not -Contain 'Get-APITCGOld'
            ($Manifest.FunctionsToExport | Sort-Object -Unique).Count | Should -Be $Manifest.FunctionsToExport.Count
        }

        It "Keeps the aliases & the other manifest data" {
            $Manifest = Import-PowerShellDataFile -Path $GenManifest
            $Manifest.AliasesToExport | Should -Be @('Set-APITCGAPIKey', 'Set-APITCGBaseURI')
            $Manifest.GUID | Should -Be (Import-PowerShellDataFile -Path (Join-Path -Path $SourceModule -ChildPath "$ModuleName.psd1")).GUID
            $Manifest.ModuleVersion | Should -Be (Import-PowerShellDataFile -Path (Join-Path -Path $SourceModule -ChildPath "$ModuleName.psd1")).ModuleVersion
            { Test-ModuleManifest -Path $GenManifest -ErrorAction Stop } | Should -Not -Throw
        }

        It "Writes an endpoints.csv with an Internal row for every private function & a row for every endpoint" {
            ($Csv[0].PSObject.Properties.Name) -join ',' | Should -Be 'Category,EndpointUri,Method,Function,Example,Complete,Notes'
            @($Csv | Where-Object { $_.Category -ne 'Internal' }).Count | Should -Be 8
            @($Csv | Where-Object { $_.Category -eq 'Internal' }).Count | Should -Be (@(Get-ChildItem -Path (Join-Path -Path $SourceModule -ChildPath 'Private') -Filter '*.ps1' -Recurse -File | Where-Object { $_.Name -notlike 'Initialize-*' }).Count)
        }

        It "Tracks the parameter sets, paging, & cursor of the endpoints" {
            ($Csv | Where-Object { $_.Method -eq 'GET' -and $_.EndpointUri -eq '/api/widgets' }).Notes | Should -Be 'Parameter set List; Paged; Cursor'
            ($Csv | Where-Object { $_.Method -eq 'GET' -and $_.EndpointUri -eq '/api/widgets/{id}' }).Notes | Should -Be 'Parameter set ById'
            ($Csv | Where-Object { $_.Method -eq 'POST' -and $_.EndpointUri -eq '/api/widgets' }).Notes | Should -Be 'Write'
        }

    }

    Context "[ New-PublicFunctions.ps1 ] repeatable & safe" {

        It "Produces the same files when it runs twice" {
            $Run2.ExitCode | Should -Be 0 -Because $Run2.Output
            $Hash1.Count | Should -BeGreaterThan 10
            ($Hash2 -join "`n") | Should -Be ($Hash1 -join "`n")
        }

        It "Moves a file that is no longer generated to the archive instead of deleting it" {
            Test-Path -Path $StaleFile | Should -BeFalse
            Test-Path -Path (Split-Path -Path $StaleFile -Parent) | Should -BeFalse
            $Archived = @(Get-ChildItem -Path (Join-Path -Path (Join-Path -Path $GenRoot -ChildPath 'build') -ChildPath 'Archive') -Filter 'Get-APITCGOld.ps1' -Recurse -File)
            $Archived.Count | Should -Be 1
            (Get-Content -Path $Archived[0].FullName -Raw) | Should -Match 'function Get-APITCGOld'
            $Archived[0].FullName | Should -Match 'Public.Old'
        }

        It "Does not write anything with -WhatIf" {
            $Root = New-GeneratorRoot -Name 'whatif'
            $Before = @(Get-TreeHash -Root $Root)
            $Run = Invoke-Generator -Root $Root -WhatIf
            $Run.ExitCode | Should -Be 0 -Because $Run.Output
            Test-Path -Path (Join-Path -Path (Join-Path -Path $Root -ChildPath $ModuleName) -ChildPath 'Public') | Should -BeFalse
            Test-Path -Path (Join-Path -Path (Join-Path -Path $Root -ChildPath 'docs') -ChildPath 'endpoints.csv') | Should -BeFalse
            (@(Get-TreeHash -Root $Root) -join "`n") | Should -Be ($Before -join "`n")
        }

        It "Fails when the spec does not exist" {
            $Root = New-GeneratorRoot -Name 'nospec'
            $Run = Invoke-Generator -Root $Root -JsonSpec (Join-Path -Path $Root -ChildPath 'missing.json')
            $Run.ExitCode | Should -Not -Be 0
            $Run.Output | Should -Match 'was not found'
        }

    }

    Context "[ New-PublicFunctions.ps1 ] generated module" {

        BeforeAll {

            # The generated functions are loaded with the private functions of the module, Invoke-APITCGRequest is mocked
            if (Get-Module -Name $ModuleName) { Remove-Module -Name $ModuleName -Force }

            $Saved = @{}
            foreach ($Name in 'APITCG_BASE_URI', 'APITCG_API_KEY') {
                $Saved[$Name] = [Environment]::GetEnvironmentVariable($Name)
                [Environment]::SetEnvironmentVariable($Name, $null)
            }
            try     { Import-Module -Name $GenManifest -Force -ErrorAction Stop *> $null }
            finally { foreach ($Name in $Saved.Keys) { [Environment]::SetEnvironmentVariable($Name, $Saved[$Name]) } }

            Mock Invoke-APITCGRequest -ModuleName $ModuleName { }
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw 'Unexpected un-mocked request' }

        }

        AfterAll {
            if (Get-Module -Name $ModuleName) { Remove-Module -Name $ModuleName -Force }
        }

        It "Imports the module with the generated functions" {
            $Module = Get-Module -Name $ModuleName
            $Module.Path | Should -Be (Join-Path -Path (Join-Path -Path $GenRoot -ChildPath $ModuleName) -ChildPath "$ModuleName.psm1")
            foreach ($Name in 'New-APITCGWidgets', 'New-APITCGWidgetsBulk', 'Set-APITCGWidgetsByIdPut', 'Set-APITCGWidgetsByIdPatch', 'Remove-APITCGWidgetsById', 'Get-APITCGWidgets', 'Get-APITCGHealth') {
                $Module.ExportedFunctions.Keys | Should -Contain $Name
            }
        }

        It "Sends a POST request with the body parameters (New-)" {
            New-APITCGWidgets -Name 'Widget' -Color 'red' -Count 3 -Shiny -Confirm:$false > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'POST' -and $ResourceURI -eq '/api/widgets' -and $Data['name'] -eq 'Widget' -and $Data['color'] -eq 'red' -and $Data['count'] -eq 3 -and $Data['shiny'] -is [bool] -and $Data['shiny'] -eq $true -and $UriFilter.Count -eq 0
            }
        }

        It "Sends a POST request with the whole body (New-)" {
            New-APITCGWidgetsBulk -Data @(@{ name = 'a' }, @{ name = 'b' }) -Confirm:$false > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Method -eq 'POST' -and $ResourceURI -eq '/api/widgets/bulk' -and @($Data).Count -eq 2 }
        }

        It "Sends a PUT request (Set-)" {
            Set-APITCGWidgetsByIdPut -Id 5 -Name 'Widget' -Confirm:$false > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Method -eq 'PUT' -and $ResourceURI -eq '/api/widgets/5' -and $Data['name'] -eq 'Widget' }
        }

        It "Sends a PATCH request (Set-)" {
            Set-APITCGWidgetsByIdPatch -Id 5 -Color 'blue' -Confirm:$false > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Method -eq 'PATCH' -and $ResourceURI -eq '/api/widgets/5' -and $Data['color'] -eq 'blue' }
        }

        It "Sends a DELETE request without a body (Remove-)" {
            Remove-APITCGWidgetsById -Id 5 -Confirm:$false > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Method -eq 'DELETE' -and $ResourceURI -eq '/api/widgets/5' -and $null -eq $Data }
        }

        It "Sends a GET request with the date as yyyy-MM-dd & a cursor for -AllResults (Get-)" {
            Get-APITCGWidgets -From ([datetime]::new(2026, 10, 1, 23, 0, 0)) -Limit 5 -AllResults > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Method -eq 'GET' -and $ResourceURI -eq '/api/widgets' -and $UriFilter['from'] -ceq '2026-10-01' -and $UriFilter['limit'] -eq 5 -and $AllResults -eq $true -and $CursorPaging -eq $true
            }
        }

        It "Gets a widget by id" {
            Get-APITCGWidgets -Id 7 > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Method -eq 'GET' -and $ResourceURI -eq '/api/widgets/7' }
        }

        It "Does not send a write request with -WhatIf" {
            New-APITCGWidgets -Name 'Widget' -WhatIf > $null
            New-APITCGWidgetsBulk -Data @(@{ name = 'a' }) -WhatIf > $null
            Set-APITCGWidgetsByIdPut -Id 5 -Name 'Widget' -WhatIf > $null
            Set-APITCGWidgetsByIdPatch -Id 5 -Color 'blue' -WhatIf > $null
            Remove-APITCGWidgetsById -Id 5 -WhatIf > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Asks for confirmation before a write request is sent" {
            foreach ($Name in 'New-APITCGWidgets', 'New-APITCGWidgetsBulk', 'Set-APITCGWidgetsByIdPut', 'Set-APITCGWidgetsByIdPatch', 'Remove-APITCGWidgetsById') {
                $Binding = (Get-Command -Name $Name).ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
                $Binding.SupportsShouldProcess | Should -BeTrue
                $Binding.ConfirmImpact | Should -Be 'High'
            }
        }

        It "Validates the enum & range of the generated parameters" {
            { Get-APITCGWidgets -Color 'green' } | Should -Throw
            { Get-APITCGWidgets -Limit 101 } | Should -Throw
            { New-APITCGWidgets -Name 'Widget' -Color 'green' -Confirm:$false } | Should -Throw
        }

    }

}
