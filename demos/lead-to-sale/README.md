# Lead-to-Sale Automation Demo

A public-safe example of how VidNexa AI can structure a lead-to-sale workflow without exposing client data, credentials, or production systems.

## Example flow

1. Lead arrives from a website, social channel, form, or campaign.
2. Lead data is validated and deduplicated.
3. Business context and enquiry intent are captured.
4. CRM record is created or updated.
5. Lead is qualified using configured business rules.
6. A relevant demo or solution path is selected.
7. Follow-up is queued only when contact consent and channel rules allow it.
8. A quotation draft is prepared with separated cost heads.
9. Human approval remains available before sensitive or paid actions.
10. Delivery and follow-up status are tracked.

## Example architecture

```text
Lead Source
   ↓
Intake & Validation
   ↓
CRM / Contact Memory
   ↓
Qualification
   ↓
Solution / Demo Selection
   ↓
Consent-Aware Follow-up
   ↓
Quotation Draft
   ↓
Human Approval
   ↓
Delivery / Monitoring
```

## Safety principles

- No real client data in this demo.
- No embedded API keys or access tokens.
- No paid recurring tool is activated without approval.
- Existing working systems should be integrated before being replaced.
- Customer-facing pricing should not include unverified recurring costs.

## Built by VidNexa AI

🌐 https://www.vidnexaai.in


## Demo files

- [Workflow sample](./workflow.sample.json)
- [Synthetic lead data](./sample-data/lead.json)
- [Architecture diagram](./architecture.md)
- [QA checklist](./QA-CHECKLIST.md)

These files are intentionally public-safe. They contain no client credentials, private data, or production secrets.
