<#
.NOTES
    Copyright 1990-2027 Celerium

    NAME: New-PublicFunctions.ps1
    Type: PowerShell

        AUTHOR:  David Schulte
        DATE:    2026-12-03
        EMAIL:   celerium@Celerium.org

    TODO:

.SYNOPSIS
    Generates the public functions from the APITCG OpenAPI spec

.DESCRIPTION
    The New-PublicFunctions.ps1 script reads the APITCG OpenAPI 3 json file (docs\apitcg.json)
    and generates a public function for every endpoint in the spec

    - GET endpoints are generated as Get- functions
    - POST endpoints are generated as New- functions
    - PUT & PATCH endpoints are generated as Set- functions
    - DELETE endpoints are generated as Remove- functions
    - The APITCG API is read-only today, the write verbs are used for new endpoints that are added to the spec
    - The $FunctionNameMap table defines the function name of every endpoint & combines endpoints into
      one function:
        - Set       = the parameter set of the endpoint (Get-APITCGProduct -Id uses the ById parameter set)
        - Default   = the parameter set is the default parameter set of the function
        - Switch    = the parameter set is selected with a switch
        - Selector  = the endpoint is selected with the value of a parameter (see $SelectorMap)
    - Shared parameters (#/components/parameters/*) are resolved
    - The properties of a flat JSON request body are generated as parameters, the body can also be sent as
      a whole with the -Data parameter (parameter set 'Data')
    - Boolean query & body properties are generated as switch parameters (-IncludeSuperseded, etc.)
    - Integer parameters are generated as [int] (or [long] for ids) with a ValidateRange from the spec, dates
      (format date-time) as [datetime] & dates (format date) as [datetime] that are sent as yyyy-MM-dd
    - The TCG slug enum of the spec is generated as an ArgumentCompleter instead of a ValidateSet so that
      new trading card games keep working without a new version of the module
    - Every function gets a -Raw parameter that returns the full response (success, data, total, & fallback)
      and paged endpoints (page or afterId query parameters) get an -AllResults parameter. Endpoints
      with an afterId parameter are paged with a cursor

    Every function that is not a read-only GET function is a "write" function. Write functions support
    -WhatIf & -Confirm (ConfirmImpact High)

    The script never deletes a file. Files in the Public folder that are no longer generated are moved to
    the archive folder (build\Archive\<date>) so nothing is lost

    The script also keeps the following files in sync with the generated functions:
        - Celerium.APITCG.psd1 (NestedModules, FunctionsToExport, & AliasesToExport)
        - docs\endpoints.csv (every endpoint in the spec, regardless of method)

    Running the script twice produces the same files

.PARAMETER ModuleName
    The name of the module to generate functions for

    Example: Celerium.APITCG

.PARAMETER JsonSpec
    Path to the APITCG OpenAPI json file

    By default the file docs\apitcg.json is used

.PARAMETER RootPath
    The root folder that contains the module folder, the docs folder, & the build folder

    By default the parent folder of the folder of this script is used. A different root
    folder is helpful to test the generator without changing the real module

.PARAMETER GithubPageUri
    Base uri of the GitHub pages site which is used for the help .LINK values

.EXAMPLE
    .\New-PublicFunctions.ps1

    Regenerates every public function, the module manifest entries, & the endpoints.csv file

.EXAMPLE
    .\New-PublicFunctions.ps1 -WhatIf

    Shows what would be generated without writing any files

.EXAMPLE
    .\New-PublicFunctions.ps1 -RootPath $env:TEMP\ModuleCopy -JsonSpec .\fixture.json

    Generates the functions of a fixture spec in a copy of the module

.INPUTS
    N/A

.OUTPUTS
    N/A

.LINK
    https://celerium.org

#>

<############################################################################################
                                        Code
############################################################################################>
#Requires -Version 7.0

#Region     [ Parameters ]

[CmdletBinding(SupportsShouldProcess = $true)]
    param (
        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$ModuleName = 'Celerium.APITCG',

        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$JsonSpec,

        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$RootPath,

        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$GithubPageUri = 'https://celerium.github.io/Celerium.APITCG'
    )

#EndRegion  [ Parameters ]

Write-Verbose ''
Write-Verbose "START - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

$StartDate = Get-Date

#Region     [ Prerequisites ]

if (-not $RootPath) { $RootPath = Split-Path -Path $PSScriptRoot -Parent }
$ModulePath     = Join-Path -Path $RootPath -ChildPath $ModuleName
$PublicPath     = Join-Path -Path $ModulePath -ChildPath 'Public'
$PrivatePath    = Join-Path -Path $ModulePath -ChildPath 'Private'
$ManifestPath   = Join-Path -Path $ModulePath -ChildPath "$ModuleName.psd1"
$CsvPath        = Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'docs') -ChildPath 'endpoints.csv'
$ArchivePath    = Join-Path -Path (Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'build') -ChildPath 'Archive') -ChildPath (Get-Date -Format 'yyyyMMdd-HHmmss')

if (-not $JsonSpec) { $JsonSpec = Join-Path -Path (Join-Path -Path $RootPath -ChildPath 'docs') -ChildPath 'apitcg.json' }
if (-not (Test-Path -Path $JsonSpec -PathType Leaf)) { throw "The OpenAPI spec was not found at [ $JsonSpec ]" }

$Prefix = 'APITCG'

# The folder (category) of each tag of the spec, the category is also the folder of the help pages
$CategoryMap = @{
    'Health'            = 'Health'
    'TCGs'              = 'TCG'
    'Sets'              = 'Set'
    'Products'          = 'Product'
    'History Prices'    = 'HistoryPrice'
}

# The function name (& parameter set) of an endpoint, endpoints that use the same function name are combined into one function
# Endpoints that are not in this table (such as new endpoints) use a name that is created from the method & path
$FunctionNameMap = @{
    'GET /'                                     = @{ Name = 'Get-APITCGHealth' }
    'GET /api/tcgs'                             = @{ Name = 'Get-APITCGTcg';                Set = 'Index';      Default = $true }
    'GET /api/tcgs/{id}'                        = @{ Name = 'Get-APITCGTcg';                Set = 'ById' }
    'GET /api/{tcg}/sets'                       = @{ Name = 'Get-APITCGSet';                Set = 'Index';      Default = $true }
    'GET /api/{tcg}/sets/{id}'                  = @{ Name = 'Get-APITCGSet';                Set = 'ById' }
    'GET /api/products'                         = @{ Name = 'Get-APITCGProduct';            Set = 'Index';      Default = $true }
    'GET /api/products/{id}'                    = @{ Name = 'Get-APITCGProduct';            Set = 'ById' }
    'GET /api/history-prices/{productId}'       = @{ Name = 'Get-APITCGHistoryPrice' }
}

# Functions where the value of a parameter selects the endpoint (such as -AlertType Resolved)
# All = $true adds an 'All' value that requests every endpoint of the function, one after the other
$SelectorMap = @{}

# Function aliases that keep the names of older functions working
$FunctionAliasMap = @{}

# PowerShell parameter names for API names that can not be used as is, key = function|api name
$ParameterNameMap = @{}

# Parameter aliases that keep the parameter names of older functions working or let the items
# returned by another function be piped in by their _id property, key = function|parameter
$ParameterAliasMap = @{
    'Get-APITCGTcg|Id'                  = @('_id')
    'Get-APITCGSet|Id'                  = @('_id')
    'Get-APITCGProduct|Id'              = @('_id')
    'Get-APITCGHistoryPrice|ProductId'  = @('_id')
}

# PowerShell types for parameters that the spec describes differently, key = function|api name
$ParameterTypeMap = @{
    'Get-APITCGProduct|populate'    = '[string[]]'
}

# Allowed values for parameters that the spec only describes as a string, key = function|api name
# The values are sent to the API as a comma separated list
$ParameterEnumMap = @{
    'Get-APITCGProduct|populate'    = @('tcg', 'set', 'serie')
}

# Parameters whose values are suggested with an ArgumentCompleter instead of validated with a ValidateSet
# The values come from the enum of a path parameter of the same name. New values (such as new trading card games)
# keep working without a new version of the module
$CompleterParameters = @('tcg')

# Descriptions for parameters that the spec does not describe, key = api name
$ParameterHelpMap = @{
    'id'                    = 'The ID of the item'
    'name'                  = 'The name of the item'
    'value'                 = 'The value of the item'
}

# Sample values for the help examples, key = function|api name or api name
$SampleValueMap = @{
    'tcg'                       = "'one-piece'"
    'productId'                 = '9804'
    'Get-APITCGTcg|id'          = "'one-piece'"
    'Get-APITCGSet|id'          = "'one-piece-pillars-of-strength'"
    'Get-APITCGProduct|id'      = '9804'
}

# Extra description lines for functions that need more information than the spec provides
$DescriptionMap = @{
    'Get-APITCGHealth'          = 'The health check does not need an API key'
    'Get-APITCGTcg'             = 'The list of trading card games is not paged'
    'Get-APITCGSet'             = 'The list of sets is not paged'
    'Get-APITCGProduct'         = 'Use -AllResults to request every page of the results. Large result sets are paged with a cursor (sorted by _id, using the afterId parameter) which is the recommended way to copy a large part of the catalog. Use -UpdatedSince to only get the products that changed since your last sync. The items can be piped to Get-APITCGHistoryPrice'
    'Get-APITCGHistoryPrice'    = 'The price history is returned newest first, one record per day. -From & -To are dates, the time of the date is ignored & the dates are sent in the format yyyy-MM-dd. Products can be piped in from Get-APITCGProduct'
}

# Sample request bodies for the help examples of functions with a -Data parameter, key = function
$ExampleDataMap = @{}

# Functions whose flat request body is always generated as parameters, regardless of $MaxBodyParameters, key = function
#   - SetName       = the parameter set of the body parameters, the whole body can always be sent with -Data in the 'Data' parameter set
#   - RequireField  = at least one body parameter (or -Data) must be defined, otherwise the function throws an error
#   - Example       = the body parameters that are used in the help examples
$BodyParameterSetMap = @{}

# Descriptions for API parameter names that match a pattern, {1} is replaced by the first regex group
$ParameterHelpPatternMap = [ordered]@{}

# Extra arguments for the paging help examples (-AllResults) of a function so that an example does not request the whole catalog, key = function
$PagingExampleArgumentMap = @{
    'Get-APITCGProduct'     = "-Tcg 'one-piece' -Type 'card'"
}

