function Export-APITCGModuleSettings {
<#
    .SYNOPSIS
        Exports the APITCG BaseURI, API key, & JSON configuration information to file

    .DESCRIPTION
        The Export-APITCGModuleSettings cmdlet exports the APITCG BaseURI, API key, & JSON configuration information to file

        Making use of PowerShell's System.Security.SecureString type, exporting module settings encrypts your API key in a format
        that can only be unencrypted with the your Windows account as this encryption is tied to your user principal
        This means that you cannot copy your configuration file to another computer or user account and expect it to work

        On Linux & macOS the SecureString is NOT encrypted, it is recommended to use the APITCG_BASE_URI &
        APITCG_API_KEY environment variables or a secret store instead

    .PARAMETER APITCGConfigPath
        Define the location to store the APITCG configuration file

        By default the configuration file is stored in the following location:
            $env:USERPROFILE\Celerium.APITCG

    .PARAMETER APITCGConfigFile
        Define the name of the APITCG configuration file

        By default the configuration file is named:
            config.psd1

    .EXAMPLE
        Export-APITCGModuleSettings

        Validates that the BaseURI, API key, and JSON depth are set then exports their values
        to the current user's APITCG configuration file located at:
            $env:USERPROFILE\Celerium.APITCG\config.psd1

    .EXAMPLE
        Export-APITCGModuleSettings -APITCGConfigPath C:\Celerium.APITCG -APITCGConfigFile MyConfig.psd1

        Validates that the BaseURI, API key, and JSON depth are set then exports their values
        to the current user's APITCG configuration file located at:
            C:\Celerium.APITCG\MyConfig.psd1

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Export-APITCGModuleSettings.html
#>

    [CmdletBinding(DefaultParameterSetName = 'Set')]
    Param (
        [Parameter()]
        [Alias('APITCGConfPath')]
        [string]$APITCGConfigPath = $(Join-Path -Path $home -ChildPath $(if ($IsWindows -or $PSEdition -eq 'Desktop') {"Celerium.APITCG"}else{".Celerium.APITCG"}) ),

        [Parameter()]
        [Alias('APITCGConfFile')]
        [string]$APITCGConfigFile = 'config.psd1'
    )

    begin {}

    process {

        if ($IsWindows -or $PSEdition -eq 'Desktop') {
            Write-Verbose "Secrets are stored using the Windows Data Protection API (DPAPI)"
        }
        else {
            Write-Warning "DPAPI provides user context encryption in Windows but NOT in other operating systems like Linux or UNIX. It is recommended to use the APITCG_BASE_URI & APITCG_API_KEY environment variables or a more secure & cross-platform storage method"
        }

        $APITCGConfig = Join-Path -Path $APITCGConfigPath -ChildPath $APITCGConfigFile

        $GlobalModuleVariables = @('APITCGModuleBaseUri', 'APITCGModuleApiKey', 'APITCGModuleJSONConversionDepth')

        $MissingVariables = foreach ($GlobalVariable in $GlobalModuleVariables) {
            if (-not (Get-Variable -Name $GlobalVariable -ErrorAction SilentlyContinue)) { $GlobalVariable }
        }

        if ($MissingVariables) {
            throw "Failed to export APITCG Module settings, the required module variables [ $($MissingVariables -join ', ') ] are not set"
        }

        $SecureString = $APITCGModuleApiKey | ConvertFrom-SecureString

        if ($IsWindows -or $PSEdition -eq 'Desktop') {
            New-Item -Path $APITCGConfigPath -ItemType Directory -Force | ForEach-Object { $_.Attributes = $_.Attributes -bor "Hidden" }
        }
        else {
            New-Item -Path $APITCGConfigPath -ItemType Directory -Force > $null
        }

@"
@{
    APITCGModuleBaseUri             = '$($APITCGModuleBaseUri -replace "'","''")'
    APITCGModuleApiKey              = '$SecureString'
    APITCGModuleJSONConversionDepth = '$APITCGModuleJSONConversionDepth'
}
"@ | Out-File -FilePath $APITCGConfig -Force

    }

    end {}

}
