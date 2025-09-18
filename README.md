# CanvasCut

## Overview

CanvasCut is a royalty distribution system for digital art. It automates payouts to creators and contributors, supporting primary sales, secondary market royalties, and collaborative works.

## Features

* Register artworks with metadata and royalty rules
* Add and remove contributors with percentage-based shares
* Link NFT contracts to artworks
* Handle primary and secondary sales with automatic royalty distribution
* Claim accumulated royalties per contributor
* Deactivate or reactivate artworks
* Track royalty stats, sales history, and contributors

## Data Structures

* **artworks**: Stores metadata, creator, royalty percentage, sale status, and NFT link
* **contributors**: Tracks contributors, their roles, and share percentages
* **royalty-distributions**: Tracks cumulative royalties and last distribution block
* **claimable-royalties**: Stores pending royalties for each contributor
* **secondary-sales**: Records secondary market sales with details and royalties
* **next-artwork-id**: Global artwork ID counter
* **next-sale-id**: Per-artwork sale ID counter

## Key Functions

* `register-artwork`: Register new artwork
* `add-contributor`: Add or update a contributor
* `remove-contributor`: Remove contributor and return share to creator
* `link-nft-contract`: Link NFT contract to artwork
* `primary-sale`: Process initial sale and distribute proceeds
* `record-secondary-sale`: Log secondary sale and distribute royalties
* `claim-royalties`: Claim accumulated royalties
* `deactivate-artwork`: Deactivate artwork
* `reactivate-artwork`: Reactivate artwork

## Read-Only Functions

* `get-artwork-details`: Retrieve artwork information
* `get-contributor-details`: Retrieve contributor information
* `get-claimable-royalties`: View pending royalties for a contributor
* `get-royalty-stats`: Get total royalties and last distribution
* `get-secondary-sale`: Get details of a secondary sale
* `get-next-artwork-id`: Get the next available artwork ID
* `get-contract-owner`: Get the contract owner
* `artwork-exists`: Check if artwork exists
* `get-total-artworks`: Get total registered artworks

## Error Handling

* Unauthorized access
* Artwork not found
* Invalid inputs
* Duplicate records
* Insufficient funds
* Sale already processed or not available
* No royalties available
* Invalid royalty percentage
* NFT contract already linked
