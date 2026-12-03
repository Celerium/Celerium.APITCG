function Get-APITCGSet {
<#
    .SYNOPSIS
        List the sets of a TCG / Get a set by ID within a TCG

    .DESCRIPTION
        Parameter set [ Index ] - The Get-APITCGSet cmdlet invokes the GET method of the /api/{tcg}/sets endpoint (List the sets of a TCG)

        Returns all sets/expansions of the given TCG.

        Parameter set [ ById ] - The Get-APITCGSet cmdlet invokes the GET method of the /api/{tcg}/sets/{id} endpoint (Get a set by ID within a TCG)

        Returns a set by its '_id' within the given TCG.

        The list of sets is not paged

    .PARAMETER Tcg
        TCG slug (see the list of available TCGs in the introduction).

        Any value is accepted so that new values keep working, tab completion suggests the known values:
        'cardfight-vanguard', 'cyberpunk', 'digimon', 'dragon-ball-super-fusion-world', 'dragon-ball-super-masters', 'final-fantasy-tcg', 'flesh-and-blood', 'gundam', 'hololive', 'lorcana', 'magic', 'mitos-y-leyendas', 'my-little-pony-tcg', 'naruto-card-game', 'one-piece', 'palworld', 'pokemon', 'riftbound', 'star-wars-unlimited', 'union-arena', 'yugioh'

    .PARAMETER SortBy
        Field to sort the results by.

        Default value: name

    .PARAMETER SortOrder
        Sort direction.

        Default value: asc

        Allowed values:
        'asc', 'desc'

    .PARAMETER Populate
        If set to 'tcg', includes the full TCG document instead of just its ID.

        Allowed values:
        'tcg'

    .PARAMETER Id
        Set ID (composed slug).

    .PARAMETER Raw
        Returns the full API response (success, data, total, & fallback) instead of only the data

    .EXAMPLE
        Get-APITCGSet -Tcg 'one-piece'

        Returns the result of the /api/{tcg}/sets endpoint

    .EXAMPLE
        Get-APITCGSet -Tcg 'one-piece' -Id 'one-piece-pillars-of-strength'

        Returns the result of the /api/{tcg}/sets/{id} endpoint

    .NOTES
        Endpoint : GET /api/{tcg}/sets
        Endpoint : GET /api/{tcg}/sets/{id}

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Set/Get-APITCGSet.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Index')]
    param (
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'Index')]
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ById')]
        [ValidateNotNullOrEmpty()]
        [ArgumentCompleter({
            # The word to complete is the third argument of a completer (command name, parameter name, word to complete, command ast, bound parameters)
            $Values = @('cardfight-vanguard', 'cyberpunk', 'digimon', 'dragon-ball-super-fusion-world', 'dragon-ball-super-masters', 'final-fantasy-tcg', 'flesh-and-blood', 'gundam', 'hololive', 'lorcana', 'magic', 'mitos-y-leyendas', 'my-little-pony-tcg', 'naruto-card-game', 'one-piece', 'palworld', 'pokemon', 'riftbound', 'star-wars-unlimited', 'union-arena', 'yugioh')
            $Word = "$($args[2])".Trim("'", '"')
            $Values | Where-Object { $_ -like "$Word*" } | ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_) }
        })]
        [string]$Tcg,

        [Parameter(Mandatory = $true, Position = 1, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ById')]
        [Alias('_id')]
        [ValidateNotNullOrEmpty()]
        [string]$Id,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [string]$SortBy,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [ValidateSet('asc', 'desc')]
        [string]$SortOrder,

        [Parameter(Mandatory = $false, ParameterSetName = 'Index')]
        [Parameter(Mandatory = $false, ParameterSetName = 'ById')]
        [ValidateSet('tcg')]
        [string]$Populate,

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
                $ResourceUri = "/api/$([System.Uri]::EscapeDataString($Tcg))/sets"
                $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters -Exclude 'Tcg'
            }
            'ById' {
                $ResourceUri = "/api/$([System.Uri]::EscapeDataString($Tcg))/sets/$([System.Uri]::EscapeDataString($Id))"
                $UriParameters = Get-APITCGUriParameter -BoundParameter $PSBoundParameters -Exclude 'Tcg', 'Id'
            }
        }

        $InvokeParams = @{
            Method      = 'GET'
            ResourceURI = $ResourceUri
            UriFilter   = $UriParameters
            Raw         = $Raw
        }

        Set-Variable -Name $ParameterName -Value $InvokeParams -Scope Global -Force -Confirm:$false -WhatIf:$false

        Invoke-APITCGRequest @InvokeParams

    }

    end {}

}
