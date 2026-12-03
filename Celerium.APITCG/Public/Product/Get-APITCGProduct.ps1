function Get-APITCGProduct {
<#
    .SYNOPSIS
        List products (cards, sealed, accessories) / Get a product by ID

    .DESCRIPTION
        Parameter set [ Index ] - The Get-APITCGProduct cmdlet invokes the GET method of the /api/products endpoint (List products (cards, sealed, accessories))

        Returns products with combinable filters. 'name' matches any part of the name; if nothing matches, a fuzzy fallback search kicks in and the response includes 'fallback: true'.

        The 'tcg' and 'set' references always come back as full documents - you do not need 'populate' for them.

        Examples

        - Search cards by name:

            GET /api/products?tcg=one-piece&name=luffy

        - Search Pokemon cards by their name in another language ('alias'):

            GET /api/products?tcg=pokemon&name=bramaluna

        - Search by card code:

            GET /api/products?code=OP03-070

        - Naruto Card Game cards already on the market (not the previews):

            GET /api/products?tcg=naruto-card-game&narutoStatus=released

        - Cards of a TCG with pagination and sorting:

            GET /api/products?tcg=pokemon&type=card&name=charizard&limit=50&page=2

        - Sealed products of a TCG (their description travels in 'attributes.Description'):

            GET /api/products?tcg=riftbound&type=sealed

        - The illustrator of a card is in 'attributes.Artist', when the game publishes it:

            GET /api/products?tcg=lorcana&type=card&name=elsa

        - Full catalog sync with the cursor (send the last '_id' as 'afterId'):

            GET /api/products?tcg=pokemon&sortBy=_id&sortOrder=asc&limit=100&afterId=0

        See Product attributes for what 'attributes' carries and Prices for 'markets'.

        Parameter set [ ById ] - The Get-APITCGProduct cmdlet invokes the GET method of the /api/products/{id} endpoint (Get a product by ID)

        Returns a product by its numeric (auto-incremental) '_id'.

        Use -AllResults to request every page of the results. Large result sets are paged with a cursor (sorted by _id, using the afterId parameter) which is the recommended way to copy a large part of the catalog. Use -UpdatedSince to only get the products that changed since your last sync. The items can be piped to Get-APITCGHistoryPrice

    .PARAMETER Type
        Filter by product type. The catalog currently holds 'card' and 'sealed' products.

        Allowed values:
        'card', 'sealed', 'accessory', 'other'

    .PARAMETER Tcg
        Filter by TCG (slug - see the list of available TCGs).

        Any value is accepted so that new values keep working, tab completion suggests the known values:
        'cardfight-vanguard', 'cyberpunk', 'digimon', 'dragon-ball-super-fusion-world', 'dragon-ball-super-masters', 'final-fantasy-tcg', 'flesh-and-blood', 'gundam', 'hololive', 'lorcana', 'magic', 'mitos-y-leyendas', 'my-little-pony-tcg', 'naruto-card-game', 'one-piece', 'palworld', 'pokemon', 'riftbound', 'star-wars-unlimited', 'union-arena', 'yugioh'

    .PARAMETER Set
        Filter by set: the set '_id' (e.g. 'one-piece-pillars-of-strength'), as returned by '/api/{tcg}/sets'.

    .PARAMETER Serie
        Filter by series (series ID). Series are not in use in the current catalog.

    .PARAMETER Name
        Search by name. It matches text ignoring case and uses a fuzzy fallback when there are no matches. For Pokemon, Magic, Yu-Gi-Oh! and searches across all games, it also searches alias, ignores accents and accepts words in any order.

    .PARAMETER Code
        Exact card code, case-sensitive (e.g. 'OP03-070').

    .PARAMETER UpdatedSince
        Only products updated since this date (ISO 8601). Combine it with 'afterId' to sync only what changed.

        The date is converted to UTC & sent in the format yyyy-MM-ddTHH:mm:ssZ

    .PARAMETER AfterId
        Cursor for full syncs: only products whose '_id' is greater than this value. Use it with 'sortBy=_id&sortOrder=asc' and send the last '_id' you received. In cursor mode 'total' comes back as 'null'. See Syncing the whole catalog.

    .PARAMETER NarutoStatus
        (Naruto Card Game) Only the cards in this state: 'released' (on the market), 'demo', 'artwork-preview' or 'announced'. Any other value returns '400'. See Naruto Card Game.

        Allowed values:
        'released', 'demo', 'artwork-preview', 'announced'

    .PARAMETER IncludeSuperseded
        (Naruto Card Game) Also list the previews already replaced by their market product ('catalogSupersededBy'), which are left out by default. Accepts 'true' or 'false'.

    .PARAMETER Populate
        Comma-separated references to include as full documents. Allowed values: 'tcg', 'set', 'serie'. 'tcg' and 'set' already come populated by default, so in practice you only need this for 'serie'.

        Allowed values:
        'tcg', 'set', 'serie'

    .PARAMETER Limit
        Maximum number of results to return (1-100).

        Default value: 25

    .PARAMETER Page
        Results page to show.

        Default value: 1

    .PARAMETER SortBy
        Field to sort the results by.

        Default value: name

    .PARAMETER SortOrder
        Sort direction.

        Default value: asc

        Allowed values:
        'asc', 'desc'

    .PARAMETER Id
        Numeric product ID.

    .PARAMETER AllResults
        Returns all items from the endpoint by requesting every page of the results

        The results are paged with a cursor (sorted by _id, using the afterId parameter), which is the recommended way to copy a large part of the catalog
        -SortBy & -SortOrder can not be used with a different value than _id & asc. The first request starts at -AfterId (default 0), or at -Page when it is used

        Each request counts against the monthly request quota of the API key, up to 100 items are returned per request

    .PARAMETER Raw
        Returns the full API response (success, data, total, & fallback) instead of only the data

    .EXAMPLE
        Get-APITCGProduct

        Returns the result of the /api/products endpoint

    .EXAMPLE
        Get-APITCGProduct -Tcg 'one-piece' -Type 'card' -Page 2 -Limit 10

        Returns the second page of 10 items from the /api/products endpoint

    .EXAMPLE
        Get-APITCGProduct -Tcg 'one-piece' -Type 'card' -AllResults

        Returns every item from the /api/products endpoint by requesting every page of the results with a cursor

    .EXAMPLE
        Get-APITCGProduct -Id 9804

        Returns the result of the /api/products/{id} endpoint

    .EXAMPLE
        Get-APITCGProduct -Tcg 'one-piece' -Name 'luffy'

        Searches the One Piece products for a name that contains luffy

    .EXAMPLE
        Get-APITCGProduct -Code 'OP03-070'

        Searches the products of every trading card game for the exact card code

    .EXAMPLE
        Get-APITCGProduct -Tcg 'naruto-card-game' -NarutoStatus 'released'

        Returns the Naruto Card Game cards that are on the market (not the previews)

    .EXAMPLE
        Get-APITCGProduct -UpdatedSince (Get-Date).AddDays(-7) -AllResults

        Returns every product that changed in the last 7 days, paged with a cursor

    .EXAMPLE
        Get-APITCGProduct -Tcg 'pokemon' -Name 'charizard' | Get-APITCGHistoryPrice -Limit 30

        Returns the last 30 price records of every Charizard product

    .NOTES
        Endpoint : GET /api/products
        Endpoint : GET /api/products/{id}

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Product/Get-APITCGProduct.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ById')]
        [Alias('_id')]
        [ValidateNotNullOrEmpty()]
        [long]$Id,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateSet('card', 'sealed', 'accessory', 'other')]
        [string]$Type,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ArgumentCompleter({
            # The word to complete is the third argument of a completer (command name, parameter name, word to complete, command ast, bound parameters)
            $Values = @('cardfight-vanguard', 'cyberpunk', 'digimon', 'dragon-ball-super-fusion-world', 'dragon-ball-super-masters', 'final-fantasy-tcg', 'flesh-and-blood', 'gundam', 'hololive', 'lorcana', 'magic', 'mitos-y-leyendas', 'my-little-pony-tcg', 'naruto-card-game', 'one-piece', 'palworld', 'pokemon', 'riftbound', 'star-wars-unlimited', 'union-arena', 'yugioh')
            $Word = "$($args[2])".Trim("'", '"')
            $Values | Where-Object { $_ -like "$Word*" } | ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_) }
        })]
        [string]$Tcg,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$Set,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$Serie,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$Name,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$Code,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [datetime]$UpdatedSince,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateRange(0, [long]::MaxValue)]
        [long]$AfterId,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateSet('released', 'demo', 'artwork-preview', 'announced')]
        [string]$NarutoStatus,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [switch]$IncludeSuperseded,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [ValidateSet('tcg', 'set', 'serie')]
        [string[]]$Populate,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateRange(1, 100)]
        [int]$Limit,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$Page,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$SortBy,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateSet('asc', 'desc')]
        [string]$SortOrder,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [switch]$AllResults,

        [Parameter(Mandatory = $false)]
        [switch]$Raw
    )

    begin {

        $FunctionName   = $MyInvocation.InvocationName
        $ParameterName  = $FunctionName + '_Parameters' -replace '-','_'

    }

    process {

        Write-Verbose "[ $FunctionName ] - Running the [ $($PSCmdlet.ParameterSetName) ] parameterSet"

        switch ($PSCmdlet.ParameterSetName) {
            'Index' {
                $ResourceUri = "/api/products"
                $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters
            }
            'ById' {
                $ResourceUri = "/api/products/$([System.Uri]::EscapeDataString($Id))"
                $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters -Exclude 'Id'
            }
        }

        $InvokeParams = @{
            Method       = 'GET'
            ResourceURI  = $ResourceUri
            UriFilter    = $UriParameters
            AllResults   = $AllResults
            CursorPaging = $true
            Raw          = $Raw
        }

        Set-Variable -Name $ParameterName -Value $InvokeParams -Scope Global -Force -Confirm:$false -WhatIf:$false

        Invoke-APITCGRequest @InvokeParams

    }

    end {}

}
