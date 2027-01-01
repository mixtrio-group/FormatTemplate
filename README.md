# Format Template — n8n community node

[![GitHub Releases](https://img.shields.io/badge/download-GitHub%20Releases-1967ce)](https://github.com/mixtrio-group/FormatTemplate/releases)
[![CI](https://github.com/mixtrio-group/FormatTemplate/actions/workflows/ci.yml/badge.svg)](https://github.com/mixtrio-group/FormatTemplate/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.md)

Clean up names, phone numbers and country codes in a single n8n node. Check French
postal addresses against the national address database when you need address verification.

[Download v1.0.1](https://github.com/mixtrio-group/FormatTemplate/releases/tag/v1.0.1) · [Install](#installation-on-self-hosted-n8n) · [Inside the node](#inside-the-node) · [Français](README.fr.md)

> [!WARNING]
> **Breaking change in 1.0.1.** Only `typeVersion: 6` is supported.
> If a workflow uses a v5 node, keep your previous installation and
> [migrate a copy of the workflow](nodes/FormatTemplate/docs/MIGRATION-V5-V6.md) before upgrading.

![n8n canvas showing four sample contacts processed successfully by Format Template](docs/images/contacts.png)

*The [offline example](examples/offline.json) runs on four sample contacts. Each item keeps its original position and gets a field-by-field report.*

| Transformation | From | To |
|---|---|---|
| **Phone** | `+33 3 20 00 00 00`, `+44 20 7946 0958` | `03 20 00 00 00`, `020 7946 0958` (national), `+44 20 7946 0958` (international), `+442079460958` (E.164), or your own mask — every country |
| **Text case** | `jean-pierre DUPONT` | `Jean-Pierre Dupont` (title case, upper, lower, capitalize) |
| **Country** | `Royaume-Uni`, `UK`, `fr` | `GB`, `GB`, `FR` (ISO 3166-1 alpha-2, offline) |
| **Postal address (France)** | `8 bd du port amiens` | `["8 BOULEVARD DU PORT", "80000 AMIENS"]` (NF Z10-011) |

## Why this node

- **One decision per item.** A value that cannot be transformed is never approximated: it
  stays as it was, and the item is tagged — or sent to the error output, or the node fails,
  as you choose.
- **Every item says what was done.** A `_format` trace lists each field with its status and
  a stable diagnostic code (`FT_*`) — never the data itself.
- **Addresses are verified, not guessed.** The geocoding service ranks candidates; the node
  then confronts the best one with the input — street type and name, house number, postcode,
  municipality — and writes the address back only when the national base confirms it.
- **Every country's phone numbers.** The numbering plans of 245 territories are embedded,
  generated from Google's libphonenumber metadata: lengths, national prefixes and each
  country's own grouping.
- **No runtime dependency.** Phone, text and country work fully offline. Only the postal
  address calls a service: the free geocoding service of the French State.

## Installation on self-hosted n8n

Download the **four release files** from the same
[GitHub Release](https://github.com/mixtrio-group/FormatTemplate/releases) into an empty directory.
Use the compiled `.tgz`, `examples.zip`, `CHANGELOG.md` and `SHA256SUMS`. Skip the two source code archives.

Back up your nodes directory first. Run this in the download directory as the account running n8n
(Linux, default user folder). In Docker, use the persistent n8n volume.

```bash
set -e
sha256sum -c SHA256SUMS
set -- "$PWD"/*.tgz
test "$#" -eq 1
mkdir -p "$HOME/.n8n/nodes"
cd "$HOME/.n8n/nodes"
test -f package.json || echo '{"name":"installed-nodes","private":true}' > package.json
npm install --offline --legacy-peer-deps --ignore-scripts --no-audit --no-fund "$1"
```

Restart n8n after installing the same version on the main instance and each worker.
Unzip `examples.zip` to import the workflows. To roll back, restore your previous nodes
directory on each instance and restart n8n.

## Run the offline example

1. Import [offline.json](examples/offline.json) from the examples archive into n8n. Click **Execute**.
2. Open **Format Template**. Under **Fields to Format**, each **Field Path** names a property such as `customer.phone`. Enter the path itself, without an expression.
3. Compare **Input** and **Output** in the **Schema** view. The first contact now reads `Jean-Pierre Dupont`, `03 20 00 00 00` and `GB`.

[![Format Template settings in n8n with the input contact on the left, field rules in the middle and normalized output on the right](docs/images/parameters.png)](docs/images/parameters.png)

Expand `_format.fields` to see which rules ran. For example, the second entry has
`path: customer.phone`, `type: phone` and `status: ok`. The report records the decision without copying the phone number.

## Inside the node

The engine processes each contact independently and preserves input order even if
address lookups finish in a different order.

```mermaid
flowchart TD
  A["n8n · FormatTemplate.node.ts"] -->|typeVersion 6| B["executeV6.ts · check settings"]
  B --> C["Engine · up to 8 items at a time"]
  C --> D["Local transforms<br/>Text case · Phone · Country"]
  C --> P["Postal address"]
  P -->|Geographic query| G["Geocoder adapter<br/>Cache · retries · rate limit"]
  G -->|HTTPS| I["IGN · Géoplateforme"]
  I -->|Candidates| P
  D --> T["Policies and field diagnostics"]
  P --> T
  T --> O["n8n output in input order<br/>Item with _format or error handling"]
```

The adapter reads n8n settings and passes the selected transformations to the engine.
The engine applies each rule, records the outcome and preserves item order. The three
rules above run locally. Only a postal lookup can use the geocoder.

[Explore the module boundaries](nodes/FormatTemplate/docs/ARCHITECTURE.md) · [Follow an item through the node](docs/inside-format-template.md)

## What happens on failure

| Policy | Applies to | Choices |
|---|---|---|
| **On Field Error** | a value the transformation refuses | tag the item (default), fail the item, keep silently |
| **On Missing Field** | a path absent from the item | tag (default), skip, fail the item |
| **On Service Error** | the address service did not answer, after its retries | fail the item (default — the node stops, or the item goes to the error output when n8n is set to continue), tag the item |

A configuration mistake — an invalid path, a broken mask — fails the node, before the first
item when the setting is written literally. With n8n's *Continue On Fail* / error output, a failed item goes out as
`{ error, details: { code, _format } }` — an address the service could not check never leaves
on the success output. Every code is listed in the
[diagnostics catalogue](nodes/FormatTemplate/docs/DIAGNOSTICS.md).

### Route failed items

[error-output.json](examples/error-output.json) connects separate branches for checked and refused addresses.
It sets **On Field Error** to fail the item and enables the n8n error output. The geocoding service was unreachable in this isolated run, so both sample items followed **Error**.

![Both sample addresses follow the error output when the geocoder is unavailable](docs/images/routing.png)

A service failure means the address could not be checked. Inspect `details.code` before deciding whether to retry or ask for a correction.

## Postal addresses: what leaves your instance

Only the geographical part of the address — number, street, postcode, municipality — is
sent to the geocoding service of the Géoplateforme (IGN, `data.geopf.fr`), which answers
from the *Base Adresse Nationale* (Licence Ouverte 2.0). The recipient, the complements and
the other fields of the item are never sent. The node keeps nothing between executions.
An address tied to a person is personal data: the call belongs in your record of processing
activities. Details: [postal-address guide](nodes/FormatTemplate/docs/transforms/postal-address.md)
([en français](nodes/FormatTemplate/docs/fr/postal-address.md)).

## Documentation

| Document | What it holds |
|---|---|
| [Phone](nodes/FormatTemplate/docs/transforms/phone.md) · [Text case](nodes/FormatTemplate/docs/transforms/text-case.md) · [Country](nodes/FormatTemplate/docs/transforms/country.md) · [Postal address](nodes/FormatTemplate/docs/transforms/postal-address.md) | one guide per transformation |
| [Parameters](nodes/FormatTemplate/docs/PARAMETERS.md) | every parameter, its default, and the test that proves its effect |
| [Diagnostics](nodes/FormatTemplate/docs/DIAGNOSTICS.md) | every `FT_*` code: class, severity, meaning, what to do |
| [Migrating from typeVersion 5](nodes/FormatTemplate/docs/MIGRATION-V5-V6.md) | what changes for existing workflows |
| [Architecture](nodes/FormatTemplate/docs/ARCHITECTURE.md) · [Decision records](nodes/FormatTemplate/docs/adr/README.md) | how the node is built, and why |

[Contribute to the project](CONTRIBUTING.md)

## License and credits

[MIT](LICENSE.md) © Mixtrio. Maintained by Raphael Deret.

- Node icon: `wand-sparkles` from [Lucide](https://lucide.dev) (ISC License).
- Phone numbering plans: derived from the metadata of
  [libphonenumber](https://github.com/google/libphonenumber), Copyright (C) 2009 The
  Libphonenumber Authors, [Apache License 2.0](LICENSES/Apache-2.0.txt) — see [NOTICE](NOTICE).
- Address data: *Base Adresse Nationale*, through the Géoplateforme geocoding service
  (Licence Ouverte 2.0).
- Postal standard: NF Z10-011, as published by La Poste.
