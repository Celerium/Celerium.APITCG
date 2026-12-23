---
document type: cmdlet
external help file: Celerium.APITCG-Help.xml
grand_parent: Internal
HelpUri: https://celerium.github.io/Celerium.APITCG/site/Internal/ConvertTo-APITCGRateLimit.html
Locale: en-US
Module Name: Celerium.APITCG
parent: GET
PlatyPS schema version: 2024-05-01
title: ConvertTo-APITCGRateLimit
---

# ConvertTo-APITCGRateLimit

## SYNOPSIS

Converts the rate limit headers of a response into a rate limit object

## SYNTAX

### __AllParameterSets

```
ConvertTo-APITCGRateLimit [[-Headers] <Object>] [<CommonParameters>]
```

## ALIASES

This cmdlet has the following aliases,
  - None

## DESCRIPTION

The ConvertTo-APITCGRateLimit cmdlet reads the RateLimit & RateLimit-Policy headers that
the APITCG API returns with every response & converts them into an object

Each IP address can make 300 requests per minute

    RateLimit-Policy: 300;w=60
    RateLimit: limit=300, remaining=292, reset=28

$null is returned when the response does not have a RateLimit header

This is an internal helper function that is used by Invoke-APITCGRequest & Test-APITCGAPIKey

## EXAMPLES

### EXAMPLE 1

```powershell
ConvertTo-APITCGRateLimit -Headers $WebResponse.Headers
```

Returns an object with the Limit, Remaining, ResetSeconds, Policy, ResetAt, & RetrievedAt properties

## PARAMETERS

### -Headers

The headers object of a web response, both Windows PowerShell & PowerShell 7+ shapes are supported

```yaml
Type: System.Object
DefaultValue: ''
SupportsWildcards: false
Aliases: []
ParameterSets:
- Name: (All)
  Position: 0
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

### System.Management.Automation.PSObject

{{ Fill in the Description }}

## NOTES

N/A


## RELATED LINKS

- [https://celerium.github.io/Celerium.APITCG/site/Internal/ConvertTo-APITCGRateLimit.html](https://celerium.github.io/Celerium.APITCG/site/Internal/ConvertTo-APITCGRateLimit.html)
