# Inside Format Template

Follow the first contact in [offline.json](../examples/offline.json) from the n8n canvas to the field report.
The screenshots were captured in n8n 2.50.9 with sample data and outbound networking disabled.

![The manual trigger starts a batch of four contacts](images/contacts.png)

## From field path to output

Double-click **Format Template** after running the example. Read across the three panels.
The input on the left is unchanged. The middle panel sets the rules. The right panel shows the result.

![Field paths and rules in the n8n node editor](images/parameters.png)

| Field path | Input | Rule | Output |
|---|---|---|---|
| `customer.name` | `jean-pierre DUPONT` | Text Case · Title Case | `Jean-Pierre Dupont` |
| `customer.phone` | `+33 3 20 00 00 00` | Phone · National | `03 20 00 00 00` |
| `customer.country` | `Royaume-Uni` | Country Code | `GB` |

The phone parser uses the international prefix carried by the number. The separate country field
does not override the phone rule. To see the difference, switch **Output Format** to E.164 and
execute the step again. The first number becomes `+33320000000`, while the country stays `GB`.

## How the runtime handles one contact

```mermaid
sequenceDiagram
    participant N as n8n
    participant A as executeV6
    participant E as Engine
    participant T as Transform
    N->>A: Items and field rules
    A->>E: Precheck literal settings
    alt Invalid configuration
        E-->>A: Configuration diagnostic
        A-->>N: NodeOperationError
    else Valid configuration
        A->>E: Resolved rows and policies for this item
        loop Each configured field
            E->>T: Value and options
            T-->>E: Outcome or diagnostic
            E->>E: Apply policy and record field status
        end
        E-->>A: Item result
        A-->>N: Ordered output with pairedItem or error
    end
```

[FormatTemplate.node.ts](../nodes/FormatTemplate/FormatTemplate.node.ts) checks the saved node
version before processing any data. Only typeVersion 6 is supported. Workflows using version 5
need [manual migration](../nodes/FormatTemplate/docs/MIGRATION-V5-V6.md).
[executeV6.ts](../nodes/FormatTemplate/executeV6.ts)
supplies the transformations, resolves each item's settings and creates the geocoding service.
[processItem.ts](../nodes/FormatTemplate/engine/processItem.ts) applies the field rules. The
[pool](../nodes/FormatTemplate/engine/pool.ts) processes up to eight items concurrently and returns
results in input order. The adapter links each output back to its input through `pairedItem`.

## Distinguish invalid data from unavailable services

Open [error-output.json](../examples/error-output.json) to inspect the two branches. This workflow
uses French postal addresses. In a connected installation the postal rule can send geographic
address components to the IGN geocoder. Use synthetic data for experiments.

![With networking disabled, both addresses reach the lower Error branch](images/routing.png)

In this run neither lookup could reach the geocoder. Both items arrived on **Error**.
The name *Refused addresses* belongs to the example workflow. It does not mean that
the addresses were proven wrong.

| What you see | What to check | Next step |
|---|---|---|
| `_format.status` is `ok` | Field entries show which rules ran | Use the normalized contact |
| `_format.status` is `partial` | Inspect the failed path and code in `_format.fields` | Correct the input or review the field policy |
| `details.code` is `FT_ADDRESS_SERVICE_UNAVAILABLE` | Service access and availability | Retry later with the original input |
| A configuration error stops the node | Literal field paths and masks | Fix the settings before retrying |

See the [layer diagram](../nodes/FormatTemplate/docs/ARCHITECTURE.md), the
[diagnostic catalogue](../nodes/FormatTemplate/docs/DIAGNOSTICS.md) and the
[postal address guide](../nodes/FormatTemplate/docs/transforms/postal-address.md).
