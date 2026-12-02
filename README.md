# Event Management on Salesforce (brainstorm)

Preview design for a Salesforce-native event, class and conference management solution with
bring-your-own payment gateway and virtual meeting provider, plus an optional AI layer.

**Status:** Preview v0.1 design, plus a working Salesforce build (Assemvo) deployed to a dev org.

## Contents

| Document | What it covers |
|---|---|
| [docs/architecture/architecture-overview.png](docs/architecture/architecture-overview.png) | One-page architecture: channels, edge, Salesforce package, external services, security |
| [docs/HLD.md](docs/HLD.md) | High-level design: scope, principles, components, key flows, integrations, NFRs, roadmap |
| [docs/LLD.md](docs/LLD.md) | Low-level design: data model, Apex contracts, sequences, seat holds, security, configuration |
| [docs/brainstorm/bring-your-own-payment-gateway.png](docs/brainstorm/bring-your-own-payment-gateway.png) | Plug-in payment gateway design |
| `docs/diagram-src/` | HTML sources for the diagrams |

## Rebuild the diagrams

```bash
npm install playwright   # or point PLAYWRIGHT_PATH / CHROMIUM_PATH at an existing install
node tools/render-diagrams.js
```

## Assemvo: the Salesforce build

Source is a Salesforce DX project (`sfdx-project.json`, `force-app/`).

| Area | What is built |
|---|---|
| Data model | Event Program, Session, Track, Speaker, Session Speaker, Ticket Type, Registration, Session Registration, Waitlist Entry, Payment, Refund (`tools/gen-metadata.py` generates them) |
| Staff app | Lightning app **Assemvo** with tabs, related lists and an **Invite Waitlist** button (screen flow) |
| Booking engine (Apex) | `AssemvoRegistrationService`: duplicate check, seat limits with 10-minute holds (row locking, no overbooking), confirm, change sessions, cancel with refund, hold expiry job |
| Payments | Bring-your-own gateway: `AssemvoPaymentGateway` interface, `AssemvoPaymentRouter`, `Assemvo_Payment_Gateway__mdt`; `AssemvoTestGateway` simulates a hosted page with signed results; `AssemvoPaymentWebhook` REST endpoint for real gateways |
| Waitlist | `AssemvoWaitlistService`: join per event or session, invite next when a seat frees, invite all from staff button |
| Emails | `AssemvoNotificationService`: confirmation with .ics invite and secure manage link, change, cancel, waitlist emails (Salesforce email) |
| Public site | Experience Cloud LWR site **Assemvo Events** (no login) with LWCs: catalog, event detail and session picker, checkout, test payment page, manage booking, waitlist |
| Tests | `AssemvoTests`: 11 tests covering free and paid flows, duplicates, clashes, full sessions, declines, late payments, refunds, waitlist, webhook |

### Deploy to another org

```bash
sf project deploy start -d force-app --test-level RunSpecifiedTests --tests AssemvoTests
sf org assign permset -n Assemvo_Admin
# assign Assemvo_Guest to the site's guest user, publish the site, then:
sf apex run -f scripts/sample-data.apex
```

Notes: `Assemvo_Payment_Gateway.Test_Gateway` holds a signing secret for the test gateway only; real
gateways keep keys in Named Credentials. Pause the `Assemvo hold release` scheduled jobs before
redeploying Apex, then run `AssemvoHoldReleaseJob.scheduleEvery15Minutes()`.
