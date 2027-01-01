<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: PublicFunctions.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for every generated public function

.DESCRIPTION
    Pester tests that verify every endpoint in the endpoints.csv file has a public function
    and that each function calls the expected endpoint with the expected method

    Invoke-APITCGRequest is mocked in every test, & Invoke-WebRequest\Invoke-RestMethod are mocked
    to throw, so no real API calls are ever made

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

    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    $PesterTestName    = (Get-Item -Path $PSCommandPath).Name

    $EndpointData       = Get-TestEndpointData
    $Implemented        = $EndpointData.Implemented

}

BeforeAll {

    $TestsPath = $PSScriptRoot
    while ($TestsPath -and -not (Test-Path -Path (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1'))) { $TestsPath = Split-Path -Path $TestsPath -Parent }
    . (Join-Path -Path $TestsPath -ChildPath 'TestHelper.ps1')

    Import-TestModule -ModuleName $ModuleName -Version $Version -BuildTarget $BuildTarget

    Mock Invoke-APITCGRequest -ModuleName $ModuleName { }
    Mock Invoke-WebRequest -ModuleName $ModuleName { throw 'Unexpected un-mocked request' }
    Mock Invoke-RestMethod -ModuleName $ModuleName { throw 'Unexpected un-mocked request' }

    $ModulePath         = Get-TestModulePath -ModuleName $ModuleName -Version $Version -BuildTarget $BuildTarget
    $EndpointData       = Get-TestEndpointData

    $Spec               = Get-TestSpec

    function Get-TestQueryName {
        # Returns the API names of the query parameters of an endpoint in the spec
        param ([string]$Path, [string]$Method)

        $Operation = $Spec['paths'][$Path][$Method.ToLowerInvariant()]
        if (-not (Test-TestKey -Dictionary $Operation -Key 'parameters')) { return }

        foreach ($Parameter in @($Operation['parameters'])) {
            if (Test-TestKey -Dictionary $Parameter -Key '$ref') {
                $Name = $Parameter['$ref'] -replace '^#/components/parameters/', ''
                $Parameter = $Spec['components']['parameters'][$Name]
            }
            if ($Parameter['in'] -eq 'query') { $Parameter['name'] }
        }
    }

    function Get-TestCallParameter {
        # The parameters that call one endpoint of a function
        param ($Row, [switch]$All)

        $Command    = Get-Command -Name $Row.functionName -Module $ModuleName
        $Exclude    = @($Row.selectorName | Where-Object { $_ })
        $Parameters = Get-TestParameterSet -Command $Command -ParameterSetName $Row.parameterSet -Exclude $Exclude -All:$All

        if ($Row.selectorName) { $Parameters[$Row.selectorName] = $Row.selectorValue }
        if ($Row.switchName) { $Parameters[$Row.switchName] = [switch]$true }
        if ($Row.isWrite) { $Parameters.Confirm = $false }

        return $Parameters
    }

}

AfterAll {
    Remove-TestModule -ModuleName $ModuleName
}

Describe "Testing the [ $BuildTarget ] public functions of [ $ModuleName ] with [ $PesterTestName ]" -Tag @('public') {

    Context "[ endpoints.csv ] tracking" {

        It "Has a function for every endpoint" {
            $EndpointData.NotImplemented.Count | Should -Be 0
            $EndpointData.Implemented.Count | Should -Be 8
        }

        It "Tracks every function of the module" {
            ($EndpointData.Implemented.functionName | Select-Object -Unique | Sort-Object) -join ',' | Should -Be 'Get-APITCGHealth,Get-APITCGHistoryPrice,Get-APITCGProduct,Get-APITCGSet,Get-APITCGTcg'
        }

        It "Combines the list & the item endpoints into one function with the Index & ById parameter sets" {
            foreach ($Name in 'Get-APITCGTcg', 'Get-APITCGSet', 'Get-APITCGProduct') {
                $Rows = @($EndpointData.Implemented | Where-Object { $_.functionName -eq $Name })
                $Rows.Count | Should -Be 2
                ($Rows.parameterSet | Sort-Object) -join ',' | Should -Be 'ById,Index'
            }
        }

        It "Tracks the paged & cursor endpoint" {
            $Paged = @($EndpointData.Rows | Where-Object { $_.Notes -like '*Paged*' })
            $Paged.Count | Should -Be 1
            $Paged[0].EndpointUri | Should -Be '/api/products'
            $Paged[0].Notes | Should -BeLike '*Cursor*'
        }

        It "Exports a function for every tracked function" {
            $Exported = (Get-Module -Name $ModuleName).ExportedFunctions.Keys
            foreach ($Function in ($EndpointData.Implemented.functionName | Select-Object -Unique)) { $Exported | Should -Contain $Function }
        }

        It "Tracks every other exported function as Internal" {
            $Tracked = $EndpointData.Implemented.functionName
            $Other = (Get-Module -Name $ModuleName).ExportedFunctions.Keys | Where-Object { $_ -notin $Tracked }
            $Other.Count | Should -BeGreaterThan 10
            foreach ($Function in $Other) { $EndpointData.Internal.Function | Should -Contain $Function }
        }

        It "Does not track a function that is not exported" {
            $Exported = (Get-Module -Name $ModuleName).ExportedFunctions.Keys
            foreach ($Function in $EndpointData.Internal.Function) { $Exported | Should -Contain $Function }
        }

        It "Marks every endpoint that is not a GET endpoint as a write endpoint" {
            $Bad = $EndpointData.Implemented | Where-Object { $_.isWrite -ne ($_.httpMethod -ne 'GET') }
            $Bad | Should -BeNullOrEmpty
        }

        It "Uses Get- for GET endpoints & an approved verb other than Get- for write endpoints (POST = New, PUT & PATCH = Set, DELETE = Remove)" {
            $Approved = (Get-Verb).Verb
            $Expected = @{ GET = 'Get'; POST = 'New'; PUT = 'Set'; PATCH = 'Set'; DELETE = 'Remove' }
            $Bad = $EndpointData.Rows | Where-Object { $_.Category -ne 'Internal' -and $_.Function -and -not (
                ($_.Method -in $Expected.Keys) -and (($_.Function -split '-')[0] -eq $Expected[$_.Method]) -and (($_.Function -split '-')[0] -in $Approved)
            ) }
            $Bad | Should -BeNullOrEmpty
        }

        It "Tracks every endpoint of the spec" {
            if (-not $Spec) { Set-ItResult -Skipped -Because 'the spec was not found in the docs folder'; return }

            $Expected = foreach ($Path in @($Spec['paths'].Keys)) { foreach ($Method in @($Spec['paths'][$Path].Keys)) { if ($Method -in 'get', 'post', 'put', 'patch', 'delete', 'head') { "$($Method.ToUpper()) $Path" } } }
            $Tracked  = $EndpointData.Rows | Where-Object { $_.Category -ne 'Internal' } | ForEach-Object { "$($_.Method) $($_.EndpointUri)" }
            @($Expected | Sort-Object) | Should -Be @($Tracked | Sort-Object)
        }

        It "Uses the category folder of the function in the module" {
            foreach ($Row in $EndpointData.Rows | Where-Object { $_.Category -ne 'Internal' }) {
                Join-Path -Path (Join-Path -Path (Join-Path -Path (Get-TestRootPath) -ChildPath $ModuleName) -ChildPath 'Public') -ChildPath (Join-Path -Path $Row.Category -ChildPath "$($Row.Function).ps1") | Should -Exist
            }
        }

    }

    Context "[ <functionName> ] <httpMethod> <endpointUri> (<parameterSet>)" -ForEach $Implemented {

        It "[ <functionName> ] is exported by the module" {
            Get-Command -Name $FunctionName -Module $ModuleName -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        }

        It "[ <functionName> ] calls the endpoint with the expected request" {
            $Parameters = Get-TestCallParameter -Row $_

            & $FunctionName @Parameters > $null

            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Method -eq $HttpMethod -and $ResourceURI -match $PathPattern -and $ResourceURI -notmatch '[{}]'
            }
        }

        It "[ <functionName> ] sends every query parameter of the endpoint & nothing else" {
            $Parameters = Get-TestCallParameter -Row $_ -All

            $ExpectedNames = (@(Get-TestQueryName -Path $EndpointUri -Method $HttpMethod) | Sort-Object) -join ','

            & $FunctionName @Parameters > $null

            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { (@($UriFilter.Keys) | Sort-Object) -join ',' -eq $ExpectedNames }
        }

        It "[ <functionName> ] has a -Raw parameter" {
            (Get-Command -Name $FunctionName -Module $ModuleName).Parameters.Keys | Should -Contain 'Raw'
        }

        It "[ <functionName> ] has an -AllResults parameter when the endpoint is paged" {
            $Parameters = (Get-Command -Name $FunctionName -Module $ModuleName).Parameters
            if ($IsPaged) { $Parameters.Keys | Should -Contain 'AllResults' }
            elseif ($Parameters.ContainsKey('AllResults')) { $Parameters['AllResults'].ParameterSets.Keys | Should -Not -Contain $ParameterSet }
        }

        It "[ <functionName> ] does not send anything with -WhatIf" -Skip:(-not $IsWrite) {
            $Parameters = Get-TestCallParameter -Row $_
            $Parameters.Remove('Confirm')

            & $FunctionName @Parameters -WhatIf > $null

            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

    }

    Context "[ $ModuleName ] behavior" {

        It "Passes -AllResults, -CursorPaging, & -Raw to the request of the product list" {
            Get-APITCGProduct -Tcg 'one-piece' -AllResults -Raw > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $AllResults -eq $true -and $CursorPaging -eq $true -and $Raw -eq $true -and $ResourceURI -eq '/api/products' -and $UriFilter['tcg'] -eq 'one-piece' -and $UriFilter.Count -eq 1
            }
        }

        It "Does not request all results without -AllResults" {
            Get-APITCGProduct -Tcg 'one-piece' > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $AllResults -eq $false -and $Raw -eq $false }
        }

        It "Only has -AllResults on the product list" {
            (Get-Command -Name Get-APITCGProduct).Parameters['AllResults'].ParameterSets.Keys | Should -Be @('Index')
            (Get-Command -Name Get-APITCGTcg).Parameters.Keys | Should -Not -Contain 'AllResults'
            (Get-Command -Name Get-APITCGSet).Parameters.Keys | Should -Not -Contain 'AllResults'
            (Get-Command -Name Get-APITCGHistoryPrice).Parameters.Keys | Should -Not -Contain 'AllResults'
            (Get-Command -Name Get-APITCGHealth).Parameters.Keys | Should -Not -Contain 'AllResults'
        }

        It "Calls the health check without any parameter" {
            Get-APITCGHealth > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Method -eq 'GET' -and $ResourceURI -eq '/' -and $UriFilter.Count -eq 0 }
        }

        It "Gets the list of TCGs with the limit & sort parameters" {
            Get-APITCGTcg -Limit 5 -SortBy '_id' -SortOrder 'desc' > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $ResourceURI -eq '/api/tcgs' -and $UriFilter['limit'] -eq 5 -and $UriFilter['sortBy'] -eq '_id' -and $UriFilter['sortOrder'] -eq 'desc' -and $UriFilter.Count -eq 3
            }
        }

        It "Gets a TCG by its slug" {
            Get-APITCGTcg -Id 'pokemon' > $null
            Get-APITCGTcg 'one-piece' > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/tcgs/pokemon' -and $UriFilter.Count -eq 0 }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/tcgs/one-piece' }
        }

        It "Gets the sets of a TCG & a set by its id" {
            Get-APITCGSet -Tcg 'one-piece' -Populate 'tcg' -SortBy 'name' > $null
            Get-APITCGSet -Tcg 'one-piece' -Id 'one-piece-pillars-of-strength' > $null
            Get-APITCGSet 'one-piece' 'one-piece-pillars-of-strength' > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $ResourceURI -eq '/api/one-piece/sets' -and $UriFilter['populate'] -eq 'tcg' -and $UriFilter['sortBy'] -eq 'name' -and $UriFilter.Count -eq 2
            }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 2 -Exactly -ParameterFilter { $ResourceURI -eq '/api/one-piece/sets/one-piece-pillars-of-strength' -and $UriFilter.Count -eq 0 }
        }

        It "Escapes the path parameters" {
            Get-APITCGSet -Tcg 'a/b c' > $null
            Get-APITCGTcg -Id 'a/b c' > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/a%2Fb%20c/sets' }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/tcgs/a%2Fb%20c' }
        }

        It "Sends the product filters with the names of the API" {
            Get-APITCGProduct -Type 'card' -Tcg 'naruto-card-game' -Set 'naruto-set' -Serie 'x' -Name 'naruto' -Code 'NC-1' -NarutoStatus 'released' -IncludeSuperseded -Populate 'tcg', 'set' -Limit 50 -Page 2 -SortBy 'name' -SortOrder 'desc' -AfterId 7 > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $ResourceURI -eq '/api/products' -and $UriFilter.Count -eq 14 -and
                $UriFilter['type'] -eq 'card' -and $UriFilter['tcg'] -eq 'naruto-card-game' -and $UriFilter['set'] -eq 'naruto-set' -and $UriFilter['serie'] -eq 'x' -and
                $UriFilter['name'] -eq 'naruto' -and $UriFilter['code'] -eq 'NC-1' -and $UriFilter['narutoStatus'] -eq 'released' -and
                $UriFilter['populate'].Count -eq 2 -and $UriFilter['limit'] -eq 50 -and $UriFilter['page'] -eq 2 -and
                $UriFilter['sortBy'] -eq 'name' -and $UriFilter['sortOrder'] -eq 'desc' -and $UriFilter['afterId'] -eq 7
            }
        }

        It "Sends -IncludeSuperseded as a boolean" {
            Get-APITCGProduct -IncludeSuperseded > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $UriFilter['includeSuperseded'] -is [bool] -and $UriFilter['includeSuperseded'] -eq $true -and $UriFilter.Count -eq 1 }
        }

        It "Does not send parameters that are not used" {
            Get-APITCGProduct > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $UriFilter.Count -eq 0 }
        }

        It "Sends -UpdatedSince as a date that the request converts to UTC" {
            $Date = [datetime]::new(2026, 10, 1, 12, 30, 0, [System.DateTimeKind]::Utc)
            Get-APITCGProduct -UpdatedSince $Date > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $UriFilter['updatedSince'] -is [datetime] -and $UriFilter['updatedSince'].ToUniversalTime() -eq $Date }
            ConvertTo-APITCGQueryString -UriFilter @{ updatedSince = $Date } | Should -Be 'updatedSince=2026-10-01T12%3A30%3A00Z'
        }

        It "Gets a product by id" {
            Get-APITCGProduct -Id 9804 -Populate 'tcg' > $null
            Get-APITCGProduct 9804 > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/products/9804' -and $UriFilter['populate'] -eq 'tcg' -and $UriFilter.Count -eq 1 -and $AllResults -eq $false }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/products/9804' -and $UriFilter.Count -eq 0 }
        }

        It "Gets the price history of a product" {
            Get-APITCGHistoryPrice -ProductId 9804 -Limit 30 > $null
            Get-APITCGHistoryPrice 9804 > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/history-prices/9804' -and $UriFilter['limit'] -eq 30 -and $UriFilter.Count -eq 1 }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/history-prices/9804' -and $UriFilter.Count -eq 0 }
        }

        It "Sends the price history dates as yyyy-MM-dd" {
            Get-APITCGHistoryPrice -ProductId 1 -From ([datetime]::new(2026, 10, 1, 23, 59, 59)) -To ([datetime]::new(2026, 10, 31, 0, 0, 1, [System.DateTimeKind]::Utc)) > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $UriFilter['from'] -is [string] -and $UriFilter['from'] -ceq '2026-10-01' -and $UriFilter['to'] -is [string] -and $UriFilter['to'] -ceq '2026-10-31' -and $UriFilter.Count -eq 2
            }
        }

        It "Sends the price history dates as yyyy-MM-dd with any culture" {
            $Culture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            try { $Other = [System.Globalization.CultureInfo]::GetCultureInfo('ar-SA') }
            catch { Set-ItResult -Skipped -Because 'the culture ar-SA is not available'; return }

            try {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $Other
                Get-APITCGHistoryPrice -ProductId 1 -From ([datetime]::new(2026, 3, 4)) > $null
            }
            finally { [System.Threading.Thread]::CurrentThread.CurrentCulture = $Culture }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $UriFilter['from'] -ceq '2026-03-04' }
        }

        It "Validates the numeric ranges of the spec" {
            { Get-APITCGProduct -Limit 0 } | Should -Throw
            { Get-APITCGProduct -Limit 101 } | Should -Throw
            { Get-APITCGProduct -Page 0 } | Should -Throw
            { Get-APITCGProduct -AfterId -1 } | Should -Throw
            { Get-APITCGTcg -Limit 101 } | Should -Throw
            { Get-APITCGProduct -Limit 100 -Page 1 -AfterId 0 } | Should -Not -Throw
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Validates the enums that are part of the API" {
            { Get-APITCGProduct -Type 'bogus' } | Should -Throw
            { Get-APITCGProduct -NarutoStatus 'bogus' } | Should -Throw
            { Get-APITCGProduct -SortOrder 'sideways' } | Should -Throw
            { Get-APITCGProduct -Populate 'bogus' } | Should -Throw
            { Get-APITCGSet -Tcg 'pokemon' -Populate 'set' } | Should -Throw
            { Get-APITCGProduct -Type 'sealed' -NarutoStatus 'artwork-preview' -SortOrder 'asc' -Populate 'serie' } | Should -Not -Throw
        }

        It "Does not validate the TCG slug so that new games keep working" {
            foreach ($Name in 'Get-APITCGProduct', 'Get-APITCGSet') {
                $Attributes = (Get-Command -Name $Name).Parameters['Tcg'].Attributes
                $Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | Should -BeNullOrEmpty
                $Attributes | Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] } | Should -Not -BeNullOrEmpty
            }
            Get-APITCGProduct -Tcg 'a-game-that-does-not-exist-yet' > $null
            Get-APITCGSet -Tcg 'a-game-that-does-not-exist-yet' > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $UriFilter['tcg'] -eq 'a-game-that-does-not-exist-yet' }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/a-game-that-does-not-exist-yet/sets' }
        }

        It "Suggests the TCG slugs of the spec with tab completion" {
            if (-not $Spec) { Set-ItResult -Skipped -Because 'the spec was not found in the docs folder'; return }

            $Slugs = @($Spec['components']['parameters']['TcgSlug']['schema']['enum'])
            $Slugs.Count | Should -BeGreaterThan 15

            foreach ($Command in 'Get-APITCGProduct', 'Get-APITCGSet') {
                $Attribute  = (Get-Command -Name $Command).Parameters['Tcg'].Attributes | Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] }
                $Suggested  = @(& $Attribute.ScriptBlock $Command 'Tcg' '' $null @{} | ForEach-Object { $_.CompletionText })
                ($Suggested | Sort-Object) -join ',' | Should -Be (($Slugs | Sort-Object) -join ',')
            }

            $Attribute = (Get-Command -Name Get-APITCGProduct).Parameters['Tcg'].Attributes | Where-Object { $_ -is [System.Management.Automation.ArgumentCompleterAttribute] }
            @(& $Attribute.ScriptBlock 'Get-APITCGProduct' 'Tcg' 'one-' $null @{} | ForEach-Object { $_.CompletionText }) | Should -Be @('one-piece')
            @(& $Attribute.ScriptBlock 'Get-APITCGProduct' 'Tcg' "'poke" $null @{} | ForEach-Object { $_.CompletionText }) | Should -Be @('pokemon')
        }

        It "Accepts a product by its _id property from the pipeline" {
            [PSCustomObject]@{ _id = 9804; name = 'Charizard' } | Get-APITCGProduct > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/products/9804' -and $UriFilter.Count -eq 0 }
        }

        It "Accepts the products by their _id property from the pipeline" {
            @([PSCustomObject]@{ _id = 1 }, [PSCustomObject]@{ _id = 2 }) | Get-APITCGProduct > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/products/1' }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/products/2' }
        }

        It "Accepts a product by its _id property for the price history" {
            [PSCustomObject]@{ _id = 9804; name = 'Charizard' } | Get-APITCGHistoryPrice -Limit 10 > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/history-prices/9804' -and $UriFilter['limit'] -eq 10 }
        }

        It "Pipes the products into the price history" {
            Mock Invoke-APITCGRequest -ModuleName $ModuleName -ParameterFilter { $ResourceURI -eq '/api/products' } { [PSCustomObject]@{ _id = 11; name = 'a' }; [PSCustomObject]@{ _id = 22; name = 'b' } }

            # Collected first, Pester 6.3+ calls the real command when a mock is called while its own body is still
            # running, which is the case when the output of one mocked request is streamed into the next one
            $Products = Get-APITCGProduct -Tcg 'pokemon' -Name 'charizard'
            $Products | Get-APITCGHistoryPrice -Limit 30 > $null

            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/history-prices/11' -and $UriFilter['limit'] -eq 30 }
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/history-prices/22' -and $UriFilter['limit'] -eq 30 }
        }

        It "Has the _id alias on the id parameters" {
            (Get-Command -Name Get-APITCGProduct).Parameters['Id'].Aliases | Should -Contain '_id'
            (Get-Command -Name Get-APITCGTcg).Parameters['Id'].Aliases | Should -Contain '_id'
            (Get-Command -Name Get-APITCGSet).Parameters['Id'].Aliases | Should -Contain '_id'
            (Get-Command -Name Get-APITCGHistoryPrice).Parameters['ProductId'].Aliases | Should -Contain '_id'
        }

        It "Accepts a TCG by its _id property from the pipeline" {
            [PSCustomObject]@{ _id = 'pokemon'; name = 'Pokemon' } | Get-APITCGTcg > $null
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $ResourceURI -eq '/api/tcgs/pokemon' }
        }

        It "Does not allow the parameters of different endpoints to be mixed" {
            { Get-APITCGProduct -Id 1 -Name 'abc' } | Should -Throw
            { Get-APITCGTcg -Id 'pokemon' -Limit 1 } | Should -Throw
            { Get-APITCGSet -Tcg 'pokemon' -Id 'abc' -SortBy 'name' } | Should -Throw
            Should -Invoke Invoke-APITCGRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Uses the Index parameter set by default" {
            foreach ($Name in 'Get-APITCGTcg', 'Get-APITCGProduct', 'Get-APITCGSet') {
                (Get-Command -Name $Name).DefaultParameterSet | Should -Be 'Index'
            }
        }

        It "Saves the request parameters in the debug variable of the function" {
            Get-APITCGProduct -Name 'luffy' > $null
            $Debug = Get-Variable -Name Get_APITCGProduct_Parameters -Scope Global -ValueOnly
            $Debug.Method | Should -Be 'GET'
            $Debug.ResourceURI | Should -Be '/api/products'
            $Debug.UriFilter['name'] | Should -Be 'luffy'
        }

    }

    Context "[ $ModuleName ] write function wiring" {

        BeforeAll {
            $WriteNames     = @($EndpointData.Implemented | Where-Object { $_.isWrite } | ForEach-Object { $_.functionName } | Select-Object -Unique)
            $ReadNames      = @($EndpointData.Implemented | Where-Object { -not $_.isWrite } | ForEach-Object { $_.functionName } | Select-Object -Unique)
        }

        It "Every write function (none exist while the API is read-only) asks for confirmation (SupportsShouldProcess & ConfirmImpact High)" {
            $Bad = foreach ($Name in $WriteNames) {
                $Binding = (Get-Command -Name $Name -Module $ModuleName).ScriptBlock.Attributes | Where-Object { $_ -is [System.Management.Automation.CmdletBindingAttribute] }
                if (-not $Binding.SupportsShouldProcess -or $Binding.ConfirmImpact -ne 'High') { $Name }
            }
            $Bad | Should -BeNullOrEmpty
        }

        It "Every write function uses ShouldProcess before it sends a request" {
            $Bad = foreach ($Name in $WriteNames) {
                $Definition = (Get-Command -Name $Name -Module $ModuleName).Definition
                $Should = $Definition.IndexOf('$PSCmdlet.ShouldProcess(')
                $Send   = $Definition.IndexOf('Invoke-APITCGRequest @InvokeParams')
                if ($Should -lt 0 -or $Send -lt $Should) { $Name }
            }
            $Bad | Should -BeNullOrEmpty
        }

        It "Every read function only sends GET requests" {
            $ReadNames.Count | Should -Be 5
            $Bad = foreach ($Name in $ReadNames) {
                $Definition = (Get-Command -Name $Name -Module $ModuleName).Definition
                if ($Definition -notmatch "Method\s*=\s*'GET'" -or $Definition -match "ShouldProcess") { $Name }
            }
            $Bad | Should -BeNullOrEmpty
        }

        It "Every alias points to an exported function" {
            $Aliases = (Get-Module -Name $ModuleName).ExportedAliases
            foreach ($Name in $Aliases.Keys) { (Get-Module -Name $ModuleName).ExportedFunctions.Keys | Should -Contain $Aliases[$Name].ReferencedCommand.Name }
        }

    }

}

