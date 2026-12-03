function Import-APITCGModuleSettings {
<#
    .SYNOPSIS
        Imports the APITCG BaseURI, API key, & JSON configuration information to the current session

    .DESCRIPTION
        The Import-APITCGModuleSettings cmdlet imports the APITCG BaseURI, API key, & JSON configuration
        information stored in the APITCG configuration file to the users current session

        By default the configuration file is stored in the following location:
            $env:USERPROFILE\Celerium.APITCG

        The settings are applied in the following order, later values replace earlier values:
            1. Defaults (the base URI https://api.apitcg.com, user agent, & JSON depth)
            2. The configuration file
            3. The APITCG_BASE_URI & APITCG_API_KEY environment variables

        No API request is made when the settings are imported

    .PARAMETER APITCGConfigPath
        Define the location to store the APITCG configuration file

        By default the configuration file is stored in the following location:
            $env:USERPROFILE\Celerium.APITCG

    .PARAMETER APITCGConfigFile
        Define the name of the APITCG configuration file

        By default the configuration file is named:
            config.psd1

    .EXAMPLE
        Import-APITCGModuleSettings

        Validates that the configuration file created with the Export-APITCGModuleSettings cmdlet exists
        then imports the stored data into the current users session

        The default location of the APITCG configuration file is:
            $env:USERPROFILE\Celerium.APITCG\config.psd1

    .EXAMPLE
        Import-APITCGModuleSettings -APITCGConfigPath C:\Celerium.APITCG -APITCGConfigFile MyConfig.psd1

        Validates that the configuration file created with the Export-APITCGModuleSettings cmdlet exists
        then imports the stored data into the current users session

        The location of the APITCG configuration file in this example is:
            C:\Celerium.APITCG\MyConfig.psd1

    .NOTES
        N/A

    .LINK
        https://celerium.github.io/Celerium.APITCG/site/Internal/Import-APITCGModuleSettings.html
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

    begin {

        $APITCGConfig = Join-Path -Path $APITCGConfigPath -ChildPath $APITCGConfigFile

        $ModuleVersion = if ($MyInvocation.MyCommand.Module -and $MyInvocation.MyCommand.Module.Version) { $MyInvocation.MyCommand.Module.Version.ToString() } else { '1.0.0' }

        switch ($PSVersionTable.PSEdition){
            'Core'      { $UserAgent = "Celerium.APITCG/$ModuleVersion - PowerShell/$($PSVersionTable.PSVersion) ($($PSVersionTable.Platform) $($PSVersionTable.OS))" }
            'Desktop'   { $UserAgent = "Celerium.APITCG/$ModuleVersion - WindowsPowerShell/$($PSVersionTable.PSVersion) ($($PSVersionTable.BuildVersion))" }
            default     { $UserAgent = "Celerium.APITCG/$ModuleVersion - PowerShell/$($PSVersionTable.PSVersion)" }
        }

    }

    process {

        Set-Variable -Name "APITCGModuleUserAgent"            -Value $UserAgent -Scope Global -Force
        Set-Variable -Name "APITCGModuleJSONConversionDepth"  -Value 100 -Scope Global -Force

        # The production host is used until the configuration file or an environment variable defines another base URI
        Add-APITCGBaseURI

        if (Test-Path -Path $APITCGConfig) {

            try {
                $TempConfig = Import-PowerShellDataFile -Path $APITCGConfig -ErrorAction Stop

                if ($TempConfig.APITCGModuleBaseUri) {
                    Add-APITCGBaseURI -BaseUri $TempConfig.APITCGModuleBaseUri
                }

                if ($TempConfig.APITCGModuleJSONConversionDepth) {
                    Set-Variable -Name "APITCGModuleJSONConversionDepth" -Value ([int]$TempConfig.APITCGModuleJSONConversionDepth) -Scope Global -Force
                }

                if ($TempConfig.APITCGModuleApiKey) {
                    $ApiKey = ConvertTo-SecureString $TempConfig.APITCGModuleApiKey
                    Set-Variable -Name "APITCGModuleApiKey"  -Value $ApiKey -Option ReadOnly -Scope Global -Force
                }

                Write-Verbose "Celerium.APITCG Module configuration loaded successfully from [ $APITCGConfig ]"
            }
            catch {
                Write-Warning "The Celerium.APITCG Module configuration at [ $APITCGConfig ] could not be loaded - $($_.Exception.Message)"
            }
            finally {
                Remove-Variable -Name "TempConfig" -ErrorAction SilentlyContinue
            }

        }
        else {
            Write-Verbose "No configuration file found at [ $APITCGConfig ] run Add-APITCGAPIKey to get started"
        }

        # Environment variables take precedence & are the recommended method for CI\CD, Linux, & macOS
        if ($env:APITCG_BASE_URI) {
            try { Add-APITCGBaseURI -BaseUri $env:APITCG_BASE_URI }
            catch { Write-Warning "The APITCG_BASE_URI environment variable is not valid - $($_.Exception.Message)" }
        }

        if ($env:APITCG_API_KEY) {
            Add-APITCGAPIKey -ApiKey $env:APITCG_API_KEY
        }

    }

    end {}

}
