---
document type: module
Help Version: 1.0.0.0
HelpInfoUri: 
Locale: en-US
Module Guid: c126483f-bc9e-4f87-b39a-9b856edb8bfd
Module Name: Celerium.APITCG
PlatyPS schema version: 2024-05-01
title: Celerium.APITCG Module
parent: Home
---

# Celerium.APITCG Module

## Description

This module provides a PowerShell wrapper for the APITCG REST API (https://apitcg.com). Browse trading card games (Pokemon, Magic the Gathering, Yu-Gi-Oh!, One Piece, Lorcana, & more), their sets, products (cards, sealed, & accessories), market prices, & price history. Authentication uses a single API key that is stored as a SecureString. Responses are unwrapped automatically, -AllResults pages through large result sets, & the rate limit headers of the API are tracked

## Celerium.APITCG

### [Add-APITCGAPIKey](site/Internal/Add-APITCGAPIKey.md)

Sets the API key used to authenticate all API calls

### [Add-APITCGBaseURI](site/Internal/Add-APITCGBaseURI.md)

Sets the base URI for the APITCG API connection

### [ConvertTo-APITCGQueryString](site/Internal/ConvertTo-APITCGQueryString.md)

Converts uri filter parameters into a query string

### [ConvertTo-APITCGRateLimit](site/Internal/ConvertTo-APITCGRateLimit.md)

Converts the rate limit headers of a response into a rate limit object

### [Export-APITCGModuleSettings](site/Internal/Export-APITCGModuleSettings.md)

Exports the APITCG BaseURI, API key, & JSON configuration information to file

### [Get-APITCGAPIKey](site/Internal/Get-APITCGAPIKey.md)

Gets the APITCG API key

### [Get-APITCGBaseURI](site/Internal/Get-APITCGBaseURI.md)

Shows the APITCG base URI

### [Get-APITCGHealth](site/Health/Get-APITCGHealth.md)

Health check

### [Get-APITCGHistoryPrice](site/HistoryPrice/Get-APITCGHistoryPrice.md)

Price history of a product

### [Get-APITCGModuleSettings](site/Internal/Get-APITCGModuleSettings.md)

Gets the saved APITCG configuration settings

### [Get-APITCGProduct](site/Product/Get-APITCGProduct.md)

List products (cards, sealed, accessories) / Get a product by ID

### [Get-APITCGRateLimit](site/Internal/Get-APITCGRateLimit.md)

Gets the last rate limit observed by the module

### [Get-APITCGResponseHeader](site/Internal/Get-APITCGResponseHeader.md)

Gets the value of a header from the headers of a web response

### [Get-APITCGSet](site/Set/Get-APITCGSet.md)

List the sets of a TCG / Get a set by ID within a TCG

### [Get-APITCGTcg](site/TCG/Get-APITCGTcg.md)

List all TCGs / Get a TCG by ID

### [Get-APITCGUriParameter](site/Internal/Get-APITCGUriParameter.md)

Gets the query string parameters from a public function

### [Import-APITCGModuleSettings](site/Internal/Import-APITCGModuleSettings.md)

Imports the APITCG BaseURI, API key, & JSON configuration information to the current session

### [Invoke-APITCGRequest](site/Internal/Invoke-APITCGRequest.md)

Makes an API request to the APITCG API

### [Remove-APITCGAPIKey](site/Internal/Remove-APITCGAPIKey.md)

Removes the API key from the global variables

### [Remove-APITCGBaseURI](site/Internal/Remove-APITCGBaseURI.md)

Removes the APITCG base URI global variable

### [Remove-APITCGModuleSettings](site/Internal/Remove-APITCGModuleSettings.md)

Removes the stored APITCG configuration folder

### [Test-APITCGAPIKey](site/Internal/Test-APITCGAPIKey.md)

Test the APITCG API key
