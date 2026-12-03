<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: Invoke-APITCGRequest.Tests.ps1
    Type: PowerShell

.SYNOPSIS
    Pester tests for the Invoke-APITCGRequest function

.DESCRIPTION
    Pester tests for the Invoke-APITCGRequest function

    No real API calls are made, Invoke-WebRequest is mocked in every test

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
    if ($PSEdition -eq 'Desktop') { Add-Type -AssemblyName System.Net.Http }

    # A fake key that is only used in these tests
    $Script:FakeKey = 'unit-test-key-0123456789'

    Add-APITCGBaseURI -BaseUri 'https://api.example.org'
    Add-APITCGAPIKey -ApiKey $Script:FakeKey

    function New-FakeResponse {
        param (
            [string]$Content,
            [string]$ContentType = 'application/json; charset=utf-8',
            [hashtable]$ExtraHeaders = @{}
        )
        $Bytes   = [System.Text.Encoding]::UTF8.GetBytes($Content)
        $Headers = @{ 'Content-Type' = $ContentType }
        foreach ($Key in $ExtraHeaders.Keys) { $Headers[$Key] = $ExtraHeaders[$Key] }
        [PSCustomObject]@{
            StatusCode          = 200
            Headers             = $Headers
            RawContentStream    = [System.IO.MemoryStream]::new($Bytes)
        }
    }

    function New-WrappedContent {
        # Creates the content of a list response { success, data, total }
        param ([object[]]$Items, $Total = $null)
        $Body = [ordered]@{ success = $true; data = @($Items); total = $Total }
        $Body | ConvertTo-Json -Depth 5 -Compress
    }

    function New-FakeError {
        # Creates the error of a failed request, the way PowerShell 7 does (the body is in the error details)
        param ([int]$StatusCode, [string]$Body = '', [hashtable]$Headers = @{})
        $Ex = [FakeHttpException]::new("Response status code does not indicate success: $StatusCode")
        $Ex.Response = [PSCustomObject]@{ StatusCode = $StatusCode; Headers = $Headers }
        $Record = [System.Management.Automation.ErrorRecord]::new($Ex, "Http$StatusCode", 'InvalidOperation', $null)
        if ($Body) { $Record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new($Body) }
        return $Record
    }

    function ConvertFrom-Body {
        param ($Body)
        if ($Body -is [byte[]]) { return [System.Text.Encoding]::UTF8.GetString($Body) }
        return "$Body"
    }

    Mock Start-Sleep -ModuleName $ModuleName {}

    # Safety net so that a test without its own mock can never make a real request
    Mock Invoke-WebRequest -ModuleName $ModuleName { throw 'Unexpected un-mocked request' }
    Mock Invoke-RestMethod -ModuleName $ModuleName { throw 'Unexpected un-mocked request' }
}

AfterAll {
    Remove-TestModule -ModuleName $ModuleName
}

BeforeDiscovery {
    $PesterTestName = (Get-Item -Path $PSCommandPath).Name
    $CommandName = $PesterTestName -replace '.Tests.ps1',''
}

