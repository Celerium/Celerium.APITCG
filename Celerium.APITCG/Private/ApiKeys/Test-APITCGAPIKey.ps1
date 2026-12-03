function Test-APITCGAPIKey {
<#
    .SYNOPSIS
        Test the APITCG API key

    .DESCRIPTION
        The Test-APITCGAPIKey cmdlet tests the base URI & API key that
        are defined by the Add-APITCGBaseURI & Add-APITCGAPIKey cmdlets

        Helpful when needing to validate general functionality or when using
        deployment tools

        The test makes a single GET request to the /api/tcgs?limit=1 endpoint. A successful
        request counts as 1 request against the monthly request quota of the API key (Free plan = 1,000
        requests per month), failed requests do not count

        A 200 status code means the base URI & API key are valid. A 401 status code means
        the API key was not accepted. The rate limit of the response is part of the result

    .PARAMETER BaseUri
        Define the base URI for the APITCG API connection

        By default the value used is the one defined by the
        Add-APITCGBaseURI function

    .EXAMPLE
        Test-APITCGAPIKey

        Tests the base URI & API key that are defined by the
        Add-APITCGBaseURI & Add-APITCGAPIKey cmdlets

    .EXAMPLE
        Test-APITCGAPIKey -BaseUri https://apitcg.gateway.example.org

        Tests the defined base URI & the API key that was defined by
        the Add-APITCGAPIKey cmdlet

        The full test uri in this example is:
            https://apitcg.gateway.example.org/api/tcgs?limit=1

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Test-APITCGAPIKey.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Test')]
    Param (
        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$BaseUri = $APITCGModuleBaseUri
    )

    begin { $ResourceUri = '/api/tcgs?limit=1' }

    process {

        $ApiKey = Get-APITCGAPIKey -WarningAction SilentlyContinue

        if ([bool]$BaseUri -eq $false -or [bool]$ApiKey -eq $false) {
            Write-Error "The BaseUri and or API key are not set. Please run the Add-APITCGAPIKey & Add-APITCGBaseURI cmdlets before running this function"
            return
        }

        $BaseUri    = $BaseUri.TrimEnd('/')
        $TargetUri  = $BaseUri + $ResourceUri
        Write-Verbose "Testing the API key against [ $TargetUri ]"

        # Windows PowerShell does not always negotiate TLS 1.2 by default
        if ($PSEdition -eq 'Desktop') {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        }

        $RestOutput = $null

        try {

            $Headers = @{
                'x-api-key'     = (Get-APITCGAPIKey -AsPlainText -WarningAction SilentlyContinue)
                'Accept'        = 'application/json'
            }

            $Parameters = @{
                'Method'            = 'GET'
                'Uri'               = $TargetUri
                'Headers'           = $Headers
                'UseBasicParsing'   = $true
            }
            if ($APITCGModuleUserAgent) { $Parameters['UserAgent'] = $APITCGModuleUserAgent }

            $RestOutput = Invoke-WebRequest @Parameters -ErrorAction Stop

        }
        catch {

            $StatusCode = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { $null }

            # Windows PowerShell exposes StatusDescription, PowerShell Core exposes ReasonPhrase
            $Description = if ($null -eq $_.Exception.Response) { $null }
                           elseif ($PSEdition -eq 'Desktop') { $_.Exception.Response.StatusDescription }
                           else { $_.Exception.Response.ReasonPhrase }

            $ErrorRateLimit = if ($_.Exception.Response) { ConvertTo-APITCGRateLimit -Headers $_.Exception.Response.Headers }
            if ($ErrorRateLimit) { Set-Variable -Name 'APITCGModuleRateLimit' -Value $ErrorRateLimit -Scope Global -Force }

            [PSCustomObject]@{
                Method              = 'GET'
                StatusCode          = $StatusCode
                StatusDescription   = $Description
                Message             = $_.Exception.Message
                URI                 = $TargetUri
            }

        }
        finally {
            $Headers    = $null
            $ApiKey     = $null
        }

        if ($RestOutput) {

            $RateLimit = ConvertTo-APITCGRateLimit -Headers $RestOutput.Headers
            if ($RateLimit) { Set-Variable -Name 'APITCGModuleRateLimit' -Value $RateLimit -Scope Global -Force }

            [PSCustomObject]@{
                StatusCode          = [int]$RestOutput.StatusCode
                StatusDescription   = $RestOutput.StatusDescription
                URI                 = $TargetUri
                RateLimit           = $RateLimit
            }

        }

    }

    end {}

}