# Extra help examples of a function, key = function
$ExtraExampleMap = @{
    'Get-APITCGProduct'     = @(
        @{ Code = "Get-APITCGProduct -Tcg 'one-piece' -Name 'luffy'";                                         Text = 'Searches the One Piece products for a name that contains luffy' }
        @{ Code = "Get-APITCGProduct -Code 'OP03-070'";                                                       Text = 'Searches the products of every trading card game for the exact card code' }
        @{ Code = "Get-APITCGProduct -Tcg 'naruto-card-game' -NarutoStatus 'released'";                       Text = 'Returns the Naruto Card Game cards that are on the market (not the previews)' }
        @{ Code = "Get-APITCGProduct -UpdatedSince (Get-Date).AddDays(-7) -AllResults";                       Text = 'Returns every product that changed in the last 7 days, paged with a cursor' }
        @{ Code = "Get-APITCGProduct -Tcg 'pokemon' -Name 'charizard' | Get-APITCGHistoryPrice -Limit 30";    Text = 'Returns the last 30 price records of every Charizard product' }
    )
    'Get-APITCGHistoryPrice' = @(
        @{ Code = "Get-APITCGHistoryPrice -ProductId 9804 -From (Get-Date).AddDays(-30)";                     Text = 'Returns the price history of the last 30 days of the product' }
    )
}

# Public functions that are used by the example scripts
$ExampleMap = @{
    'Get-APITCGHealth'          = 'Invoke-ExampleAPITCGTcg'
    'Get-APITCGTcg'             = 'Invoke-ExampleAPITCGTcg'
    'Get-APITCGSet'             = 'Invoke-ExampleAPITCGTcg'
    'Get-APITCGProduct'         = 'Invoke-ExampleAPITCGProduct'
    'Get-APITCGHistoryPrice'    = 'Invoke-ExampleAPITCGPriceHistory'
}

# Flat request bodies with more properties than this are sent with the -Data parameter
$MaxBodyParameters = 25

$CommonParameters = 'Verbose','Debug','ErrorAction','WarningAction','InformationAction','ErrorVariable','WarningVariable','InformationVariable','OutVariable','OutBuffer','PipelineVariable','ProgressAction','WhatIf','Confirm','AllResults','Raw','OutFile','Data'
$AutomaticVariables = 'Input','Args','This','Error','Host','Home','Pid','Pwd','Event','Sender','Matches','Profile','ForEach','Switch','PSItem','Null','True','False','Headers'

$Utf8NoBom = [System.Text.UTF8Encoding]::new($false)

#EndRegion  [ Prerequisites ]

#Region     [ Helper Functions ]

function ConvertTo-PascalCase {
    param ([string]$Text)
    $Parts = $Text -split '[^A-Za-z0-9]+' | Where-Object { $_ }
    -join ($Parts | ForEach-Object { $_.Substring(0,1).ToUpper() + $_.Substring(1) })
}

function ConvertFrom-SpecMarkdown {
    # Converts the markdown of the spec descriptions into plain text, lines of code blocks start with the character 0x01
    param ([string]$Text)

    $Output     = [System.Collections.Generic.List[string]]::new()
    $InFence    = $false

    foreach ($Line in (($Text -replace "`r", '') -split "`n")) {

        if ($Line.TrimStart().StartsWith('```')) { $InFence = -not $InFence; continue }
        if ($InFence) { $Output.Add([string][char]1 + $Line); continue }

        # Headings, images, links, bold text, & table rows
        $Line = $Line -replace '^\s*#{1,6}\s+(.*)$', '$1'
        $Line = [regex]::Replace($Line, '!\[[^\]]*\]\([^)]*\)', '')
        $Line = [regex]::Replace($Line, '\[([^\]]+)\]\(([^)]+)\)', { param($Match) if ($Match.Groups[2].Value.StartsWith('#')) { $Match.Groups[1].Value } else { "$($Match.Groups[1].Value) ($($Match.Groups[2].Value))" } })
        $Line = $Line -replace '\*\*([^*]+)\*\*', '$1'
        if ($Line -match '^\s*\|[\s:|-]*\|\s*$') { continue }
        if ($Line -match '^\s*\|') { $Line = ($Line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() }) -join ' - ' }

        $Output.Add($Line)

    }

    return ($Output -join "`n")
}

function ConvertTo-HelpText {
    param ([string]$Text)

    if (-not $Text) { return '' }

    $Text = ConvertFrom-SpecMarkdown -Text $Text

    $Text = $Text -replace '(?i)<br\s*/?>', "`n"
    $Text = $Text -replace '(?i)</?(p|li|ul|ol|div|h\d|pre|table|tr|thead|tbody)(\s[^>]*)?/?>', "`n"
    $Text = $Text -replace '(?i)</?(b|i|u|a|span|code|strong|em|td|th)(\s[^>]*)?/?>', ''
    $Text = $Text -replace '&nbsp;', ' ' -replace '&lt;', '<' -replace '&gt;', '>' -replace '&quot;', '"' -replace '&#39;', "'" -replace '&amp;', '&'
    # Accents are removed (Pokemon), other characters that are not ASCII are replaced
    $Text = ($Text.Normalize([System.Text.NormalizationForm]::FormD)) -replace '\p{Mn}', ''
    $Text = $Text -replace '[\u2018\u2019]', "'" -replace '[\u201C\u201D]', '"' -replace '[\u2013\u2014]', '-' -replace '\u2026', '...'
    $Text = $Text -replace '[^\x00-\x7F]', '?'
    $Text = $Text -replace '#>', '# >' -replace '<#', '< #'
    $Text = $Text -replace '`', "'"
    $Text = $Text -replace "`r", ''

    $Lines = foreach ($Line in ($Text -split "`n")) {

        if ($Line.Length -gt 0 -and $Line[0] -eq [char]1) {
            # Code blocks keep their text & are indented
            $Code = $Line.Substring(1).TrimEnd()
            if ($Code) { '    ' + ($Code.TrimStart() -replace '^\.(?=[A-Za-z])', 'Note: .') } else { '' }
            continue
        }

        $Line = $Line.Trim() -replace '\s{2,}', ' '
        # A leading .WORD would be read as a help keyword
        $Line -replace '^\.(?=[A-Za-z])', 'Note: .'

    }

    $Result = New-Object System.Collections.Generic.List[string]
    foreach ($Line in $Lines) {
        if ($Line -eq '' -and ($Result.Count -eq 0 -or $Result[$Result.Count - 1] -eq '')) { continue }
        $Result.Add($Line)
    }
    while ($Result.Count -gt 0 -and $Result[$Result.Count - 1] -eq '') { $Result.RemoveAt($Result.Count - 1) }

    return ($Result -join "`n")
}

function Format-HelpBlock {
    param ([string]$Text, [int]$Indent = 8)
    $Pad = ' ' * $Indent
    (($Text -split "`n") | ForEach-Object { if ($_ -eq '') { '' } else { $Pad + $_ } }) -join "`n"
}

function ConvertTo-CategoryName {
    # The category (folder) of a tag of the spec, see $CategoryMap
    param ([string]$Tag)

    if ($CategoryMap.ContainsKey($Tag)) { return $CategoryMap[$Tag] }

    return (ConvertTo-PascalCase -Text ($Tag -replace '^/?v\d+/', ''))
}

function ConvertTo-FunctionNoun {
    param (
        [string]$Path,
        [bool]$InlineParameters
    )

    $Segments = $Path.Trim('/') -split '/'

    $Parts  = [System.Collections.Generic.List[string]]::new()

    $Last   = $Segments.Count - 1
    $Index  = 0
    $Previous = ''

    foreach ($Segment in $Segments) {

        if ($Segment -match '^\{(.+)\}$') {

            $ParamName = $Matches[1]
            if ($Index -eq $Last -or $InlineParameters) {
                if ($ParamName -match '(?i)^(.*[_-])?(id|fk)$' -and $Index -eq $Last) { $Parts.Add('ById') }
                else { $Parts.Add('By' + (ConvertTo-PascalCase -Text $ParamName)) }
            }

        }
        elseif ($Segment -match '^v\d+$' -and $Index -eq 0) { }
        elseif ($Segment -ceq 'api' -and $Index -eq 0) { }
        else {

            $Pascal = ConvertTo-PascalCase -Text ($Segment -creplace '^get(?=[A-Z])', '')
            if ($Pascal -and $Pascal -ne $Previous) { $Parts.Add($Pascal) }
            $Previous = $Pascal

        }

        $Index++

    }

    return ($Parts -join '')
}

function Get-SampleValue {
    param ($Parameter)

    if ($SampleValueMap.ContainsKey("$($Parameter.Function)|$($Parameter.ApiName)")) { return $SampleValueMap["$($Parameter.Function)|$($Parameter.ApiName)"] }
    if ($Parameter.ApiName -and $SampleValueMap.ContainsKey($Parameter.ApiName)) { return $SampleValueMap[$Parameter.ApiName] }

    if ($Parameter.Enum) { return "'$($Parameter.Enum[0])'" }

    switch -Regex ($Parameter.PsType) {
        '^\[bool'       { return '$true' }
        '^\[(long|int)' { return '12345' }
        '^\[double'     { return '1' }
        '^\[datetime'   { return "(Get-Date '2026-01-01')" }
        '^\[hashtable'  { return '@{}' }
        '^\[object'     { return '@{}' }
    }

    if ($Parameter.ApiName -match '(?i)date') { return "'2027-01-01'" }
    if ($Parameter.ApiName -match '(?i)id(s)?$') { return "'1234567890'" }

    return "'Example'"
}

function Get-OrdinalSorted {
    # Culture independent sorting so that Windows, Linux, & macOS generate identical files
    param (
        [object[]]$Items,
        [scriptblock]$Key = { $_ }
    )

    if ($Items.Count -le 1) { return $Items }

    $Keys   = [string[]]@($Items | ForEach-Object { "$(& $Key)" })
    $Order  = [int[]]@(0..($Items.Count - 1))
    [System.Array]::Sort($Keys, $Order, [System.StringComparer]::Ordinal)

    return @($Order | ForEach-Object { $Items[$_] })
}

function Resolve-SchemaRef {
    # Follows a $ref (such as #/components/schemas/Device) to the object it points to
    param ($Schema)

    $Depth = 0
    while ($Schema -and $Schema -is [System.Collections.IDictionary] -and $Schema.Contains('$ref') -and $Depth -lt 10) {

        $Target = $Spec
        foreach ($Part in ($Schema['$ref'] -replace '^#/', '' -split '/')) {
            if ($Target -is [System.Collections.IDictionary] -and $Target.Contains($Part)) { $Target = $Target[$Part] } else { return $null }
        }

        $Schema = $Target
        $Depth++

    }

    return $Schema
}

