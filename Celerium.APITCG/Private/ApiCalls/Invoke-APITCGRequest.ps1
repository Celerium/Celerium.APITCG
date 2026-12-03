function Invoke-APITCGRequest {
<#
    .SYNOPSIS
        Makes an API request to the APITCG API

    .DESCRIPTION
        The Invoke-APITCGRequest cmdlet invokes an API request to the APITCG API

        This is an internal function that is used by all public functions

        Every request is authenticated with the API key (Add-APITCGAPIKey) which is sent in the
        x-api-key header. The API key is stored as a SecureString & is only decrypted when the request
        is sent. The API key is never written to the Invoke_APITCGRequest_Parameters debug variable

        APITCG wraps its lists in { success, data, total, fallback }. By default only the data of a
        response is returned. Use -Raw to return the full response. Responses that are not wrapped,
        such as the health check & the price history (a plain array), are returned as is

        Rate limit headers (RateLimit & RateLimit-Policy) of every response, successful or not, are saved in
        the $APITCGModuleRateLimit variable (see Get-APITCGRateLimit)

        Failed requests are handled as follows:
            401         The API key is missing or invalid
            404         The resource was not found
            400         The message of the API is returned
            429         A monthly quota error (Request limit reached for this month) is never retried
                        Any other 429 error waits for the Retry-After header and tries again
            502-504     GET requests are retried with an exponential backoff (up to 3 attempts), as are network errors

        Requests that are not GET requests are write requests. Write requests are never retried and
        support -WhatIf

    .PARAMETER Method
        Defines the type of API method to use

        Allowed values:
        'GET', 'POST', 'PUT', 'PATCH', 'DELETE'

    .PARAMETER ResourceURI
        Defines the resource uri (url) path to use when creating the API call, such as /api/products

        The path is appended to the base URI defined by Add-APITCGBaseURI

    .PARAMETER UriFilter
        Hashtable of query string parameters to append to the resource uri

        Arrays are sent as comma separated lists, dates are converted to UTC,
        and booleans are sent as lowercase true\false values

    .PARAMETER MultiValueParameter
        Defines the names of the UriFilter keys that must be sent as repeated
        key\value pairs instead of a comma separated list

    .PARAMETER Headers
        Hashtable of additional request headers

        The x-api-key header cannot be overwritten

    .PARAMETER Data
        Optional object to send as the JSON request body

        A string is sent as is and must already be JSON, any other object is converted to JSON

    .PARAMETER AllResults
        Returns all items from an endpoint by requesting every page of the results

        Ignored for write requests

        By default the page & limit parameters are used (page mode). The first page is the page of the UriFilter
        (default 1), the limit is the limit of the UriFilter (default 100) & paging stops when a page is empty,
        is not full, or when the total number of items was collected

    .PARAMETER CursorPaging
        Uses cursor paging for -AllResults instead of page numbers

        The results are sorted by _id (sortBy=_id & sortOrder=asc), the first request uses the afterId of the UriFilter
        (default 0) & each next request uses the _id of the last item as afterId. Paging stops when a page is empty or
        is not full. A different sortBy or sortOrder in the UriFilter is not allowed

        Cursor paging is the recommended way to copy a large part of a catalog. It is ignored when the UriFilter has a
        page parameter

    .PARAMETER Raw
        Returns the full API response (success, data, total, & fallback) instead of only the data

        With -AllResults a response is returned with all of the items in the data property & the total number of items

    .EXAMPLE
        Invoke-APITCGRequest -Method GET -ResourceURI '/api/tcgs' -UriFilter @{ limit = 10 }

        Invoke a rest method against the defined resource using the provided query parameters

    .EXAMPLE
        Invoke-APITCGRequest -ResourceURI '/api/products' -UriFilter @{ tcg = 'one-piece' } -AllResults -CursorPaging

        Returns every One Piece product by requesting every page of the results with a cursor

    .EXAMPLE
        Invoke-APITCGRequest -Method POST -ResourceURI '/api/products' -Data @{ name = 'Example' } -WhatIf

        Shows the write request without sending it

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Invoke-APITCGRequest.html
#>

    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'None')]
    param (
        [Parameter()]
        [ValidateSet('GET', 'POST', 'PUT', 'PATCH', 'DELETE')]
        [string]$Method = 'GET',

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ResourceURI,

        [Parameter()]
        [hashtable]$UriFilter,

        [Parameter()]
        [string[]]$MultiValueParameter,

        [Parameter()]
        [hashtable]$Headers,

        [Parameter()]
        $Data,

        [Parameter()]
        [switch]$AllResults,

        [Parameter()]
        [switch]$CursorPaging,

        [Parameter()]
        [switch]$Raw
    )

    begin {

        $FunctionName   = $MyInvocation.InvocationName
        $ParameterName  = $FunctionName + '_Parameters' -replace '-','_'

        $IsWrite        = $Method -ne 'GET'
        $PageResults    = $AllResults -and -not $IsWrite

        $ResourceURI    = '/' + $ResourceURI.TrimStart('/')

        $BaseUri    = Get-APITCGBaseURI -WarningAction SilentlyContinue
        $ApiKey     = Get-APITCGAPIKey -WarningAction SilentlyContinue

        if (-not $BaseUri) {
            throw "No base uri found, please run Add-APITCGBaseURI to continue"
        }

        # The health check (/) is the only endpoint that does not need an API key
        if ($ResourceURI -ne '/' -and -not $ApiKey) {
            throw "No API key found, please run Add-APITCGAPIKey to continue"
        }
        $ApiKey = $null

        # Windows PowerShell does not always negotiate TLS 1.2 by default
        if ($PSEdition -eq 'Desktop') {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        }

        $RetryMax = 3

        function Test-WrappedResponse {
            # Lists are returned as { success, data, total, fallback }
            param ($Response)

            if ($Response -is [System.Collections.IDictionary]) {
                $Names = @($Response.Keys)
                return (($Names -ccontains 'success') -and ($Names -ccontains 'data'))
            }

            if ($Response -is [System.Management.Automation.PSCustomObject]) {
                $Names = @($Response.PSObject.Properties.Name)
                return (($Names -ccontains 'success') -and ($Names -ccontains 'data'))
            }

            return $false
        }

        function Get-RequestHeader {
            $RequestHeaders = @{}

            foreach ($Key in $Headers.Keys) {
                # The API key can not be replaced by the caller
                if ("$Key" -ieq 'x-api-key') { Write-Verbose "[ $FunctionName ] - The x-api-key header can not be overwritten, it was skipped"; continue }
                $RequestHeaders[$Key] = $Headers[$Key]
            }

            $RequestHeaders['Accept'] = 'application/json'

            # The API key is decrypted just before the request is sent
            if ($ResourceURI -ne '/') {
                $PlainKey = Get-APITCGAPIKey -AsPlainText -WarningAction SilentlyContinue
                $RequestHeaders['x-api-key'] = $PlainKey
                $PlainKey = $null
            }

            return $RequestHeaders
        }

        function ConvertFrom-ResponseContent {
            param ([string]$Content, [string]$ContentType)

            $Parsed = $null

            if ($ContentType -match 'json' -or $Content.TrimStart() -match '^[\{\[]') {

                if ($Content.Trim()) {
                    try { $Parsed = $Content | ConvertFrom-Json -ErrorAction Stop }
                    catch {
                        # An object with property names that only differ by case (Number & number) can only be read as a dictionary
                        if ($PSVersionTable.PSVersion.Major -ge 7) {
                            $Parsed = $Content | ConvertFrom-Json -AsHashtable -ErrorAction Stop
                        }
                        else {
                            Add-Type -AssemblyName System.Web.Extensions
                            $Serializer                 = New-Object -TypeName System.Web.Script.Serialization.JavaScriptSerializer
                            $Serializer.MaxJsonLength   = [int]::MaxValue
                            $Serializer.RecursionLimit  = 1000
                            try { $Parsed = $Serializer.DeserializeObject($Content) }
                            catch { throw "Invoke-APITCGRequest : Unable to read the response of [ $ResourceURI ] - $($_.Exception.Message)" }
                        }
                    }
                }

                # An array with zero or one item is not returned as an array when it is converted from JSON
                if ($Content.TrimStart().StartsWith('[')) { $Parsed = @($Parsed | Where-Object { $null -ne $_ }) }

            }
            elseif ($Content.Trim()) { $Parsed = $Content }

            if ($null -eq $Parsed) { $Parsed = [PSCustomObject]@{} }

            return ,$Parsed
        }

        function Save-RateLimit {
            param ($ResponseHeaders)

            $RateLimit = ConvertTo-APITCGRateLimit -Headers $ResponseHeaders
            if ($RateLimit) { Set-Variable -Name 'APITCGModuleRateLimit' -Value $RateLimit -Scope Global -Force -Confirm:$false -WhatIf:$false }

            return $RateLimit
        }

        function Send-WebRequest {
            # Sends one request, GET requests are tried again when the error is temporary
            param ([hashtable]$InvokeParams)

            $Attempt = 0

            while ($true) {

                $Attempt++

                try {
                    return (Invoke-WebRequest @InvokeParams)
                }
                catch {

                    $ErrorRecord    = $_
                    $Response       = $ErrorRecord.Exception.Response
                    $StatusCode     = $null
                    $RetryAfter     = $null
                    $RateLimit      = $null
                    $Body           = $null

                    if ($Response) {

                        if ($null -ne $Response.StatusCode) { $StatusCode = [int]$Response.StatusCode }

                        $RateLimit = Save-RateLimit -ResponseHeaders $Response.Headers

                        $RetryAfterText = Get-APITCGResponseHeader -Headers $Response.Headers -Name 'Retry-After'
                        if ($RetryAfterText) {
                            $Seconds = 0
                            $RetryDate = [datetime]::MinValue
                            if ([int]::TryParse($RetryAfterText.Trim(), [ref]$Seconds)) { $RetryAfter = $Seconds }
                            elseif ([datetime]::TryParse($RetryAfterText, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$RetryDate)) {
                                $RetryAfter = [int][Math]::Ceiling(($RetryDate - [datetime]::UtcNow).TotalSeconds)
                            }
                        }

                    }

                    # PowerShell 7+ provides the response body as the error details, Windows PowerShell only provides the response stream
                    if ($ErrorRecord.ErrorDetails -and $ErrorRecord.ErrorDetails.Message) { $Body = $ErrorRecord.ErrorDetails.Message }
                    elseif ($Response -and $Response.PSObject.Methods.Match('GetResponseStream').Count -gt 0) {
                        try {
                            $Stream = $Response.GetResponseStream()
                            if ($Stream.CanSeek) { $Stream.Position = 0 }
                            $Reader = [System.IO.StreamReader]::new($Stream, [System.Text.Encoding]::UTF8)
                            $Body   = $Reader.ReadToEnd()
                            $Reader.Dispose()
                        }
                        catch { Write-Verbose "[ $FunctionName ] - Unable to read the error response body" }
                    }

                    # Prefer the error detail returned by the API
                    $Detail = $null
                    if ($Body) {
                        try {
                            $ApiError = $Body | ConvertFrom-Json -ErrorAction Stop
                            if ($ApiError.error)        { $Detail = "$($ApiError.error)" }
                            elseif ($ApiError.message)  { $Detail = "$($ApiError.message)" }
                            else                        { $Detail = $Body.Trim() }
                        }
                        catch { $Detail = $Body.Trim() }
                    }
                    if (-not $Detail) { $Detail = $ErrorRecord.Exception.Message }

                    # The monthly quota of the API key is used up, trying again does not help
                    $QuotaReached = ($StatusCode -eq 429) -and ($Detail -match '(?i)limit reached for this month')

                    # A write request is never sent again because it could be applied twice
                    $Retryable = (-not $IsWrite) -and (-not $QuotaReached) -and ( ( $null -eq $StatusCode ) -or ( $StatusCode -in 429, 502, 503, 504 ) )

                    if (-not $Retryable) {
                        Write-Warning 'The [ Invoke_APITCGRequest_Parameters & CmdletName_Parameters ] variables can provide extra details'
                        if ($QuotaReached) {
                            throw "Invoke-APITCGRequest : [ 429 ] The monthly request quota of the API key is used up, requests work again on the 1st of the month at 00:00 (America/Santiago) - $Detail - [ $ResourceURI ]"
                        }
                        switch ($StatusCode) {
                            401     { throw "Invoke-APITCGRequest : [ 401 ] Unauthorized, verify the API key (Add-APITCGAPIKey) - $Detail - [ $ResourceURI ]" }
                            404     { throw "Invoke-APITCGRequest : [ 404 ] Not found - $Detail - [ $ResourceURI ]" }
                            400     { throw "Invoke-APITCGRequest : [ 400 ] Bad request - $Detail - [ $ResourceURI ]" }
                            default { throw "Invoke-APITCGRequest : [ $StatusCode ] $Detail - [ $ResourceURI ]" }
                        }
                    }

                    if ($Attempt -ge $RetryMax) {
                        throw "Invoke-APITCGRequest : Maximum retry attempts reached [ $Attempt/$RetryMax ] - [ $StatusCode ] $Detail - [ $ResourceURI ]"
                    }

                    $WaitTime = [Math]::Min( [Math]::Pow(2, $Attempt) + (Get-Random -Minimum 0 -Maximum 5), 60 )
                    if ($StatusCode -eq 429) {
                        if ($RetryAfter)                                        { $WaitTime = $RetryAfter }
                        elseif ($RateLimit -and $RateLimit.ResetSeconds)        { $WaitTime = $RateLimit.ResetSeconds }
                        $WaitTime = [Math]::Max($WaitTime, 1)
                    }
                    $WaitTime = [int][Math]::Min($WaitTime, 120)

                    $StatusText = if ($null -ne $StatusCode) { $StatusCode } else { 'network' }
                    Write-Warning "Invoke-APITCGRequest : [ $StatusText ] Retrying request [ $ResourceURI ] in [ $WaitTime ] seconds - Attempt [ $Attempt/$RetryMax ]"
                    Start-Sleep -Seconds $WaitTime

                }

            }

        }

    }

    process {

        Write-Verbose "[ $FunctionName ] - Running the [ $($PSCmdlet.ParameterSetName) ] parameterSet"

        if ($IsWrite -and -not $PSCmdlet.ShouldProcess("$BaseUri$ResourceURI", "$FunctionName ($Method)")) { return }

        # The caller's hashtable is never changed
        $Query = @{}
        foreach ($Key in $UriFilter.Keys) { $Query[$Key] = $UriFilter[$Key] }

        $CursorMode = $PageResults -and $CursorPaging -and -not $Query.ContainsKey('page')

        if ($PageResults) {

            if ($CursorMode) {

                if ($Query.ContainsKey('sortBy') -and "$($Query['sortBy'])" -ne '_id') {
                    throw "Invoke-APITCGRequest : Cursor paging (-AllResults) requires sorting by _id, remove the sortBy value [ $($Query['sortBy']) ] - [ $ResourceURI ]"
                }
                if ($Query.ContainsKey('sortOrder') -and "$($Query['sortOrder'])" -ne 'asc') {
                    throw "Invoke-APITCGRequest : Cursor paging (-AllResults) requires the ascending sort order, remove the sortOrder value [ $($Query['sortOrder']) ] - [ $ResourceURI ]"
                }

                $Query['sortBy']    = '_id'
                $Query['sortOrder'] = 'asc'
                if (-not $Query.ContainsKey('afterId')) { $Query['afterId'] = 0 }

            }
            elseif (-not $Query.ContainsKey('page')) { $Query['page'] = 1 }

            if (-not $Query.ContainsKey('limit')) { $Query['limit'] = 100 }

        }

        $Body = $null
        $Json = $null
        if ($PSBoundParameters.ContainsKey('Data') -and $null -ne $Data) {
            $Json = if ($Data -is [string]) { $Data } else { ConvertTo-Json -InputObject $Data -Depth $APITCGModuleJSONConversionDepth -Compress }
            # Sent as UTF-8 bytes, Windows PowerShell would otherwise encode a string body as ISO-8859-1
            $Body = [System.Text.Encoding]::UTF8.GetBytes($Json)
        }

        $Collected      = [System.Collections.Generic.List[object]]::new()
        $LastResponse   = $null
        $Wrapped        = $false
        $Total          = $null
        $PageCount      = 0
        $MorePages      = $false

        do {

            $PageCount++

            $QueryString    = ConvertTo-APITCGQueryString -UriFilter $Query -MultiValueParameter $MultiValueParameter
            $TargetUri      = $BaseUri + $ResourceURI
            if ($QueryString) { $TargetUri = $TargetUri + '?' + $QueryString }

            $InvokeParams = @{
                Method          = $Method
                Uri             = $TargetUri
                Headers         = (Get-RequestHeader)
                UseBasicParsing = $true
                ErrorAction     = 'Stop'
            }

            if ($APITCGModuleUserAgent) { $InvokeParams.UserAgent = $APITCGModuleUserAgent }
            if ($IsWrite) { $InvokeParams.ContentType = 'application/json; charset=utf-8' }
            if ($null -ne $Body) { $InvokeParams.Body = $Body }

            # Keeps the API key out of the debug variable
            $DebugParams = @{} + $InvokeParams
            $DebugParams.Headers = @{} + $InvokeParams.Headers
            if ($DebugParams.Headers.ContainsKey('x-api-key')) { $DebugParams.Headers['x-api-key'] = '*******' }
            if ($null -ne $Body) { $DebugParams.Body = $Json }
            Set-Variable -Name $ParameterName -Value $DebugParams -Scope Global -Force -Confirm:$false -WhatIf:$false

            $WebResponse = Send-WebRequest -InvokeParams $InvokeParams
            $InvokeParams.Headers = $null

            $LastRateLimit = Save-RateLimit -ResponseHeaders $WebResponse.Headers

            $Bytes          = $WebResponse.RawContentStream.ToArray()
            $ContentType    = Get-APITCGResponseHeader -Headers $WebResponse.Headers -Name 'Content-Type'

            # Windows PowerShell decodes responses without a charset as ISO-8859-1
            $Content = [System.Text.Encoding]::UTF8.GetString($Bytes)

            $Response       = ConvertFrom-ResponseContent -Content $Content -ContentType "$ContentType"
            $LastResponse   = $Response
            $Wrapped        = Test-WrappedResponse -Response $Response
            $MorePages      = $false

            if ($PageResults -and $Wrapped) {

                $Items = @($Response.data | Where-Object { $null -ne $_ })
                foreach ($Item in $Items) { $Collected.Add($Item) }

                $Total  = $Response.total
                $Limit  = [int]$Query['limit']

                Write-Verbose "[ $FunctionName ] - Processing page [ $PageCount ] with [ $($Items.Count) ] items"

                if ($null -ne $Total) {
                    $Percent = if ([long]$Total -gt 0) { [int][Math]::Min(100, [Math]::Floor(100 * $Collected.Count / [long]$Total)) } else { 100 }
                    Write-Progress -Activity "APITCG - $ResourceURI" -Status "Page $PageCount - $($Collected.Count) of $Total items" -PercentComplete $Percent
                }
                else { Write-Progress -Activity "APITCG - $ResourceURI" -Status "Page $PageCount - $($Collected.Count) items" }

                if ($Items.Count -eq 0 -or $Items.Count -lt $Limit) { $MorePages = $false }
                elseif ($PageCount -ge 10000) {
                    Write-Warning "Invoke-APITCGRequest : Stopped after [ $PageCount ] pages, the results are incomplete - [ $ResourceURI ]"
                }
                elseif ($CursorMode) {

                    $LastId = $Items[$Items.Count - 1]._id
                    if ($null -eq $LastId) { throw "Invoke-APITCGRequest : The last item of page [ $PageCount ] does not have an _id, cursor paging is not possible - [ $ResourceURI ]" }

                    $Query['afterId']   = $LastId
                    $MorePages          = $true

                }
                elseif ($null -ne $Total -and $Collected.Count -ge [long]$Total) { $MorePages = $false }
                else {
                    $Query['page']  = [int]$Query['page'] + 1
                    $MorePages      = $true
                }

                # Waits for the next window instead of using the last request & receiving a 429 error
                if ($MorePages -and $LastRateLimit -and $null -ne $LastRateLimit.Remaining -and $LastRateLimit.Remaining -le 1 -and $LastRateLimit.ResetSeconds) {
                    $WaitTime = [int][Math]::Min([Math]::Max($LastRateLimit.ResetSeconds, 1), 120)
                    Write-Verbose "[ $FunctionName ] - Rate limit almost used, waiting [ $WaitTime ] seconds"
                    Start-Sleep -Seconds $WaitTime
                }

            }

        } while ($MorePages)

        if ($PageResults -and $Wrapped) {

            Write-Progress -Activity "APITCG - $ResourceURI" -Completed

            if ($Raw) {
                return [PSCustomObject]@{
                    success = $true
                    total   = if ($null -ne $Total) { $Total } else { $Collected.Count }
                    data    = $Collected.ToArray()
                }
            }

            return $Collected.ToArray()

        }

        if ($Raw) { return $LastResponse }

        if (Test-WrappedResponse -Response $LastResponse) { return $LastResponse.data }

        return $LastResponse

    }

    end {}

}
