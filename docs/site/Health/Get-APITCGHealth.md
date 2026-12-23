---
document type: cmdlet
external help file: Celerium.APITCG-Help.xml
grand_parent: Health
HelpUri: https://celerium.github.io/Celerium.APITCG/site/Health/Get-APITCGHealth.html
Locale: en-US
Module Name: Celerium.APITCG
parent: GET
PlatyPS schema version: 2024-05-01
title: Get-APITCGHealth
---

# Get-APITCGHealth

## SYNOPSIS

Health check

## SYNTAX

### __AllParameterSets

```
Get-APITCGHealth [-Raw] [<CommonParameters>]
```

## ALIASES

This cmdlet has the following aliases,
  - None

## DESCRIPTION

The Get-APITCGHealth cmdlet invokes the GET method of the / endpoint (Health check)

Checks that the API is up and returns version information.

The health check does not need an API key

## EXAMPLES

### EXAMPLE 1

```powershell
Get-APITCGHealth
```

Returns the result of the / endpoint

## PARAMETERS

### -Raw

Returns the full API response (success, data, total, & fallback) instead of only the data

```yaml
Type: System.Management.Automation.SwitchParameter
DefaultValue: False
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: Named
  IsRequired: false
  ValueFromPipeline: false
  ValueFromPipelineByPropertyName: false
  ValueFromRemainingArguments: false
DontShow: false
AcceptedValues: []
HelpMessage: ''
```

### CommonParameters

This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable,
-InformationAction, -InformationVariable, -OutBuffer, -OutVariable, -PipelineVariable,
-ProgressAction, -Verbose, -WarningAction, and -WarningVariable. For more information, see
[about_CommonParameters](https://go.microsoft.com/fwlink/?LinkID=113216).

## INPUTS

## OUTPUTS

## NOTES

Endpoint : GET /


## RELATED LINKS

- [https://celerium.github.io/Celerium.APITCG/site/Health/Get-APITCGHealth.html](https://celerium.github.io/Celerium.APITCG/site/Health/Get-APITCGHealth.html)