function Get-RequestBody {
    # Returns the json schema of the request body of an operation
    param ($Operation)

    $Body = Resolve-SchemaRef -Schema $Operation.requestBody
    if (-not $Body) { return $null }

    $Content = $Body.content
    $Media   = if ($Content -and $Content.Contains('application/json')) { $Content['application/json'] } elseif ($Content -and $Content.Count) { $Content[@($Content.Keys)[0]] }

    return [PSCustomObject]@{
        Required    = [bool]$Body.required
        Description = $Body.description
        Schema      = Resolve-SchemaRef -Schema $Media.schema
    }
}

function Get-BodyHelp {
    # Lists the top level properties of a request body so that the -Data parameter is documented
    param ($Body)

    $Schema = $Body.Schema
    $Lines  = [System.Collections.Generic.List[string]]::new()

    if ($Schema -and $Schema.properties) {

        $Names = @($Schema.properties.Keys)
        if ($Names.Count -gt 30) {
            $Lines.Add("- $($Names.Count) properties ($($Names[0]) - $($Names[$Names.Count - 1]))")
        }
        else {
            foreach ($Name in $Names) {

                $Property   = Resolve-SchemaRef -Schema $Schema.properties[$Name]
                $Type       = if ($Property.type) { $Property.type } elseif ($Property.properties) { 'object' } else { 'any' }
                $Text       = (ConvertTo-HelpText -Text $Property.description) -split "`n" | Select-Object -First 1
                if ($Text.Length -gt 160) { $Text = $Text.Substring(0, 157) + '...' }

                $Lines.Add("- $Name ($Type)$(if ($Text) { ' - ' + $Text })")

            }
        }

    }

    return ($Lines -join "`n")
}

function Get-WriteVerb {
    # POST creates items (New), PUT & PATCH update items (Set), & DELETE removes items (Remove)
    param (
        [string]$Method
    )

    switch ($Method) {
        'POST'      { return 'New' }
        'DELETE'    { return 'Remove' }
        default     { return 'Set' }
    }
}

function ConvertTo-PsType {
    # Converts an OpenAPI schema type to a PowerShell type
    # Ids (names that end with id or int64 numbers) are [long], other integers are [int]
    param ($Schema, [string]$Name)

    $Type   = $Schema.type
    $Format = $Schema.format
    $Items  = Resolve-SchemaRef -Schema $Schema.items

    switch ($Type) {
        'integer'   { if ($Format -eq 'int64' -or $Name -match '(?i)id$') { return '[long]' } else { return '[int]' } }
        'number'    { return '[double]' }
        'boolean'   { return '[switch]' }
        'object'    { return '[hashtable]' }
        'array'     {
            switch ($Items.type) {
                'integer'   { return '[long[]]' }
                'number'    { return '[double[]]' }
                'boolean'   { return '[bool[]]' }
                default     { return '[string[]]' }
            }
        }
        default     {
            # A referenced object schema (such as ProxySettings) does not always have a type
            if (-not $Type -and ($Schema.properties -or $Schema.allOf)) { return '[hashtable]' }
            if ($Format -in 'date-time', 'date') { return '[datetime]' } else { return '[string]' }
        }
    }
}

function Get-SchemaEnum {
    param ($Schema)

    $Items  = Resolve-SchemaRef -Schema $Schema.items
    $Enum   = if ($Schema.type -eq 'array') { $Items.enum } else { $Schema.enum }
    $Enum   = @($Enum | Where-Object { $null -ne $_ } | ForEach-Object { "$_" } | Select-Object -Unique)
    if ($Enum.Count -gt 0 -and ($Enum | Where-Object { $_ -match "[\r\n]" })) { $Enum = @() }

    return ,$Enum
}

function Test-FlatBody {
    # A request body is generated as parameters when it is an object with simple properties, an object property is a [hashtable] parameter
    param ($Body, [switch]$IgnoreMax)

    $Schema = $Body.Schema
    if (-not $Schema -or -not $Schema.properties -or $Schema.properties.Count -eq 0) { return $false }
    if ($Schema.properties.Count -gt $MaxBodyParameters -and -not $IgnoreMax) { return $false }

    foreach ($Name in $Schema.properties.Keys) {
        $Property = Resolve-SchemaRef -Schema $Schema.properties[$Name]
        if ((ConvertTo-PsType -Schema $Property) -eq '[hashtable]') { continue }
        if ($Property.type -notin 'string', 'integer', 'number', 'boolean', 'array') { return $false }
        if ($Property.type -eq 'array' -and (Resolve-SchemaRef -Schema $Property.items).type -notin 'string', 'integer', 'number', 'boolean') { return $false }
    }

    return $true
}

function Get-ParameterName {
    # The PowerShell name of an API parameter
    param ([string]$FunctionName, [string]$ApiName, [string]$In)

    if ($ParameterNameMap.ContainsKey("$FunctionName|$ApiName")) { return $ParameterNameMap["$FunctionName|$ApiName"] }

    $Name = ConvertTo-PascalCase -Text $ApiName
    if ($In -ne 'path' -and ($CommonParameters -contains $Name -or $AutomaticVariables -contains $Name)) { $Name = $Name + 'Value' }

    return $Name
}

function Get-ParameterModel {
    param (
        $Operation,
        [string]$Path,
        [string]$FunctionName
    )

    $Parameters = [System.Collections.Generic.List[object]]::new()

    foreach ($Parameter in @($Operation.parameters)) {

        $Parameter = Resolve-SchemaRef -Schema $Parameter
        if ($null -eq $Parameter) { continue }

        $ApiName    = $Parameter.name
        $In         = $Parameter.in
        $Schema     = Resolve-SchemaRef -Schema $Parameter.schema

        $Name   = Get-ParameterName -FunctionName $FunctionName -ApiName $ApiName -In $In

        $PsType = ConvertTo-PsType -Schema $Schema -Name $ApiName
        if ($ParameterTypeMap.ContainsKey("$FunctionName|$ApiName")) { $PsType = $ParameterTypeMap["$FunctionName|$ApiName"] }
        $Enum   = Get-SchemaEnum -Schema $Schema
        if ($ParameterEnumMap.ContainsKey("$FunctionName|$ApiName")) { $Enum = @($ParameterEnumMap["$FunctionName|$ApiName"]) }

        # The values of a completer parameter are suggested, they are not validated
        $Completer = @()
        if ($CompleterParameters -contains $ApiName -and $CompleterValues.ContainsKey($ApiName)) {
            $Completer  = @($CompleterValues[$ApiName])
            $Enum       = @()
        }

        $Range = $null
        if ($PsType -in '[int]', '[int[]]', '[long]', '[long[]]') {
            $Min        = $Schema.minimum
            $Max        = $Schema.maximum
            $TypeName   = if ($PsType -like '`[long*') { 'long' } else { 'int' }
            $HasMin     = ($null -ne $Min) -and ("$Min" -match '^-?\d+$')
            $HasMax     = ($null -ne $Max) -and ("$Max" -match '^-?\d+$')
            if ($HasMin -or $HasMax) {
                $Range = @(
                    $(if ($HasMin) { "$Min" } else { "[$TypeName]::MinValue" }),
                    $(if ($HasMax) { "$Max" } else { "[$TypeName]::MaxValue" })
                )
            }
        }

        $DateOnly = ($PsType -eq '[datetime]') -and ($Schema.format -eq 'date')

        $Description = ConvertTo-HelpText -Text $Parameter.description
        if (-not $Description -and $ParameterHelpMap.ContainsKey($ApiName)) { $Description = $ParameterHelpMap[$ApiName] }
        if (-not $Description) { $Description = "Defines the $ApiName value" }
        if ($DateOnly -and $In -eq 'query') { $Description += "`n`nOnly the date is used, the time is ignored. The date is sent in the format yyyy-MM-dd" }
        elseif ($PsType -eq '[datetime]' -and $In -eq 'query') { $Description += "`n`nThe date is converted to UTC & sent in the format yyyy-MM-ddTHH:mm:ssZ" }
        if ($PsType -like '*[[]]' -and $Enum.Count -gt 0) { $Description += "`n`nAccepts multiple values" }
        if ($null -ne $Schema.default -and "$($Schema.default)" -ne '' -and $PsType -ne '[switch]') { $Description += "`n`nDefault value: $($Schema.default)" }

        $Parameters.Add([PSCustomObject]@{
            Function    = $FunctionName
            Name        = $Name
            ApiName     = $ApiName
            In          = $In
            PsType      = $PsType
            Mandatory   = ($In -eq 'path') -or ($Parameter.required -eq $true)
            Enum        = $Enum
            Completer   = $Completer
            DateOnly    = $DateOnly
            Range       = $Range
            Description = $Description
        })

    }

    $RequestBody    = Get-RequestBody -Operation $Operation
    $FlatBody       = $RequestBody -and (Test-FlatBody -Body $RequestBody -IgnoreMax:($BodyParameterSetMap.ContainsKey($FunctionName)))

    if ($FlatBody) {

        # Every property of a flat request body is a parameter
        $Required = @($RequestBody.Schema.required)

        foreach ($ApiName in @($RequestBody.Schema.properties.Keys)) {

            $Property       = Resolve-SchemaRef -Schema $RequestBody.Schema.properties[$ApiName]
            $Description    = ConvertTo-HelpText -Text $Property.description
            if (-not $Description -and $ParameterHelpMap.ContainsKey($ApiName)) { $Description = $ParameterHelpMap[$ApiName] }
            if (-not $Description) {
                foreach ($Pattern in $ParameterHelpPatternMap.Keys) {
                    if ($ApiName -match $Pattern) { $Description = $ParameterHelpPatternMap[$Pattern].Replace('{1}', $Matches[1]); break }
                }
            }
            if (-not $Description) { $Description = "Defines the $ApiName property of the request body" }

            $PsType = ConvertTo-PsType -Schema $Property

            # An object property is documented with its own properties
            if ($PsType -eq '[hashtable]') {
                $Nested = Get-BodyHelp -Body ([PSCustomObject]@{ Schema = $Property })
                $Description += "`n`nAccepts a hashtable"
                if ($Nested) { $Description += " with the following properties:`n$Nested" }
            }

            $Parameters.Add([PSCustomObject]@{
                Name        = Get-ParameterName -FunctionName $FunctionName -ApiName $ApiName -In 'body'
                ApiName     = $ApiName
                In          = 'body'
                PsType      = $PsType
                Mandatory   = ($Required -contains $ApiName) -and $PsType -ne '[switch]'
                Enum        = Get-SchemaEnum -Schema $Property
                Range       = $null
                Description = $Description
            })

        }

    }
    elseif ($RequestBody) {

        $Description = "Defines the request body. Accepts a hashtable, an object, or a JSON string"
        $BodyDescription = ConvertTo-HelpText -Text $RequestBody.Description
        if ($BodyDescription) { $Description += "`n`n$BodyDescription" }
        $BodyHelp = Get-BodyHelp -Body $RequestBody
        if ($BodyHelp) { $Description += "`n`nBody properties:`n$BodyHelp" }

        $Parameters.Add([PSCustomObject]@{
            Name        = 'Data'
            ApiName     = $null
            In          = 'data'
            PsType      = '[object]'
            # A write request without a body changes nothing
            Mandatory   = $true
            Enum        = @()
            Range       = $null
            Description = $Description
        })

    }

    # A path parameter that the spec does not declare
    foreach ($PathName in ([regex]::Matches($Path, '\{([^}]+)\}') | ForEach-Object { $_.Groups[1].Value })) {
        if (-not ($Parameters | Where-Object { $_.In -eq 'path' -and $_.ApiName -eq $PathName })) {
            $Parameters.Add([PSCustomObject]@{
                Name        = ConvertTo-PascalCase -Text $PathName
                ApiName     = $PathName
                In          = 'path'
                PsType      = '[string]'
                Mandatory   = $true
                Enum        = @()
                Range       = $null
                Description = if ($ParameterHelpMap.ContainsKey($PathName)) { $ParameterHelpMap[$PathName] } else { "Defines the $PathName value" }
            })
        }
    }

    $PathParameters = @($Parameters | Where-Object In -eq 'path')

    # A query or body parameter that shares its name with a path parameter is renamed
    foreach ($Parameter in ($Parameters | Where-Object { $_.In -ne 'path' })) {
        if ($PathParameters | Where-Object { $_.Name -ieq $Parameter.Name }) { $Parameter.Name = $Parameter.Name + 'Filter' }
    }

    $Header     = @($Parameters | Where-Object In -eq 'header')
    $Body       = @($Parameters | Where-Object { $_.In -in 'body', 'data' })
    $Query      = @($Parameters | Where-Object In -eq 'query')

    return [PSCustomObject]@{
        PathParameters      = $PathParameters
        HeaderParameters    = $Header
        BodyParameters      = $Body
        QueryParameters     = $Query
        FlatBody            = [bool]$FlatBody
        HasPaging           = [bool]($Query | Where-Object { $_.ApiName -in 'page', 'afterId' })
        HasPage             = [bool]($Query | Where-Object { $_.ApiName -eq 'page' })
        HasCursor           = [bool]($Query | Where-Object { $_.ApiName -eq 'afterId' })
        HasLimit            = [bool]($Query | Where-Object { $_.ApiName -eq 'limit' })
        RenamedParameters   = @($Query | Where-Object { ($_.Name.Substring(0,1).ToLowerInvariant() + $_.Name.Substring(1)) -cne $_.ApiName })
        OrderedParameters   = @(
                                $PathParameters
                                $Header | Where-Object Mandatory
                                $Body | Where-Object Mandatory
                                $Query | Where-Object Mandatory
                                $Body | Where-Object { -not $_.Mandatory }
                                $Query | Where-Object { -not $_.Mandatory }
                                $Header | Where-Object { -not $_.Mandatory }
                            ) | Where-Object { $_ }
    }
}