Describe "Testing [ $CommandName ] function with [ $PesterTestName ]" -Tag @('apiCalls') {

    BeforeEach {
        Remove-Variable -Name APITCGModuleRateLimit -Scope Global -Force -ErrorAction SilentlyContinue
        Remove-Variable -Name Invoke_APITCGRequest_Parameters -Scope Global -Force -ErrorAction SilentlyContinue
    }

    Context "[ $CommandName ] authentication & request" {

        BeforeEach {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":[{"_id":"pokemon"}],"total":1}' }
        }

        It "Sends the API key in the x-api-key header & asks for json" {
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null

            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Headers['x-api-key'] -eq $Script:FakeKey -and $Headers['Accept'] -eq 'application/json' -and "$Uri" -eq 'https://api.example.org/api/tcgs' -and $Method -eq 'GET'
            }
        }

        It "Does not send an Authorization header" {
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { -not $Headers.ContainsKey('Authorization') }
        }

        It "Sends the user agent of the module" {
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $UserAgent -like 'Celerium.APITCG/*' }
        }

        It "Redacts the API key in the debug variable" {
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null

            $Debug = Get-Variable -Name Invoke_APITCGRequest_Parameters -Scope Global -ValueOnly
            $Debug.Headers['x-api-key'] | Should -Be '*******'
            ($Debug | ConvertTo-Json -Depth 5) | Should -Not -Match ([regex]::Escape($Script:FakeKey))
            $Debug.Uri | Should -Be 'https://api.example.org/api/tcgs'
        }

        It "Does not let the caller overwrite the x-api-key header" {
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' -Headers @{ 'X-API-KEY' = 'someone-elses-key'; 'X-Custom' = 'yes' } > $null

            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Headers['x-api-key'] -eq $Script:FakeKey -and $Headers['X-Custom'] -eq 'yes'
            }
        }

        It "Sends the query string" {
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ tcg = 'one-piece'; name = 'monkey d luffy'; includeSuperseded = $true; populate = 'tcg', 'set' } > $null

            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Uri.AbsoluteUri -eq 'https://api.example.org/api/products?includeSuperseded=true&name=monkey%20d%20luffy&populate=tcg,set&tcg=one-piece'
            }
        }

        It "Adds a missing leading slash to the resource uri" {
            Invoke-APITCGRequest -ResourceURI 'api/tcgs' > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/tcgs' }
        }

        It "Does not change the UriFilter of the caller" {
            $Filter = @{ tcg = 'one-piece' }
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter $Filter -AllResults > $null
            $Filter.Keys.Count | Should -Be 1
        }

        It "Throws when no API key is set" {
            Remove-APITCGAPIKey
            try {
                { Invoke-APITCGRequest -ResourceURI '/api/tcgs' } | Should -Throw '*Add-APITCGAPIKey*'
                Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 0 -Exactly
            }
            finally { Add-APITCGAPIKey -ApiKey $Script:FakeKey }
        }

        It "Throws when no base uri is set" {
            Remove-APITCGBaseURI
            try {
                { Invoke-APITCGRequest -ResourceURI '/api/tcgs' } | Should -Throw '*Add-APITCGBaseURI*'
            }
            finally { Add-APITCGBaseURI -BaseUri 'https://api.example.org' }
        }

        It "Does not need an API key for the health check" {
            Remove-APITCGAPIKey
            try {
                Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"message":"API is up","version":"1.0.0"}' }
                $Result = Invoke-APITCGRequest -ResourceURI '/'
                $Result.message | Should -Be 'API is up'
                Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/' -and -not $Headers.ContainsKey('x-api-key') }
            }
            finally { Add-APITCGAPIKey -ApiKey $Script:FakeKey }
        }

    }

    Context "[ $CommandName ] responses" {

        It "Returns only the data of a wrapped response" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":[{"_id":"a"},{"_id":"b"}],"total":2,"fallback":false}' }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products')
            $Result.Count | Should -Be 2
            $Result[0]._id | Should -Be 'a'
        }

        It "Returns a single object of a wrapped response" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":{"_id":"pokemon","name":"Pokemon"}}' }
            $Result = Invoke-APITCGRequest -ResourceURI '/api/tcgs/pokemon'
            $Result._id | Should -Be 'pokemon'
            $Result.PSObject.Properties.Name | Should -Not -Contain 'success'
        }

        It "Returns the full response with -Raw" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":[{"_id":"a"}],"total":41,"fallback":true}' }
            $Result = Invoke-APITCGRequest -ResourceURI '/api/products' -Raw
            $Result.success | Should -BeTrue
            $Result.total | Should -Be 41
            $Result.fallback | Should -BeTrue
            @($Result.data).Count | Should -Be 1
        }

        It "Returns nothing for an empty list & an empty data array with -Raw" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":[],"total":0}' }
            @(Invoke-APITCGRequest -ResourceURI '/api/products').Count | Should -Be 0
            $Raw = Invoke-APITCGRequest -ResourceURI '/api/products' -Raw
            @($Raw.data).Count | Should -Be 0
            $Raw.total | Should -Be 0
        }

        It "Returns a plain array response (price history) as is" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '[{"date":"2026-10-02","price":1.5},{"date":"2026-10-01","price":1.4}]' }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/history-prices/9804')
            $Result.Count | Should -Be 2
            $Result[0].date | Should -Be '2026-10-02'
            (Invoke-APITCGRequest -ResourceURI '/api/history-prices/9804' -Raw).Count | Should -Be 2
        }

        It "Returns an empty plain array response as an empty array" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '[]' }
            @(Invoke-APITCGRequest -ResourceURI '/api/history-prices/1').Count | Should -Be 0
        }

        It "Returns a plain array with a single item" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '[{"date":"2026-10-01"}]' }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/history-prices/1')
            $Result.Count | Should -Be 1
            $Result[0].date | Should -Be '2026-10-01'
        }

        It "Returns an object that is not wrapped (health check) as is" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"message":"API is up","version":"1.0.0"}' }
            $Result = Invoke-APITCGRequest -ResourceURI '/'
            $Result.message | Should -Be 'API is up'
            $Result.version | Should -Be '1.0.0'
        }

        It "Decodes the response as UTF-8 when the content type has no charset" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                New-FakeResponse -Content ('{"success":true,"data":[{"name":"Pok' + [char]0x00E9 + 'mon Fl' + [char]0x00FC + 'gel ' + [char]0x65E5 + [char]0x672C + '"}]}') -ContentType 'application/json'
            }
            $Result = Invoke-APITCGRequest -ResourceURI '/api/products'
            $Result.name | Should -Be ('Pok' + [char]0x00E9 + 'mon Fl' + [char]0x00FC + 'gel ' + [char]0x65E5 + [char]0x672C)
        }

        It "Reads objects with property names that only differ by case" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":[{"_id":7,"attributes":{"Number":"1","number":"2"}}],"total":1}' }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products')
            $Result.Count | Should -Be 1
            $Result[0]['_id'] | Should -Be 7
            $Result[0]['attributes']['Number'] | Should -Be '1'
            $Result[0]['attributes']['number'] | Should -Be '2'
        }

        It "Pages a response with property names that only differ by case" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                if ($Uri -match 'afterId=0') { New-FakeResponse -Content '{"success":true,"data":[{"_id":1,"attributes":{"A":"1","a":"2"}},{"_id":2}],"total":null}' }
                else { New-FakeResponse -Content '{"success":true,"data":[],"total":null}' }
            }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults -CursorPaging)
            $Result.Count | Should -Be 2
            $Result[1]['_id'] | Should -Be 2
        }

    }

    Context "[ $CommandName ] page paging with -AllResults" {

        It "Starts at page 1 with a limit of 100 & stops when a page is not full" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                New-FakeResponse -Content (New-WrappedContent -Items (1..40 | ForEach-Object { @{ _id = $_ } }) -Total 40)
            }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ tcg = 'one-piece' } -AllResults)
            $Result.Count | Should -Be 40
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?limit=100&page=1&tcg=one-piece' }
        }

        It "Follows the pages until the page is not full" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Page = [int]([regex]::Match("$Uri", 'page=(\d+)').Groups[1].Value)
                $Items = switch ($Page) {
                    1 { @(@{ _id = 1 }, @{ _id = 2 }) }
                    2 { @(@{ _id = 3 }, @{ _id = 4 }) }
                    3 { @(@{ _id = 5 }) }
                    default { @() }
                }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total 99)
            }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults)
            ($Result._id) -join ',' | Should -Be '1,2,3,4,5'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 3 -Exactly
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?limit=2&page=3' }
        }

        It "Stops when the total number of items was collected" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Page = [int]([regex]::Match("$Uri", 'page=(\d+)').Groups[1].Value)
                $Items = switch ($Page) {
                    1 { @(@{ _id = 1 }, @{ _id = 2 }) }
                    2 { @(@{ _id = 3 }, @{ _id = 4 }) }
                    default { @(@{ _id = 99 }, @{ _id = 100 }) }
                }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total 4)
            }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults)
            ($Result._id) -join ',' | Should -Be '1,2,3,4'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 2 -Exactly
        }

        It "Stops on an empty page" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Page = [int]([regex]::Match("$Uri", 'page=(\d+)').Groups[1].Value)
                $Items = if ($Page -eq 1) { @(@{ _id = 1 }, @{ _id = 2 }) } else { @() }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total $null)
            }
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults)
            $Result.Count | Should -Be 2
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 2 -Exactly
        }

        It "Starts at the page of the UriFilter" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content (New-WrappedContent -Items @(@{ _id = 1 }) -Total 1) }
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ page = 3; limit = 5 } -AllResults > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?limit=5&page=3' }
        }

        It "Returns a raw response with all items & the total with -Raw" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Page = [int]([regex]::Match("$Uri", 'page=(\d+)').Groups[1].Value)
                $Items = if ($Page -eq 1) { @(@{ _id = 1 }, @{ _id = 2 }) } else { @(@{ _id = 3 }) }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total 3)
            }
            $Result = Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults -Raw
            $Result.success | Should -BeTrue
            $Result.total | Should -Be 3
            @($Result.data).Count | Should -Be 3
        }

        It "Uses the number of items as the total with -Raw when the API does not return a total" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content (New-WrappedContent -Items @(@{ _id = 1 }) -Total $null) }
            $Result = Invoke-APITCGRequest -ResourceURI '/api/products' -AllResults -Raw
            $Result.total | Should -Be 1
        }

        It "Returns nothing for an empty result with -AllResults" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content (New-WrappedContent -Items @() -Total 0) }
            @(Invoke-APITCGRequest -ResourceURI '/api/products' -AllResults).Count | Should -Be 0
        }

        It "Does not page a plain array response" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '[{"date":"2026-10-01"}]' }
            @(Invoke-APITCGRequest -ResourceURI '/api/history-prices/1' -AllResults).Count | Should -Be 1
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Ignores -AllResults for write requests" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":{"_id":1}}' }
            Invoke-APITCGRequest -Method POST -ResourceURI '/api/products' -Data @{ a = 1 } -AllResults > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products' }
        }

    }

    Context "[ $CommandName ] cursor paging with -AllResults -CursorPaging" {

        BeforeEach {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $After = [int]([regex]::Match("$Uri", 'afterId=(\d+)').Groups[1].Value)
                $Items = switch ($After) {
                    0       { @(@{ _id = 10 }, @{ _id = 20 }) }
                    20      { @(@{ _id = 30 }, @{ _id = 40 }) }
                    40      { @(@{ _id = 50 }) }
                    default { @() }
                }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total $null)
            }
        }

        It "Advances afterId with the _id of the last item & forces sorting by _id" {
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ tcg = 'pokemon'; limit = 2 } -AllResults -CursorPaging)

            ($Result._id) -join ',' | Should -Be '10,20,30,40,50'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 3 -Exactly
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?afterId=0&limit=2&sortBy=_id&sortOrder=asc&tcg=pokemon' }
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?afterId=20&limit=2&sortBy=_id&sortOrder=asc&tcg=pokemon' }
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?afterId=40&limit=2&sortBy=_id&sortOrder=asc&tcg=pokemon' }
        }

        It "Starts at the afterId of the UriFilter" {
            $Result = @(Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ afterId = 20; limit = 2 } -AllResults -CursorPaging)
            ($Result._id) -join ',' | Should -Be '30,40,50'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -like '*afterId=20&*' }
        }

        It "Uses a limit of 100 by default" {
            Invoke-APITCGRequest -ResourceURI '/api/products' -AllResults -CursorPaging > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?afterId=0&limit=100&sortBy=_id&sortOrder=asc' }
        }

        It "Accepts sortBy _id & sortOrder asc" {
            { Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ sortBy = '_id'; sortOrder = 'asc'; limit = 2 } -AllResults -CursorPaging } | Should -Not -Throw
        }

        It "Throws when sortBy is not _id" {
            { Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ sortBy = 'name' } -AllResults -CursorPaging } | Should -Throw '*sortBy*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Throws when sortOrder is not asc" {
            { Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ sortOrder = 'desc' } -AllResults -CursorPaging } | Should -Throw '*sortOrder*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Uses page paging when the UriFilter has a page" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content (New-WrappedContent -Items @(@{ _id = 1 }) -Total $null) }
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ page = 2; limit = 2; sortBy = 'name' } -AllResults -CursorPaging > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -like '*page=2*' -and "$Uri" -notlike '*afterId*' -and "$Uri" -like '*sortBy=name*' }
        }

        It "Does not use a cursor without -AllResults" {
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -CursorPaging > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { "$Uri" -eq 'https://api.example.org/api/products?limit=2' }
        }

        It "Throws when an item does not have an _id" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content (New-WrappedContent -Items @(@{ name = 'a' }, @{ name = 'b' }) -Total $null) }
            { Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults -CursorPaging } | Should -Throw '*_id*'
        }

    }

    Context "[ $CommandName ] rate limit" {

        It "Saves the rate limit headers of a response" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                New-FakeResponse -Content '{"success":true,"data":[],"total":0}' -ExtraHeaders @{ 'RateLimit' = 'limit=300, remaining=292, reset=28'; 'RateLimit-Policy' = '300;w=60' }
            }
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null

            $RateLimit = Get-APITCGRateLimit
            $RateLimit.Limit | Should -Be 300
            $RateLimit.Remaining | Should -Be 292
            $RateLimit.ResetSeconds | Should -Be 28
            $RateLimit.Policy | Should -Be '300;w=60'
            $RateLimit.ResetAt | Should -BeGreaterThan ([datetime]::UtcNow)
            $RateLimit.RetrievedAt | Should -BeLessOrEqual ([datetime]::UtcNow)
        }

        It "Saves the rate limit headers of a PowerShell 7+ response (string arrays)" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Headers = [System.Collections.Generic.Dictionary[string, string[]]]::new()
                $Headers['Content-Type']        = [string[]]@('application/json')
                $Headers['RateLimit']           = [string[]]@('limit=300, remaining=10, reset=5')
                $Headers['RateLimit-Policy']    = [string[]]@('300;w=60')
                [PSCustomObject]@{ StatusCode = 200; Headers = $Headers; RawContentStream = [System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes('{"success":true,"data":[],"total":0}')) }
            }
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null
            (Get-APITCGRateLimit).Remaining | Should -Be 10
            (Get-APITCGRateLimit).Policy | Should -Be '300;w=60'
        }

        It "Saves the rate limit headers of a Windows PowerShell response (WebHeaderCollection)" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Headers = [System.Net.WebHeaderCollection]::new()
                $Headers.Add('Content-Type', 'application/json')
                $Headers.Add('RateLimit', 'limit=300, remaining=11, reset=6')
                [PSCustomObject]@{ StatusCode = 200; Headers = $Headers; RawContentStream = [System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes('{"success":true,"data":[],"total":0}')) }
            }
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null
            (Get-APITCGRateLimit).Remaining | Should -Be 11
        }

        It "Keeps the last rate limit when a response does not have the headers" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":[],"total":0}' }
            Set-Variable -Name APITCGModuleRateLimit -Value ([PSCustomObject]@{ Limit = 300; Remaining = 5 }) -Scope Global -Force
            Invoke-APITCGRequest -ResourceURI '/api/tcgs' > $null
            (Get-APITCGRateLimit).Remaining | Should -Be 5
        }

        It "Saves the rate limit headers of a failed request" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                throw (New-FakeError -StatusCode 404 -Body '{"error":"Product not found"}' -Headers @{ 'RateLimit' = 'limit=300, remaining=250, reset=40' })
            }
            { Invoke-APITCGRequest -ResourceURI '/api/products/1' -WarningAction SilentlyContinue } | Should -Throw
            (Get-APITCGRateLimit).Remaining | Should -Be 250
        }

        It "Waits for the next window before requesting a page when the rate limit is used up" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Page = [int]([regex]::Match("$Uri", 'page=(\d+)').Groups[1].Value)
                $Items = if ($Page -eq 1) { @(@{ _id = 1 }, @{ _id = 2 }) } else { @(@{ _id = 3 }) }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total 3) -ExtraHeaders @{ 'RateLimit' = 'limit=300, remaining=1, reset=9' }
            }
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults > $null
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Seconds -eq 9 }
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 2 -Exactly
        }

        It "Does not wait while requests are left in the window" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Page = [int]([regex]::Match("$Uri", 'page=(\d+)').Groups[1].Value)
                $Items = if ($Page -eq 1) { @(@{ _id = 1 }, @{ _id = 2 }) } else { @(@{ _id = 3 }) }
                New-FakeResponse -Content (New-WrappedContent -Items $Items -Total 3) -ExtraHeaders @{ 'RateLimit' = 'limit=300, remaining=200, reset=9' }
            }
            Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults > $null
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 0 -Exactly
        }

    }

    Context "[ $CommandName ] errors" {

        It "Explains a [ 401 ] error with the API error & how to set the key" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 401 -Body '{"error":"Invalid API key."}') }
            { Invoke-APITCGRequest -ResourceURI '/api/tcgs' -WarningAction SilentlyContinue } | Should -Throw '*401*Unauthorized*Add-APITCGAPIKey*Invalid API key.*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Explains a [ 404 ] error" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 404 -Body '{"error":"Product not found"}') }
            { Invoke-APITCGRequest -ResourceURI '/api/products/1' -WarningAction SilentlyContinue } | Should -Throw '*404*Not found*Product not found*/api/products/1*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Uses the API error of a [ 400 ] error" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 400 -Body '{"success":false,"error":"Invalid narutoStatus"}') }
            { Invoke-APITCGRequest -ResourceURI '/api/products' -WarningAction SilentlyContinue } | Should -Throw '*400*Invalid narutoStatus*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Uses the message of the exception when the error response has no body" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 500) }
            { Invoke-APITCGRequest -ResourceURI '/api/products' -WarningAction SilentlyContinue } | Should -Throw '*500*status code*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Reads the error from the response stream (Windows PowerShell)" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Ex = [FakeHttpException]::new('The remote server returned an error: (400) Bad Request.')
                $Response = [PSCustomObject]@{ StatusCode = 400; Headers = @{} }
                $Response | Add-Member -MemberType ScriptMethod -Name GetResponseStream -Value { [System.IO.MemoryStream]::new([System.Text.Encoding]::UTF8.GetBytes('{"error":"Invalid sortOrder"}')) }
                $Ex.Response = $Response
                throw $Ex
            }
            { Invoke-APITCGRequest -ResourceURI '/api/products' -WarningAction SilentlyContinue } | Should -Throw '*400*Invalid sortOrder*'
        }

        It "Retries a [ <_> ] response & then succeeds" -ForEach 502, 503, 504 {
            $Script:Attempt = 0
            $Script:Status  = $_
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Script:Attempt++
                if ($Script:Attempt -lt 2) { throw (New-FakeError -StatusCode $Script:Status -Body '{"error":"unavailable"}') }
                New-FakeResponse -Content '{"success":true,"data":{"_id":"pokemon"}}'
            }

            (Invoke-APITCGRequest -ResourceURI '/api/tcgs/pokemon' -WarningAction SilentlyContinue)._id | Should -Be 'pokemon'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 2 -Exactly
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly
        }

        It "Retries a network error (no response) & then succeeds" {
            $Script:Attempt = 0
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Script:Attempt++
                if ($Script:Attempt -lt 3) { throw [System.Net.Http.HttpRequestException]::new('An error occurred while sending the request.') }
                New-FakeResponse -Content '{"success":true,"data":{"_id":"pokemon"}}'
            }

            (Invoke-APITCGRequest -ResourceURI '/api/tcgs/pokemon' -WarningAction SilentlyContinue)._id | Should -Be 'pokemon'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 3 -Exactly
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 2 -Exactly
        }

        It "Stops after 3 attempts" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 503 -Body '{"error":"unavailable"}') }
            { Invoke-APITCGRequest -ResourceURI '/api/tcgs' -WarningAction SilentlyContinue } | Should -Throw '*Maximum retry attempts*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 3 -Exactly
        }

        It "Uses an exponential backoff with jitter for a server error" {
            Mock Get-Random -ModuleName $ModuleName { 3 }
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 503) }
            { Invoke-APITCGRequest -ResourceURI '/api/tcgs' -WarningAction SilentlyContinue } | Should -Throw
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Seconds -eq 5 }
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Seconds -eq 7 }
        }

    }

    Context "[ $CommandName ] 429 errors" {

        It "Waits for the Retry-After header & tries again" {
            $Script:Attempt = 0
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Script:Attempt++
                if ($Script:Attempt -lt 2) { throw (New-FakeError -StatusCode 429 -Body '{"error":"Too many requests, slow down."}' -Headers @{ 'Retry-After' = '7' }) }
                New-FakeResponse -Content '{"success":true,"data":{"_id":"pokemon"}}'
            }

            (Invoke-APITCGRequest -ResourceURI '/api/tcgs/pokemon' -WarningAction SilentlyContinue)._id | Should -Be 'pokemon'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 2 -Exactly
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Seconds -eq 7 }
        }

        It "Waits at most 120 seconds" {
            $Script:Attempt = 0
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Script:Attempt++
                if ($Script:Attempt -lt 2) { throw (New-FakeError -StatusCode 429 -Body '{"error":"Too many requests, slow down."}' -Headers @{ 'Retry-After' = '3600' }) }
                New-FakeResponse -Content '{"success":true,"data":{"_id":"pokemon"}}'
            }
            Invoke-APITCGRequest -ResourceURI '/api/tcgs/pokemon' -WarningAction SilentlyContinue > $null
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Seconds -eq 120 }
        }

        It "Waits for the rate limit reset when there is no Retry-After header" {
            $Script:Attempt = 0
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                $Script:Attempt++
                if ($Script:Attempt -lt 2) { throw (New-FakeError -StatusCode 429 -Body '{"error":"Too many requests, slow down."}' -Headers @{ 'RateLimit' = 'limit=300, remaining=0, reset=13' }) }
                New-FakeResponse -Content '{"success":true,"data":{"_id":"pokemon"}}'
            }
            Invoke-APITCGRequest -ResourceURI '/api/tcgs/pokemon' -WarningAction SilentlyContinue > $null
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $Seconds -eq 13 }
        }

        It "Stops after 3 attempts" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode 429 -Body '{"error":"Too many requests, slow down."}' -Headers @{ 'Retry-After' = '1' }) }
            { Invoke-APITCGRequest -ResourceURI '/api/tcgs' -WarningAction SilentlyContinue } | Should -Throw '*Maximum retry attempts*429*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 3 -Exactly
        }

        It "Does not retry when the monthly request quota is used up" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                throw (New-FakeError -StatusCode 429 -Body '{"error":"Request limit reached for this month."}' -Headers @{ 'Retry-After' = '5' })
            }
            { Invoke-APITCGRequest -ResourceURI '/api/tcgs' -WarningAction SilentlyContinue } | Should -Throw '*429*monthly*Request limit reached for this month*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Does not retry the monthly quota error when paging" {
            Mock Invoke-WebRequest -ModuleName $ModuleName {
                if ($Uri -match 'page=1') { New-FakeResponse -Content (New-WrappedContent -Items @(@{ _id = 1 }, @{ _id = 2 }) -Total 10) }
                else { throw (New-FakeError -StatusCode 429 -Body '{"error":"Request limit reached for this month."}') }
            }
            { Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ limit = 2 } -AllResults -WarningAction SilentlyContinue } | Should -Throw '*monthly*'
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 2 -Exactly
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 0 -Exactly
        }

    }

    Context "[ $CommandName ] write requests" {

        BeforeEach {
            Mock Invoke-WebRequest -ModuleName $ModuleName { New-FakeResponse -Content '{"success":true,"data":{"_id":1}}' }
        }

        It "Exposes every method" {
            $Attribute = (Get-Command Invoke-APITCGRequest).Parameters['Method'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
            $Attribute.ValidValues | Should -Be @('GET', 'POST', 'PUT', 'PATCH', 'DELETE')
        }

        It "Sends the [ <_> ] method with the UTF-8 JSON body & query string" -ForEach 'POST', 'PUT', 'PATCH', 'DELETE' {
            Invoke-APITCGRequest -Method $_ -ResourceURI '/api/products' -UriFilter @{ limit = 5 } -Data @{ name = ('Pok' + [char]0x00E9 + 'mon') } > $null

            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter {
                $Method -eq $_ -and "$Uri" -eq 'https://api.example.org/api/products?limit=5' -and (ConvertFrom-Body $Body) -eq ('{"name":"Pok' + [char]0x00E9 + 'mon"}') -and $ContentType -like 'application/json*' -and $Headers['x-api-key'] -eq $Script:FakeKey
            }
        }

        It "Redacts the API key in the debug variable of a write request" {
            Invoke-APITCGRequest -Method POST -ResourceURI '/api/products' -Data @{ a = 1 } > $null
            $Debug = Get-Variable -Name Invoke_APITCGRequest_Parameters -Scope Global -ValueOnly
            $Debug.Headers['x-api-key'] | Should -Be '*******'
            $Debug.Body | Should -Be '{"a":1}'
        }

        It "Sends a JSON string as is" {
            Invoke-APITCGRequest -Method POST -ResourceURI '/api/products' -Data '{"a":[1,2]}' > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { (ConvertFrom-Body $Body) -eq '{"a":[1,2]}' }
        }

        It "Sends a write request without a body" {
            Invoke-APITCGRequest -Method DELETE -ResourceURI '/api/products/1' > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly -ParameterFilter { $null -eq $Body -and $Method -eq 'DELETE' }
        }

        It "Does not send anything with -WhatIf" {
            Invoke-APITCGRequest -Method POST -ResourceURI '/api/products' -Data @{ a = 1 } -WhatIf > $null
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Never retries a write request" -ForEach 429, 502, 503, 504 {
            $Script:Status = $_
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw (New-FakeError -StatusCode $Script:Status -Body '{"error":"unavailable"}' -Headers @{ 'Retry-After' = '1' }) }
            { Invoke-APITCGRequest -Method POST -ResourceURI '/api/products' -Data @{ a = 1 } -WarningAction SilentlyContinue } | Should -Throw
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
            Should -Invoke Start-Sleep -ModuleName $ModuleName -Times 0 -Exactly
        }

        It "Does not retry a write request after a network error" {
            Mock Invoke-WebRequest -ModuleName $ModuleName { throw [System.Net.Http.HttpRequestException]::new('An error occurred while sending the request.') }
            { Invoke-APITCGRequest -Method PUT -ResourceURI '/api/products/1' -Data @{ a = 1 } -WarningAction SilentlyContinue } | Should -Throw
            Should -Invoke Invoke-WebRequest -ModuleName $ModuleName -Times 1 -Exactly
        }

    }

}
