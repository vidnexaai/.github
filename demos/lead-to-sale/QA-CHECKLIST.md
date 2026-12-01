# Demo QA Checklist

This checklist is for the public-safe Lead-to-Sale example.

- [ ] No real customer data is present
- [ ] No API key, password, token, webhook secret or credential is present
- [ ] Lead validation step exists
- [ ] Duplicate handling exists
- [ ] Business context capture exists
- [ ] Existing-system-first approach is preserved
- [ ] Consent / do-not-contact guard exists
- [ ] Quote cost heads are separated
- [ ] Unverified recurring pricing is blocked
- [ ] Paid recurring activation requires approval
- [ ] Human approval path exists
- [ ] Delivery / monitoring state is represented

This repository demonstrates architecture and policy patterns only. Production integrations require customer-authorized credentials and environment-specific configuration.