function Get-MemberCode {
    # Creates the code that builds the request for one endpoint of a function
    param (
        $Member,
        [string]$Pad,
        [string[]]$ExtraExclude = @(),
        [bool]$DataSet = $false,
        [bool]$RequireField = $false
    )

    $Model      = $Member.Model
    $Endpoint   = $Member.Endpoint
    $Lines      = [System.Collections.Generic.List[string]]::new()

    $UriTemplate = $Endpoint.Path
    foreach ($PathParameter in $Model.PathParameters) {
        $UriTemplate = $UriTemplate.Replace("{$($PathParameter.ApiName)}", "`$([System.Uri]::EscapeDataString(`$$($PathParameter.Name)))")
    }
    $Lines.Add("$Pad`$ResourceUri = `"$UriTemplate`"")

    $ExcludeNames = @(@($Model.PathParameters + $Model.HeaderParameters + $Model.BodyParameters | ForEach-Object { $_.Name }) + $ExtraExclude | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { "'$_'" })
    if ($DataSet -and $ExcludeNames -notcontains "'Data'") { $ExcludeNames += "'Data'" }
    $UriCall = "$Pad`$UriParameters = Get-$($Prefix)UriParameter -BoundParameter `$PSBoundParameters"
    if ($ExcludeNames.Count) { $UriCall += " -Exclude $($ExcludeNames -join ', ')" }
    if ($Model.RenamedParameters.Count) {
        $UriCall += " -NameMap @{ $(($Model.RenamedParameters | ForEach-Object { "'$($_.Name)' = '$($_.ApiName)'" }) -join '; ') }"
    }
    $Lines.Add($UriCall)

    # A date (format date) is sent as yyyy-MM-dd
    foreach ($DateParameter in ($Model.QueryParameters | Where-Object DateOnly)) {
        $Lines.Add("${Pad}if (`$PSBoundParameters.ContainsKey('$($DateParameter.Name)')) { `$UriParameters['$($DateParameter.ApiName)'] = `$$($DateParameter.Name).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }")
    }

    foreach ($HeaderParameter in $Model.HeaderParameters) {
        $Lines.Add("${Pad}if (`$PSBoundParameters.ContainsKey('$($HeaderParameter.Name)')) { `$RequestHeaders['$($HeaderParameter.ApiName)'] = `$$($HeaderParameter.Name) }")
    }

    $BodyLines = foreach ($BodyParameter in $Model.BodyParameters) {
        if ($BodyParameter.In -eq 'data') {
            "if (`$PSBoundParameters.ContainsKey('Data')) { `$HasData = `$true; `$RequestData = `$Data }"
        }
        elseif ($BodyParameter.PsType -eq '[switch]') {
            "if (`$PSBoundParameters.ContainsKey('$($BodyParameter.Name)')) { `$HasData = `$true; `$RequestData['$($BodyParameter.ApiName)'] = `$$($BodyParameter.Name).IsPresent }"
        }
        else {
            "if (`$PSBoundParameters.ContainsKey('$($BodyParameter.Name)')) { `$HasData = `$true; `$RequestData['$($BodyParameter.ApiName)'] = `$$($BodyParameter.Name) }"
        }
    }

    if ($DataSet) {
        # The request body is either built from the parameters or sent as a whole with -Data
        $Lines.Add("${Pad}if (`$PSCmdlet.ParameterSetName -eq 'Data') { `$HasData = `$true; `$RequestData = `$Data }")
        $Lines.Add("${Pad}else {")
        foreach ($Line in $BodyLines) { $Lines.Add("$Pad    $Line") }
        $Lines.Add("${Pad}}")
    }
    else {
        foreach ($Line in $BodyLines) { $Lines.Add("$Pad$Line") }
    }

    if ($RequireField) {
        # A request without a field would change nothing
        $FieldNames = @($Model.BodyParameters | Where-Object { $_.In -eq 'body' } | Select-Object -First 2 | ForEach-Object { "-$($_.Name)" })
        $Lines.Add("${Pad}if (-not `$HasData) { throw `"[ `$FunctionName ] - Define at least one field parameter (such as $($FieldNames -join ', ')) or the -Data parameter`" }")
    }

    return $Lines
}

#EndRegion  [ Helper Functions ]

#Region     [ Read Spec ]

Write-Verbose " - (1/5) - $(Get-Date -Format MM-dd-HH:mm) - Reading OpenAPI spec"

$Spec = [System.IO.File]::ReadAllText($JsonSpec, [System.Text.Encoding]::UTF8) | ConvertFrom-Json -AsHashtable -Depth 100

# The values of the completer parameters (the TCG slugs) come from the enum of a parameter with the same name
$CompleterValues = @{}
$SpecParameters  = @(
    if ($Spec.components -and $Spec.components.parameters) { $Spec.components.parameters.Values }
    foreach ($PathItem in $Spec.paths.Values) { foreach ($Operation in $PathItem.Values) { if ($Operation -is [System.Collections.IDictionary] -and $Operation.parameters) { $Operation.parameters } } }
)
foreach ($SpecParameter in $SpecParameters) {
    if ($SpecParameter -is [System.Collections.IDictionary] -and $SpecParameter.name -in $CompleterParameters -and $SpecParameter.schema.enum -and -not $CompleterValues.ContainsKey($SpecParameter.name)) {
        $CompleterValues[$SpecParameter.name] = @($SpecParameter.schema.enum | ForEach-Object { "$_" })
    }
}

# Private functions, they can not be reused as public function names
$PrivateFiles       = @(Get-OrdinalSorted -Items @(Get-ChildItem -Path $PrivatePath -Filter '*.ps1' -Recurse) -Key { $_.FullName -replace '\\', '/' })
$PrivateFunctions   = foreach ($File in $PrivateFiles) {
    $Ast = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$null)
    $Defined = $Ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }
    foreach ($Function in $Defined) { [PSCustomObject]@{ Name = $Function.Name; File = $File } }
}

$Endpoints      = [System.Collections.Generic.List[object]]::new()
$HeadEndpoints  = [System.Collections.Generic.List[object]]::new()

foreach ($Path in (Get-OrdinalSorted -Items @($Spec.paths.Keys))) {
    foreach ($Method in 'get','post','put','patch','delete','head') {

        $Operation = $Spec.paths[$Path][$Method]
        if (-not $Operation) { continue }

        $Tag        = if ($Operation.tags) { @($Operation.tags)[0] } else { 'Other' }
        $Summary    = ((ConvertTo-HelpText -Text $Operation.summary) -split "`n")[0]

        if ($Method -eq 'head') {
            $HeadEndpoints.Add([PSCustomObject]@{ Path = $Path; Method = 'HEAD'; Category = ConvertTo-CategoryName -Tag $Tag; Summary = $Summary })
            continue
        }

        $IsWrite = $Method -ne 'get'
        $Verb    = if ($IsWrite) { Get-WriteVerb -Method $Method.ToUpper() } else { 'Get' }

        $Endpoints.Add([PSCustomObject]@{
            Path        = $Path
            Method      = $Method.ToUpper()
            Operation   = $Operation
            Tag         = $Tag
            Category    = ConvertTo-CategoryName -Tag $Tag
            Summary     = $Summary
            IsWrite     = $IsWrite
            Verb        = $Verb
            Function    = $null
            SetName     = $null
            Switch      = $null
            Selector    = $null
            IsDefault   = $false
            Mapped      = $false
            Model       = $null
        })

    }
}

