# Lead-to-Sale Demo Architecture

```mermaid
flowchart TD
    A[Lead Source] --> B[Intake & Validation]
    B --> C[CRM / Contact Memory]
    C --> D[Business Context & Qualification]
    D --> E[Relevant Solution Selection]
    E --> F{Consent / Channel Rules}
    F -->|Eligible| G[Follow-up Queue]
    F -->|Blocked| H[No Send / Owner Review]
    G --> I[Internal Quote Draft]
    I --> J{Verified Costs?}
    J -->|No| K[Keep Customer Sendable = False]
    J -->|Yes| L[Owner / Client Approval]
    L --> M[Build & Delivery]
    M --> N[Monitoring / Support]
```

## Design principles

- Keep existing systems when they already work.
- Integrate before replacing.
- Ask only for missing business context.
- Use consent-aware follow-up.
- Separate implementation, platform, hosting, usage and maintenance costs.
- Never present unverified recurring costs as final.
- Keep human approval for sensitive or paid actions.
