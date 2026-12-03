---
name: rewe-basket
description: Fill the REWE online shop basket (delivery to 64295) from the unchecked items on the Mealie Groceries list, with the products in products.tsv, after a review table and the user's OK. Use when asked to fill the REWE basket, order the groceries at REWE or move the shopping list into the REWE cart.
---

# REWE basket
> the Groceries list in Mealie becomes a filled REWE delivery basket - the user picks the slot and orders

## Access
- Mealie as in the `meal-plan` skill: base url `https://mealie.home.jonas-milkovits.com/api`, token file `/run/secrets/mealie-api-token`, read only here
- REWE shop api `https://www.rewe.de/shop/api`, plain `curl` - Cloudflare blocks other http clients
- every shell command starts with `curl`, `jq` or `python3`, files go in the working directory
- interactive only: the basket needs the user's login, which lasts 10 minutes

## Product table
> `products.tsv` next to this file, one line per Mealie food: `food` name, Mealie `food_id`, REWE `product` id, `pack` size and `unit`, the product `name` for people

- a list item matches its row by `food_id`; `food` is for people and is updated when the food is renamed in Mealie
- `product` is the number at the end of a REWE product link
- `unit` is the Mealie unit name of the list item, `piece` for items without unit
- choice rules for a new or unavailable food:
    - REWE own brands first (ja!, REWE Beste Wahl, REWE Bio only when it is the cheapest or the only one), then the cheapest per kg
    - no Bio for its own sake
    - the pack closest above the needed amount
- the skill reads the table from its installed path, changes go to `agents/skills/rewe-basket/products.tsv` in `~/nix-config` as a diff the user commits

## Steps
### 1. Read the list
- the `Groceries` list from `GET /households/shopping/lists`, then its unchecked `listItems`: food id and name, quantity, unit name, note
- an item without food (a free text line) goes in the table as not mapped

### 2. Match and price
- the delivery market: `GET /marketselection/zipcodes/64295/services`, field `deliveryMarketWwIdent`
- one search per product id, no login needed:
  `curl -sS -H 'Accept: application/vnd.rewe.productlist+json' 'https://www.rewe.de/shop/api/products?search=<product>&serviceTypes=DELIVERY&market=<market>&objectsPerPage=3'`
    - the hit whose `id` is the product id; `._embedded.articles[0]._embedded.listing` holds `id` (the listing for the basket) and `pricing.currentRetailPrice` in cents
    - no hit: the product is not available for delivery, search for a replacement by the rules above
- a food not in the table: search by its German name, propose a product by the rules
- packs: list quantity / pack size, rounded up, at least 1; a unit that does not match the table is a question, not a guess

### 3. Review table
> one table in the chat, then wait for the OK

| List item | Need | Product | Packs | Price | Note |
| --- | --- | --- | --- | --- | --- |

- product as a link: `https://www.rewe.de/shop/p/<slug>/<product>` from the hit's `._links.detail.href`
- the note column marks: new product (not in the table yet), replacement (table product unavailable), price change against the last basket, not found
- under the table: pieces, total in euro, and the proposed `products.tsv` diff for new and replaced products
- the user answers with changes per row; apply them, show only the changed rows again

### 4. Fill
- after the OK, ask the user to copy the request headers of any `rewe.de/shop` request from the browser dev tools while logged in, paste them into `~/Downloads/rewe-cookie-header.txt` and say go
- the header file is a secret: never print, cat or echo it, never put its content in a command
    - `python3` takes the `Cookie:` line out of it into `cookie.h` in the working directory and reports only whether an `rstp` cookie is there and how many seconds it has left (the JWT `exp`)
    - less than 3 minutes left: ask for a fresh file
- one add per line, a `POST` to `/baskets/listings/<listing>` with `-H @cookie.h` and:
    - headers `rd-market-id: <market>`, `rd-postcode: 64295`, `rd-service-types: DELIVERY`, `x-application-id: rewe-basket`, `x-origin: AddToBasketV2`, `cache-control: no-cache`, `Content-Type: application/json`, `Accept: application/vnd.com.rewe.digital.basket-v2+json`, `Origin: https://www.rewe.de`, `Referer: https://www.rewe.de/shop/`
    - body `{"quantity": <packs>, "includeTimeslot": false, "context": "product-list-category"}`
    - `quantity` sets the line, a second add replaces it instead of adding up - safe to repeat
- a `python3` script runs the adds through `curl` in sequence and reports the status per line; a 401 or 403 stops it and asks for a fresh header file
- products already in the basket that are not in the table stay, the summary names them

### 5. Read back and clean up
- every add answers with the whole basket: the last answer is the read-back - its `lineItems` against the table, plus the article price, fees and total
- delete `~/Downloads/rewe-cookie-header.txt` and `cookie.h`, then check that both are gone

## Summary
- lines and pieces in the basket, total, fees
- differences: failed adds, price changes against the review, products not found
- the `products.tsv` diff if anything changed
- next for the user: open `https://www.rewe.de/shop/`, pick a delivery slot, order

## Not part of this skill
- the shopping list itself, that is the `meal-plan` skill
- checkout, slot, payment: always the user
- ticking items off in Mealie