#EndRegion  [ Read Spec ]

#Region     [ Function Names ]

Write-Verbose " - (2/5) - $(Get-Date -Format MM-dd-HH:mm) - Creating unique function names"

$Reserved = @($PrivateFunctions.Name)

foreach ($Endpoint in $Endpoints) { $Endpoint.Function = "$($Endpoint.Verb)-$Prefix" + (ConvertTo-FunctionNoun -Path $Endpoint.Path -InlineParameters $false) }

# Paths that only differ by a path parameter need the parameter in the name
$Duplicates = $Endpoints | Group-Object -Property Function | Where-Object { $_.Count -gt 1 -or $_.Name -in $Reserved }
foreach ($Group in $Duplicates) {
    foreach ($Endpoint in $Group.Group) { $Endpoint.Function = "$($Endpoint.Verb)-$Prefix" + (ConvertTo-FunctionNoun -Path $Endpoint.Path -InlineParameters $true) }
}

# Different methods with the same verb (such as POST & PATCH) need the method in the name
$Duplicates = $Endpoints | Group-Object -Property Function | Where-Object { $_.Count -gt 1 -or $_.Name -in $Reserved }
foreach ($Group in $Duplicates) {
    if (($Group.Group.Method | Select-Object -Unique).Count -gt 1) {
        foreach ($Endpoint in $Group.Group) { $Endpoint.Function = $Endpoint.Function + (ConvertTo-PascalCase -Text $Endpoint.Method.ToLowerInvariant()) }
    }
}

$Duplicates = $Endpoints | Group-Object -Property Function | Where-Object { $_.Count -gt 1 -or $_.Name -in $Reserved }
foreach ($Group in $Duplicates) {
    foreach ($Endpoint in $Group.Group) { $Endpoint.Function = $Endpoint.Function + (ConvertTo-PascalCase -Text ($Endpoint.Tag -replace '^/?v\d+/', '')) }
}

#EndRegion  [ Function Names ]

#Region     [ Combine Endpoints ]

Write-Verbose " - (3/5) - $(Get-Date -Format MM-dd-HH:mm) - Combining endpoints"

# Endpoints in the name map use the defined function name & parameter set
foreach ($Endpoint in $Endpoints) {
    $Key = "$($Endpoint.Method) $($Endpoint.Path)"
    if ($FunctionNameMap.ContainsKey($Key)) {
        $Entry              = $FunctionNameMap[$Key]
        $Endpoint.Function  = $Entry.Name
        $Endpoint.SetName   = $Entry.Set
        $Endpoint.Switch    = $Entry.Switch
        $Endpoint.Selector  = $Entry.Selector
        $Endpoint.IsDefault = [bool]$Entry.Default
        $Endpoint.Mapped    = $true
    }
    else { Write-Warning "The endpoint [ $Key ] is not in the function name map, the name [ $($Endpoint.Function) ] is used" }
}

$Duplicates = $Endpoints | Where-Object { -not $_.Mapped } | Group-Object -Property Function | Where-Object { $_.Count -gt 1 -or $_.Name -in $Reserved }
if ($Duplicates) { throw "Unable to create unique function names for [ $($Duplicates.Name -join ', ') ]" }

# Any other endpoint is combined with its single item endpoint, such as /things & /things/{id}
foreach ($Endpoint in ($Endpoints | Where-Object { -not $_.Mapped -and $_.Path -notmatch '\}$' })) {

    $Child = $Endpoints | Where-Object {
        -not $_.Mapped -and -not $_.SetName -and $_.Path -match '^(?<parent>.+)/\{[^/{}]+\}$' -and $Matches['parent'] -eq $Endpoint.Path -and
        $_.Method -eq $Endpoint.Method -and $_.Category -eq $Endpoint.Category -and -not $_.IsWrite
    } | Select-Object -First 1

    if ($Child) {
        $Child.Function     = $Endpoint.Function
        $Child.SetName      = 'ById'
        $Endpoint.SetName   = 'List'
        $Endpoint.IsDefault = $true
    }

}

foreach ($Endpoint in $Endpoints) {
    $Endpoint.Model = Get-ParameterModel -Operation $Endpoint.Operation -Path $Endpoint.Path -FunctionName $Endpoint.Function
}

$Units = [System.Collections.Generic.List[object]]::new()

foreach ($Group in ($Endpoints | Group-Object -Property Function)) {

    $FunctionName   = $Group.Name
    $Selector       = $SelectorMap[$FunctionName]
    $Members        = @($Group.Group | Sort-Object -Stable -Property { if ($_.IsDefault -or ($Selector -and $_.Selector -eq $Selector.Default)) { 0 } else { 1 } }, { $_.Path })

    if ($Members.Count -gt 1 -and $Selector) {

        if ($Members | Where-Object { -not $_.Selector }) { throw "Every endpoint of [ $FunctionName ] needs a selector value" }
        if (-not ($Members | Where-Object { $_.Selector -eq $Selector.Default })) { throw "The default selector value of [ $FunctionName ] is not used by an endpoint" }
        $Signatures = @($Members | ForEach-Object { (@($_.Model.OrderedParameters | ForEach-Object { "$($_.Name)|$($_.In)|$($_.PsType)" }) -join ',') + "|$($_.Model.HasPaging)" } | Select-Object -Unique)
        if ($Signatures.Count -ne 1) { throw "The endpoints of the selector function [ $FunctionName ] do not have the same parameters" }

    }
    elseif ($Members.Count -gt 1) {

        if ($Members | Where-Object { -not $_.SetName }) { throw "Every endpoint of [ $FunctionName ] needs a parameter set name" }
        if (($Members.SetName | Select-Object -Unique).Count -ne $Members.Count) { throw "The parameter set names of [ $FunctionName ] are not unique" }
        if (@($Members | Where-Object IsDefault).Count -ne 1) { throw "The combined function [ $FunctionName ] needs exactly one default parameter set" }
        if (($Members.Method | Select-Object -Unique).Count -gt 1) { throw "The endpoints of [ $FunctionName ] use different methods" }

    }
    else {
        $Members[0].SetName     = $null
        $Members[0].Switch      = $null
        $Members[0].Selector    = $null
        $Selector               = $null
    }

    if ($FunctionName -in $Reserved) { throw "The function name [ $FunctionName ] is already used by a private function" }

    # A single write endpoint with a flat body can also send the body as a whole with -Data
    $DataSet = ($Members.Count -eq 1) -and $Members[0].Model.FlatBody

    $Units.Add([PSCustomObject]@{
        Function    = $FunctionName
        Method      = $Members[0].Method
        Category    = $Members[0].Category
        IsWrite     = $Members[0].IsWrite
        Selector    = $Selector
        DataSet     = $DataSet
        BodySetName = if ($DataSet -and $BodyParameterSetMap.ContainsKey($FunctionName)) { $BodyParameterSetMap[$FunctionName].SetName } else { 'Parameters' }
        RequireField= $DataSet -and $BodyParameterSetMap.ContainsKey($FunctionName) -and [bool]$BodyParameterSetMap[$FunctionName].RequireField
        Members     =@($Members | ForEach-Object { [PSCustomObject]@{ Endpoint = $_; Model = $_.Model; SetName = $_.SetName; Switch = $_.Switch; Selector = $_.Selector; IsDefault = $_.IsDefault } })
        Aliases     = @($FunctionAliasMap[$FunctionName] | Where-Object { $_ })
    })

}

$Units = @(Get-OrdinalSorted -Items @($Units) -Key { "$($_.Category)|$($_.Function)" })

#EndRegion  [ Combine Endpoints ]

#Region     [ Generate Functions ]

Write-Verbose " - (4/5) - $(Get-Date -Format MM-dd-HH:mm) - Generating [ $($Units.Count) ] functions"

if ($PSCmdlet.ShouldProcess($PublicPath, 'Prepare the public function folder')) {
    if (-not (Test-Path -Path $PublicPath)) { New-Item -Path $PublicPath -ItemType Directory > $null }
}

$GeneratedFiles = [System.Collections.Generic.List[string]]::new()