Describe "Testing that nothing in the repository sends a write request automatically with [ $PesterTestName ]" -Tag @('public', 'writeSafety') {

    BeforeAll {

        $WriteFunctions = @($EndpointData.Implemented | Where-Object { $_.isWrite } | ForEach-Object { $_.functionName } | Select-Object -Unique)

        $RootPath       = Get-TestRootPath
        $ExamplesPath   = Join-Path -Path $RootPath -ChildPath 'examples'
        $Examples       = @(Get-ChildItem -Path $ExamplesPath -Filter '*.ps1' -File -Recurse -ErrorAction SilentlyContinue)
        $Scripts        = $Examples + @(Get-ChildItem -Path (Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'tests') -ChildPath 'Live') -Filter '*.ps1' -File)

        $ModuleFiles = @(Get-ChildItem -Path $ModulePath -Include '*.ps1', '*.psm1' -Recurse)

    }

    It "The example scripts & the live tests do not call a write function" {
        $Scripts.Count | Should -BeGreaterThan 0
        $Calls = foreach ($Script in $Scripts) {
            $Ast = [System.Management.Automation.Language.Parser]::ParseFile($Script.FullName, [ref]$null, [ref]$null)
            $Ast.FindAll({ param($Node) $Node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ -in $WriteFunctions } | ForEach-Object { "$($Script.Name): $_" }
        }
        $Calls | Should -BeNullOrEmpty
    }

    It "Only the request & test functions call the web cmdlets" {
        $Callers = foreach ($File in $ModuleFiles) {
            $Ast = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$null)
            $Calls = $Ast.FindAll({ param($Node) $Node -is [System.Management.Automation.Language.CommandAst] -and $Node.GetCommandName() -in 'Invoke-WebRequest', 'Invoke-RestMethod', 'Invoke-Expression', 'iex' }, $true)
            if ($Calls) { $File.Name }
        }

        if ($BuildTarget -eq 'built') { $Callers | Should -Be "$ModuleName.psm1" }
        else { $Callers | Sort-Object | Should -Be @('Invoke-APITCGRequest.ps1', 'Test-APITCGAPIKey.ps1') }
    }

    It "The only function that sends a request that is not a GET request is Invoke-APITCGRequest" {
        $Hits = foreach ($File in $ModuleFiles) {
            $Ast = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$null)
            $Hashtables = $Ast.FindAll({ param($Node) $Node -is [System.Management.Automation.Language.HashtableAst] }, $true)
            foreach ($Hashtable in $Hashtables) {
                foreach ($Pair in $Hashtable.KeyValuePairs) {
                    if ($Pair.Item1.Extent.Text.Trim('"', "'") -eq 'Method') {
                        $Value = $Pair.Item2.Extent.Text.Trim().Trim('"', "'")
                        if ($Value -notin 'GET', 'POST', 'PUT', 'PATCH', 'DELETE', '$Method') { "$($File.Name)=$Value" }
                    }
                }
            }
        }
        $Hits | Should -BeNullOrEmpty
    }

    It "The API key is only sent in the x-api-key header of the API requests" {
        $Senders = foreach ($File in $ModuleFiles) {
            if ((Get-Content -Path $File.FullName -Raw) -match "'x-api-key'\s*\]?\s*=") { $File.Name }
        }

        if ($BuildTarget -eq 'built') { $Senders | Should -Be "$ModuleName.psm1" }
        else { $Senders | Sort-Object | Should -Be @('Invoke-APITCGRequest.ps1', 'Test-APITCGAPIKey.ps1') }
    }

}