foreach ($Unit in $Units) {

    $FunctionName   = $Unit.Function
    $Members        = $Unit.Members
    $Selector       = $Unit.Selector
    $IsSelector     = [bool]$Selector
    $Merged         = ($Members.Count -gt 1) -and -not $IsSelector
    $AllModels      = @($Members.Model)
    $DefaultMember  = $Members[0]

    $AllNames       = @($AllModels.OrderedParameters.Name)
    $PagedMembers   = @($Members | Where-Object { $_.Model.HasPaging })
    $AnyPaging      = $PagedMembers.Count -gt 0
    $AnyHeader      = [bool]($AllModels | Where-Object { $_.HeaderParameters.Count })
    $AnyBody        = [bool]($AllModels | Where-Object { $_.BodyParameters.Count })

    $SelectorValues = @()
    if ($IsSelector) {
        $SelectorValues = @($Members.Selector)
        if ($Selector.All) { $SelectorValues = @('All') + $SelectorValues }
    }

    # The members whose parameters are declared, a selector function declares the parameters of one endpoint
    $DeclaredMembers = if ($IsSelector) { @($DefaultMember) } else { @($Members) }

    #Region     [ Help ]

    $Help = [System.Collections.Generic.List[string]]::new()
    $Help.Add('<#')
    $Help.Add('    .SYNOPSIS')
    $Help.Add((Format-HelpBlock -Text (($Members | ForEach-Object { if ($_.Endpoint.Summary) { $_.Endpoint.Summary.TrimEnd('.') } else { "Calls the $($_.Endpoint.Method) method of the $($_.Endpoint.Path) endpoint" } } | Select-Object -Unique) -join ' / ')))
    $Help.Add('')
    $Help.Add('    .DESCRIPTION')

    foreach ($Member in $Members) {

        $Endpoint       = $Member.Endpoint
        $Summary        = if ($Endpoint.Summary) { $Endpoint.Summary } else { "Calls the $($Endpoint.Path) endpoint" }
        $Description    = ConvertTo-HelpText -Text $Endpoint.Operation.description

        $SetPrefix = if ($IsSelector) { "-$($Selector.Parameter) $($Member.Selector) - " }
                     elseif ($Merged -and $Member.Switch) { "Parameter set [ $($Member.SetName) ] (-$($Member.Switch)) - " }
                     elseif ($Merged) { "Parameter set [ $($Member.SetName) ] - " }
                     else { '' }
        $Help.Add((Format-HelpBlock -Text "${SetPrefix}The $FunctionName cmdlet invokes the $($Endpoint.Method) method of the $($Endpoint.Path) endpoint ($($Summary.TrimEnd('.')))"))
        $Help.Add('')
        if ($Description) {
            $Help.Add((Format-HelpBlock -Text $Description))
            $Help.Add('')
        }

        if ($Endpoint.Operation.deprecated -eq $true -or $Endpoint.Operation.summary -match 'DEPRECATED') {
            $Help.Add('        This endpoint is deprecated and may be removed in a future API version')
            $Help.Add('')
        }

    }

    if ($DescriptionMap.ContainsKey($FunctionName)) {
        $Help.Add((Format-HelpBlock -Text $DescriptionMap[$FunctionName]))
        $Help.Add('')
    }

    if ($Unit.IsWrite) {
        $Help.Add('        This is a write function. It changes data in APITCG. Use -WhatIf to see the request without sending it')
    }
    else { $Help.RemoveAt($Help.Count - 1) }

    $Documented = @{}
    foreach ($Member in $DeclaredMembers) {
        foreach ($Parameter in $Member.Model.OrderedParameters) {

            if ($Documented.ContainsKey($Parameter.Name)) { continue }
            $Documented[$Parameter.Name] = $true

            $Help.Add('')
            $Help.Add("    .PARAMETER $($Parameter.Name)")
            $ParameterText = $Parameter.Description
            if ($Parameter.In -eq 'data' -and $Unit.DataSet) { $ParameterText = "Defines the whole request body. Accepts a hashtable, an object, or a JSON string`n`nUsed instead of the other body parameters" }
            $Help.Add((Format-HelpBlock -Text $ParameterText))

            if ($Parameter.Completer.Count -gt 0) {
                $Help.Add('')
                $Help.Add('        Any value is accepted so that new values keep working, tab completion suggests the known values:')
                $Help.Add("        $(($Parameter.Completer | ForEach-Object { "'$_'" }) -join ', ')")
            }

            if ($Parameter.Enum.Count -gt 0 -and $Parameter.Enum.Count -le 25) {
                $Help.Add('')
                $Help.Add('        Allowed values:')
                $Help.Add("        $(($Parameter.Enum | ForEach-Object { "'$_'" }) -join ', ')")
            }
            elseif ($Parameter.Enum.Count -gt 25) {
                $Help.Add('')
                $Help.Add("        Allowed values: $($Parameter.Enum.Count) values are accepted, use tab completion to view them")
            }

            if ($Parameter.PsType -like '*[[]]' -and $Parameter.In -ne 'body') {
                $Help.Add('')
                $Help.Add('        Accepts multiple values which are sent to the API as a comma separated list')
            }

        }
    }

    if ($Unit.DataSet) {
        $Help.Add('')
        $Help.Add('    .PARAMETER Data')
        $Help.Add('        Defines the whole request body. Accepts a hashtable, an object, or a JSON string')
        $Help.Add('')
        $Help.Add('        Used instead of the other body parameters')
    }

    if ($IsSelector) {
        $Help.Add('')
        $Help.Add("    .PARAMETER $($Selector.Parameter)")
        $Help.Add("        $($Selector.Help)")
        $Help.Add('')
        foreach ($Member in $Members) { $Help.Add("        $($Member.Selector) = $($Member.Endpoint.Method) $($Member.Endpoint.Path)") }
        if ($Selector.All) { $Help.Add('        All = every endpoint above, the results are returned one after the other') }
        $Help.Add('')
        $Help.Add("        Default value: $($Selector.Default)")
    }

    foreach ($Member in ($Members | Where-Object { $_.Switch -and -not $IsSelector })) {
        $Help.Add('')
        $Help.Add("    .PARAMETER $($Member.Switch)")
        $Help.Add("        Uses the $($Member.Endpoint.Method) $($Member.Endpoint.Path) endpoint ($($Member.Endpoint.Summary.TrimEnd('.')))")
        if ($Member.IsDefault) {
            $Help.Add('')
            $Help.Add('        This is the default, the switch is optional')
        }
    }

    if ($AnyPaging) {
        $Help.Add('')
        $Help.Add('    .PARAMETER AllResults')
        $Help.Add('        Returns all items from the endpoint by requesting every page of the results')
        if ($PagedMembers | Where-Object { $_.Model.HasCursor }) {
            $Help.Add('')
            $Help.Add('        The results are paged with a cursor (sorted by _id, using the afterId parameter), which is the recommended way to copy a large part of the catalog')
            $Help.Add('        -SortBy & -SortOrder can not be used with a different value than _id & asc. The first request starts at -AfterId (default 0), or at -Page when it is used')
        }
        $Help.Add('')
        $Help.Add('        Each request counts against the monthly request quota of the API key, up to 100 items are returned per request')
    }

    $Help.Add('')
    $Help.Add('    .PARAMETER Raw')
    $Help.Add('        Returns the full API response (success, data, total, & fallback) instead of only the data')

    foreach ($Member in $Members) {

        $Endpoint   = $Member.Endpoint
        $Model      = $Member.Model

        $MandatorySplat = ($Model.OrderedParameters | Where-Object Mandatory | ForEach-Object {
            if ($_.In -eq 'data') { "-Data $(if ($ExampleDataMap.ContainsKey($FunctionName)) { $ExampleDataMap[$FunctionName] } else { '@{}' })" }
            elseif ($_.PsType -like '*[[]]' -and -not $_.Enum) { "-$($_.Name) $(Get-SampleValue -Parameter $_), $(Get-SampleValue -Parameter $_)" }
            else { "-$($_.Name) $(Get-SampleValue -Parameter $_)" }
        }) -join ' '

        $SelectText = if ($IsSelector -and $Member.Selector -ne $Selector.Default) { "-$($Selector.Parameter) $($Member.Selector)" }
                      elseif ($Member.Switch -and -not $Member.IsDefault) { "-$($Member.Switch)" }
                      else { '' }

        $FieldText   = if ($Unit.RequireField) { $BodyParameterSetMap[$FunctionName].Example } else { '' }
        $BaseCommand = (@($FunctionName, $MandatorySplat, $SelectText, $FieldText) | Where-Object { $_ }) -join ' '

        $Help.Add('')
        $Help.Add('    .EXAMPLE')
        $Help.Add("        $BaseCommand$(if ($Endpoint.IsWrite) { ' -WhatIf' })")
        $Help.Add('')

        if ($Endpoint.IsWrite)      { $Help.Add("        Shows the $($Endpoint.Method) request to the $($Endpoint.Path) endpoint without sending it") }
        else                        { $Help.Add("        Returns the result of the $($Endpoint.Path) endpoint") }

        if ($Unit.DataSet) {
            $Help.Add('')
            $Help.Add('    .EXAMPLE')
            $DataSample = if ($ExampleDataMap.ContainsKey($FunctionName)) { $ExampleDataMap[$FunctionName] } else { '$Body' }
            $Help.Add("        $(@($FunctionName, (($Model.PathParameters | ForEach-Object { "-$($_.Name) $(Get-SampleValue -Parameter $_)" }) -join ' ')) -join ' ' -replace '\s+$', '') -Data $DataSample -WhatIf")
            $Help.Add('')
            $Help.Add("        Shows the $($Endpoint.Method) request with the request body defined in $(if ($DataSample -eq '$Body') { '$Body' } else { 'the -Data parameter' }) without sending it")
        }

        $PagingCommand = (@($BaseCommand, $PagingExampleArgumentMap[$FunctionName]) | Where-Object { $_ }) -join ' '

        if ($Model.HasPage -and $Model.HasLimit) {
            $Help.Add('')
            $Help.Add('    .EXAMPLE')
            $Help.Add("        $PagingCommand -Page 2 -Limit 10")
            $Help.Add('')
            $Help.Add("        Returns the second page of 10 items from the $($Endpoint.Path) endpoint")
        }

        if ($Model.HasPaging) {
            $Help.Add('')
            $Help.Add('    .EXAMPLE')
            $Help.Add("        $PagingCommand -AllResults")
            $Help.Add('')
            $Help.Add("        Returns every item from the $($Endpoint.Path) endpoint by requesting every page of the results$(if ($Model.HasCursor) { ' with a cursor' })")
        }

    }

    foreach ($Example in @($ExtraExampleMap[$FunctionName])) {
        if (-not $Example) { continue }
        $Help.Add('')
        $Help.Add('    .EXAMPLE')
        $Help.Add("        $($Example.Code)")
        $Help.Add('')
        $Help.Add("        $($Example.Text)")
    }

    if ($IsSelector -and $Selector.All) {
        $AllSplat = ($DefaultMember.Model.OrderedParameters | Where-Object Mandatory | ForEach-Object { "-$($_.Name) $(Get-SampleValue -Parameter $_)" }) -join ' '
        $Help.Add('')
        $Help.Add('    .EXAMPLE')
        $Help.Add("        $((@($FunctionName, $AllSplat) | Where-Object { $_ }) -join ' ') -$($Selector.Parameter) All")
        $Help.Add('')
        $Help.Add('        Returns the results of every endpoint of the function, one after the other')
    }

    $Help.Add('')
    $Help.Add('    .NOTES')

    foreach ($Member in $Members) {
        $Help.Add("        Endpoint : $($Member.Endpoint.Method) $($Member.Endpoint.Path)")
    }

    $Help.Add('')
    $Help.Add('    .LINK')
    $Help.Add("        $GithubPageUri/site/$($Unit.Category)/$FunctionName.html")
    $Help.Add('#>')

    #EndRegion  [ Help ]

    #Region     [ Code ]

    $DefaultSetName = if ($Merged) { $DefaultMember.SetName } elseif ($Unit.DataSet) { $Unit.BodySetName } else { $null }

    $Binding = @()
    if ($DefaultSetName) { $Binding += "DefaultParameterSetName = '$DefaultSetName'" }
    if ($Unit.IsWrite) { $Binding += 'SupportsShouldProcess = $true'; $Binding += "ConfirmImpact = 'High'" }

    $Code = [System.Collections.Generic.List[string]]::new()
    $Code.Add("function $FunctionName {")
    foreach ($Line in $Help) { $Code.Add($Line) }
    $Code.Add('')
    $Code.Add("    [CmdletBinding($($Binding -join ', '))]")
    if ($Unit.Aliases.Count) { $Code.Add("    [Alias($(($Unit.Aliases | ForEach-Object { "'$_'" }) -join ', '))]") }
    $Code.Add('    param (')

    $ParamLines = [System.Collections.Generic.List[string]]::new()

    # A parameter that is in more than one parameter set is only declared once
    $Declared = [ordered]@{}
    foreach ($Member in $DeclaredMembers) {
        $Position = 0
        foreach ($Parameter in $Member.Model.OrderedParameters) {
            $Key = $Parameter.Name.ToLowerInvariant()
            if (-not $Declared.Contains($Key)) { $Declared[$Key] = [System.Collections.Generic.List[object]]::new() }
            $Declared[$Key].Add([PSCustomObject]@{ Member = $Member; Parameter = $Parameter; Position = $(if ($Parameter.In -eq 'path') { $Position++; $Position - 1 }) })
        }
    }

    # Path parameters are listed first
    # The keys are sorted, sorting the values would unroll the entry lists of parameters that are in more than one parameter set
    $OrderedKeys = @($Declared.Keys | Sort-Object -Stable -Property { if ($Declared[$_] | Where-Object { $_.Parameter.In -eq 'path' }) { 0 } else { 1 } })

    foreach ($Key in $OrderedKeys) {

        $Entries = $Declared[$Key]
        $First  = $Entries[0].Parameter
        $Lines  = [System.Collections.Generic.List[string]]::new()

        if (($Entries.Parameter.PsType | Select-Object -Unique).Count -gt 1) {
            throw "The parameter [ $($First.Name) ] of [ $FunctionName ] uses different types in its parameter sets"
        }

        foreach ($Entry in $Entries) {

            # A flat body function has the 'Parameters' (or $BodyParameterSetMap) & 'Data' parameter sets, body parameters are only in the first set
            $SetNames = if ($Merged) { @($Entry.Member.SetName) }
                        elseif ($Unit.DataSet -and $Entry.Parameter.In -eq 'body') { @($Unit.BodySetName) }
                        elseif ($Unit.DataSet) { @($Unit.BodySetName, 'Data') }
                        else { @('') }

            foreach ($SetName in $SetNames) {

                $SetText = if ($SetName) { ", ParameterSetName = '$SetName'" } else { '' }

                if ($Entry.Parameter.In -eq 'path') {
                    $Lines.Add("        [Parameter(Mandatory = `$true, Position = $($Entry.Position), ValueFromPipelineByPropertyName = `$true$SetText)]")
                }
                elseif ($Entry.Parameter.In -eq 'data') {
                    $Lines.Add("        [Parameter(Mandatory = `$true, ValueFromPipeline = `$true$SetText)]")
                }
                else {
                    $Lines.Add("        [Parameter(Mandatory = `$$($Entry.Parameter.Mandatory.ToString().ToLower())$SetText)]")
                }

            }

        }

        $ParameterAliases = [System.Collections.Generic.List[string]]::new()

        $PathEntry = $Entries | Where-Object { $_.Parameter.In -eq 'path' } | Select-Object -First 1
        if ($PathEntry -and $PathEntry.Member.Model.PathParameters.Count -eq 1) {
            # Lets the items returned by another function be piped in by their uid or id property
            $PathParameter = $PathEntry.Parameter
            if ($PathParameter.ApiName -match '(?i).uid$' -and -not ($AllNames | Where-Object { $_ -ieq 'uid' })) { $ParameterAliases.Add("'Uid'") }
            elseif ($PathParameter.ApiName -match '(?i)[^u]id$' -and -not ($AllNames | Where-Object { $_ -ieq 'id' })) { $ParameterAliases.Add("'Id'") }
        }
        if ($First.ApiName -and $First.Name -ine $First.ApiName) { $ParameterAliases.Add("'$($First.ApiName)'") }
        foreach ($Alias in @($ParameterAliasMap["$FunctionName|$($First.Name)"] | Where-Object { $_ })) { $ParameterAliases.Add("'$Alias'") }
        if ($ParameterAliases.Count) { $Lines.Add("        [Alias($($ParameterAliases -join ', '))]") }

        if ($PathEntry) { $Lines.Add('        [ValidateNotNullOrEmpty()]') }
        elseif ($Entries | Where-Object { $_.Parameter.Mandatory -and $_.Parameter.PsType -in '[string]', '[string[]]' }) { $Lines.Add('        [ValidateNotNullOrEmpty()]') }

        if ($First.Enum.Count -gt 0) { $Lines.Add("        [ValidateSet($(($First.Enum | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ', '))]") }
        if ($First.Range) { $Lines.Add("        [ValidateRange($($First.Range[0]), $($First.Range[1]))]") }

        if ($First.Completer.Count -gt 0) {
            # The values are suggested but not validated, new values keep working without a new version of the module
            $CompleterList = ($First.Completer | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ', '
            $Lines.Add('        [ArgumentCompleter({')
            $Lines.Add('            # The word to complete is the third argument of a completer (command name, parameter name, word to complete, command ast, bound parameters)')
            $Lines.Add("            `$Values = @($CompleterList)")
            $Lines.Add('            $Word = "$($args[2])".Trim("''", ''"'')')
            $Lines.Add('            $Values | Where-Object { $_ -like "$Word*" } | ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, ''ParameterValue'', $_) }')
            $Lines.Add('        })]')
        }

        $Lines.Add("        $($First.PsType)`$$($First.Name)")
        $ParamLines.Add(($Lines -join "`n"))

    }

    if ($Unit.DataSet) {
        $ParamLines.Add("        [Parameter(Mandatory = `$true, ValueFromPipeline = `$true, ParameterSetName = 'Data')]`n        [object]`$Data")
    }

    if ($IsSelector) {
        $ParamLines.Add("        [Parameter(Mandatory = `$false)]`n        [ValidateSet($(($SelectorValues | ForEach-Object { "'$_'" }) -join ', '))]`n        [string]`$$($Selector.Parameter) = '$($Selector.Default)'")
    }

    foreach ($Member in ($Members | Where-Object { $_.Switch -and -not $IsSelector })) {
        $ParamLines.Add("        [Parameter(Mandatory = `$$((-not $Member.IsDefault).ToString().ToLower()), ParameterSetName = '$($Member.SetName)')]`n        [switch]`$$($Member.Switch)")
    }

    if ($AnyPaging) {
        $Lines = foreach ($PagedMember in ($PagedMembers | Where-Object { $_ -in $DeclaredMembers })) {
            $SetText = if ($Merged) { ", ParameterSetName = '$($PagedMember.SetName)'" } else { '' }
            "        [Parameter(Mandatory = `$false$SetText)]"
        }
        $ParamLines.Add((@($Lines) + '        [switch]$AllResults') -join "`n")
    }

    $ParamLines.Add("        [Parameter(Mandatory = `$false)]`n        [switch]`$Raw")

    $Code.Add(($ParamLines -join ",`n`n"))
    $Code.Add('    )')
    $Code.Add('')
    $Code.Add('    begin {')
    $Code.Add('')
    $Code.Add('        $FunctionName   = $MyInvocation.InvocationName')
    $Code.Add('        $ParameterName  = $FunctionName + ''_Parameters'' -replace ''-'',''_''')
    $Code.Add('')
    $Code.Add('    }')
    $Code.Add('')
    $Code.Add('    process {')
    $Code.Add('')
    $Code.Add('        Write-Verbose "[ $FunctionName ] - Running the [ $($PSCmdlet.ParameterSetName) ] parameterSet"')
    $Code.Add('')

    if ($AnyHeader) { $Code.Add('        $RequestHeaders = @{}') }
    if ($AnyBody)   { $Code.Add('        $HasData = $false'); $Code.Add('        $RequestData = @{}') }
    if ($AnyHeader -or $AnyBody) { $Code.Add('') }

    $SwitchNames = @($Members | Where-Object { $_.Switch -and -not $IsSelector } | ForEach-Object { $_.Switch })

    if ($IsSelector) {

        # Every endpoint of a selector function has the same parameters, only the path is different
        $Code.Add("        `$ResourceUris = switch (`$$($Selector.Parameter)) {")
        if ($Selector.All) {
            $AllPaths = ($Members | ForEach-Object { "`"$((Get-MemberCode -Member $_ -Pad '')[0] -replace '^\$ResourceUri = "', '' -replace '"$', '')`"" }) -join ', '
            $Code.Add("            'All' { $AllPaths }")
        }
        foreach ($Member in $Members) {
            $UriLine = (Get-MemberCode -Member $Member -Pad '')[0] -replace '^\$ResourceUri = ', ''
            $Code.Add("            '$($Member.Selector)' { $UriLine }")
        }
        $Code.Add('        }')
        foreach ($Line in (Get-MemberCode -Member $DefaultMember -Pad '        ' -ExtraExclude @($Selector.Parameter) | Select-Object -Skip 1)) { $Code.Add($Line) }

    }
    elseif ($Merged) {

        $Code.Add('        switch ($PSCmdlet.ParameterSetName) {')
        foreach ($Member in $Members) {
            $Code.Add("            '$($Member.SetName)' {")
            foreach ($Line in (Get-MemberCode -Member $Member -Pad '                ' -ExtraExclude $SwitchNames)) { $Code.Add($Line) }
            $Code.Add('            }')
        }
        $Code.Add('        }')

    }
    else {
        foreach ($Line in (Get-MemberCode -Member $Members[0] -Pad '        ' -DataSet $Unit.DataSet -RequireField $Unit.RequireField)) { $Code.Add($Line) }
    }

    $InvokePad = if ($IsSelector) { '            ' } else { '        ' }

    $Code.Add('')
    if ($IsSelector) {
        $Code.Add('        foreach ($ResourceUri in $ResourceUris) {')
        $Code.Add('')
    }
    $Code.Add("$InvokePad`$InvokeParams = @{")
    $KeyWidth = if ($PagedMembers | Where-Object { $_.Model.HasCursor }) { 12 } else { 11 }
    $Code.Add("$InvokePad    $('Method'.PadRight($KeyWidth)) = '$($Unit.Method)'")
    $Code.Add("$InvokePad    $('ResourceURI'.PadRight($KeyWidth)) = `$ResourceUri")
    $Code.Add("$InvokePad    $('UriFilter'.PadRight($KeyWidth)) = `$UriParameters")
    if ($AnyPaging) { $Code.Add("$InvokePad    $('AllResults'.PadRight($KeyWidth)) = `$AllResults") }
    if ($PagedMembers | Where-Object { $_.Model.HasCursor }) { $Code.Add("$InvokePad    $('CursorPaging'.PadRight($KeyWidth)) = `$true") }
    $Code.Add("$InvokePad    $('Raw'.PadRight($KeyWidth)) = `$Raw")
    $Code.Add("$InvokePad}")
    if ($AnyHeader) { $Code.Add("${InvokePad}if (`$RequestHeaders.Count) { `$InvokeParams.Headers = `$RequestHeaders }") }
    if ($AnyBody)   { $Code.Add("${InvokePad}if (`$HasData) { `$InvokeParams.Data = `$RequestData }") }

    $Code.Add('')
    $Code.Add("${InvokePad}Set-Variable -Name `$ParameterName -Value `$InvokeParams -Scope Global -Force -Confirm:`$false -WhatIf:`$false")
    $Code.Add('')

    if ($Unit.IsWrite) {
        $Code.Add("${InvokePad}if (`$PSCmdlet.ShouldProcess(`$ResourceUri, `"`$FunctionName ($($Unit.Method))`")) {")
        $Code.Add("$InvokePad    Invoke-$($Prefix)Request @InvokeParams")
        $Code.Add("$InvokePad}")
    }
    else {
        $Code.Add("${InvokePad}Invoke-$($Prefix)Request @InvokeParams")
    }

    if ($IsSelector) {
        $Code.Add('')
        $Code.Add('        }')
    }

    $Code.Add('')
    $Code.Add('    }')
    $Code.Add('')
    $Code.Add('    end {}')
    $Code.Add('')
    $Code.Add('}')

    #EndRegion  [ Code ]

    $FolderPath = Join-Path -Path $PublicPath -ChildPath $Unit.Category
    $FilePath   = Join-Path -Path $FolderPath -ChildPath "$FunctionName.ps1"

    if ($PSCmdlet.ShouldProcess($FilePath, 'Create public function')) {
        if (-not (Test-Path -Path $FolderPath)) { New-Item -Path $FolderPath -ItemType Directory > $null }
        [System.IO.File]::WriteAllText($FilePath, (($Code -join "`n") + "`n"), $Utf8NoBom)
    }

    $GeneratedFiles.Add($FilePath)

}

# Nothing is deleted. Files that are no longer generated (such as functions of an older spec) are moved to the archive folder
# because ModuleBuilder would add every file in the Public folder to the built module
$GeneratedSet = [System.Collections.Generic.HashSet[string]]::new([string[]]@($GeneratedFiles), [System.StringComparer]::OrdinalIgnoreCase)
$StaleFiles   = @(Get-ChildItem -Path $PublicPath -Recurse -File -ErrorAction SilentlyContinue | Where-Object { -not $GeneratedSet.Contains($_.FullName) })

foreach ($StaleFile in $StaleFiles) {

    $ArchiveFile = Join-Path -Path $ArchivePath -ChildPath $StaleFile.FullName.Substring($ModulePath.Length + 1)

    if ($PSCmdlet.ShouldProcess($StaleFile.FullName, "Move to [ $ArchiveFile ]")) {
        New-Item -Path (Split-Path -Path $ArchiveFile -Parent) -ItemType Directory -Force > $null
        Move-Item -Path $StaleFile.FullName -Destination $ArchiveFile -Force
    }

}

# Folders that are empty after the stale files were moved are removed
if ($StaleFiles.Count -and -not $WhatIfPreference) {
    Get-ChildItem -Path $PublicPath -Directory -Recurse | Sort-Object -Property { $_.FullName.Length } -Descending | Where-Object { -not (Get-ChildItem -Path $_.FullName -Force) } | Remove-Item -Force
}

if ($StaleFiles.Count) { Write-Verbose " -       - Moved [ $($StaleFiles.Count) ] files that are no longer generated to [ $ArchivePath ]" }

#EndRegion  [ Generate Functions ]

#Region     [ Manifest & CSV ]

Write-Verbose " - (5/5) - $(Get-Date -Format MM-dd-HH:mm) - Updating module manifest & endpoints.csv"

$ModuleFileEntries = @(
    foreach ($File in $PrivateFiles) { 'Private/' + (($File.FullName.Substring($ModulePath.Length + 1)) -replace '^Private[\\/]', '' -replace '\\', '/') }
    foreach ($File in (Get-OrdinalSorted -Items @($GeneratedFiles) -Key { $_ -replace '\\', '/' })) { 'Public/' + (($File.Substring($PublicPath.Length + 1)) -replace '\\', '/') }
)

$NestedModules      = ($ModuleFileEntries | ForEach-Object { "                    '$_'" }) -join ",`n"
$ExportedFunctions  = (@(Get-OrdinalSorted -Items @((@($PrivateFunctions.Name) + @($Units.Function) | Select-Object -Unique))) | ForEach-Object { "        '$_'" }) -join ",`n"

$PrivateAliases = foreach ($File in $PrivateFiles) {
    $Ast = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$null, [ref]$null)
    $Defined = $Ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }
    foreach ($Function in $Defined) {
        foreach ($Attribute in $Function.Body.ParamBlock.Attributes | Where-Object { $_.TypeName.Name -eq 'Alias' }) {
            foreach ($Argument in $Attribute.PositionalArguments) { $Argument.Value }
        }
    }
}

$AllAliases         = @(@($PrivateAliases) + @($Units.Aliases) | Where-Object { $_ } | Select-Object -Unique)
$ExportedAliases    = if ($AllAliases.Count) { "@(`n" + ((@(Get-OrdinalSorted -Items $AllAliases) | ForEach-Object { "        '$_'" }) -join ",`n") + "`n    )" } else { '@()' }

if ($PSCmdlet.ShouldProcess($ManifestPath, 'Update NestedModules, FunctionsToExport, & AliasesToExport')) {

    $Manifest = [System.IO.File]::ReadAllText($ManifestPath)

    $Manifest = [regex]::Replace($Manifest, '(?s)    NestedModules = .*?(?=\r?\n\r?\n    # Functions to export)', "    NestedModules = @(`n$NestedModules`n    )")
    $Manifest = [regex]::Replace($Manifest, '(?s)    FunctionsToExport = .*?(?=\r?\n\r?\n    # Cmdlets to export)', "    FunctionsToExport = @(`n$ExportedFunctions`n    )")
    $Manifest = [regex]::Replace($Manifest, '(?s)    AliasesToExport = .*?(?=\r?\n\r?\n    # List of all modules)', "    AliasesToExport = $ExportedAliases")

    [System.IO.File]::WriteAllText($ManifestPath, $Manifest, $Utf8NoBom)

}

# endpoints.csv
$CsvRows = [System.Collections.Generic.List[object]]::new()

foreach ($Function in (Get-OrdinalSorted -Items @($PrivateFunctions) -Key { $_.File.FullName -replace '\\', '/' })) {

    $Method = switch -Regex ($Function.Name) {
        '^(Get|Test|Invoke|ConvertTo|Import)-'          { 'GET' }
        '^Remove-'                                      { 'DELETE' }
        default                                         { 'PUT' }
    }

    $CsvRows.Add([PSCustomObject]@{ Category = 'Internal'; EndpointUri = ''; Method = $Method; Function = $Function.Name; Example = 'N/A'; Complete = 'Yes'; Notes = '' })

}

$UnitLookup = @{}
foreach ($Unit in $Units) { foreach ($Member in $Unit.Members) { $UnitLookup["$($Member.Endpoint.Method) $($Member.Endpoint.Path)"] = [PSCustomObject]@{ Unit = $Unit; Member = $Member } } }

foreach ($Endpoint in (Get-OrdinalSorted -Items @($Endpoints) -Key { "$($_.Path)`t$(@('GET','POST','PUT','PATCH','DELETE').IndexOf($_.Method))" })) {

    $Lookup = $UnitLookup["$($Endpoint.Method) $($Endpoint.Path)"]
    $Notes  = [System.Collections.Generic.List[string]]::new()

    if ($Lookup.Unit.Selector) { $Notes.Add("Selector $($Lookup.Unit.Selector.Parameter)=$($Lookup.Member.Selector)") }
    elseif ($Lookup.Member.SetName) { $Notes.Add("Parameter set $($Lookup.Member.SetName)") }
    if ($Lookup.Member.Switch -and -not $Lookup.Unit.Selector) { $Notes.Add("Switch $($Lookup.Member.Switch)$(if ($Lookup.Member.IsDefault) { ' (default)' })") }
    if ($Endpoint.Model.HasPaging) { $Notes.Add('Paged') }
    if ($Endpoint.Model.HasCursor) { $Notes.Add('Cursor') }
    if ($Endpoint.Operation.deprecated -eq $true) { $Notes.Add('Deprecated') }
    if ($Endpoint.IsWrite) { $Notes.Add('Write') }

    $Example = if ($ExampleMap.ContainsKey($Endpoint.Function)) { $ExampleMap[$Endpoint.Function] } else { '' }

    $CsvRows.Add([PSCustomObject]@{ Category = $Endpoint.Category; EndpointUri = $Endpoint.Path; Method = $Endpoint.Method; Function = $Endpoint.Function; Example = $Example; Complete = 'Yes'; Notes = ($Notes -join '; ') })

}

# HEAD endpoints only check if an item exists & are tracked without a function
foreach ($Endpoint in (Get-OrdinalSorted -Items @($HeadEndpoints) -Key { $_.Path })) {
    $CsvRows.Add([PSCustomObject]@{ Category = $Endpoint.Category; EndpointUri = $Endpoint.Path; Method = $Endpoint.Method; Function = ''; Example = ''; Complete = 'No'; Notes = 'Not generated' })
}

if ($PSCmdlet.ShouldProcess($CsvPath, 'Update endpoints.csv')) {
    # Written with LF line endings on every platform so that the generated file is identical on Windows, Linux, & macOS
    $CsvText = (@($CsvRows | ConvertTo-Csv -NoTypeInformation -UseQuotes AsNeeded) -join "`n") + "`n"
    [System.IO.File]::WriteAllText($CsvPath, $CsvText, $Utf8NoBom)
}

#EndRegion  [ Manifest & CSV ]

Write-Verbose ''
Write-Verbose "END - $(Get-Date -Format yyyy-MM-dd-HH:mm)"
Write-Verbose ''

$TimeToComplete = New-TimeSpan -Start $StartDate -End (Get-Date)
Write-Verbose 'Time to complete'
Write-Verbose ($TimeToComplete | Select-Object * -ExcludeProperty Ticks,Total*,Milli* | Out-String)

$MergedCount    = @($Units | Where-Object { $_.Members.Count -gt 1 }).Count
$WriteCount     = @($Units | Where-Object IsWrite).Count

Write-Output "Generated [ $($Units.Count) ] functions ([ $WriteCount ] write, [ $MergedCount ] combined) across [ $(($Units.Category | Select-Object -Unique).Count) ] categories, tracked [ $($Endpoints.Count) ] endpoints"
