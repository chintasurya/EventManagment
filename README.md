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
| Event 360 (staff) | `assemvoEvent360` LWC on the **Event 360** tab (`/lightning/n/Assemvo_360`), the app's main page: all events with search and filters, KPIs (registered, attended, no-shows, waitlist, revenue), attendees with check-in, sessions and tickets edited in place, waitlist invites, publish, new event. Works at phone width and in the Salesforce mobile app |
| Staff dashboard | Dashboard view in Event 360: events by lifecycle phase, registrations over 30 days, attendance at recent events, seats filled for upcoming events, attendance rate, no-shows, revenue (SVG charts, no external libraries) |
| Lifecycle | Phases with their own colors: Upcoming (blue), In progress (green), Completed (purple), On hold (orange), Cancelled (red), Draft (gray). Events complete automatically when their schedule ends (`AssemvoLifecycleService.completeEnded`, run every 15 minutes). Actions: publish, put on hold or resume, reschedule (moves sessions, emails a new calendar invite), mark completed, cancel (refunds and emails every registrant through `AssemvoEventCancelJob`) |
| Meeting providers | Plug and play: `AssemvoMeetingProvider` with Zoom (Server-to-Server OAuth), Microsoft Teams (Graph) and Google Meet (service account) adapters. Keys are entered in Event 360 > Meeting settings and stored in `Assemvo_Meeting_Config__c` (private, secret encrypted, never sent back to the browser). Publishing a virtual or hybrid event creates the meeting link, which goes into confirmation emails. Adapters are tested with mocks; they need real keys to work live |
| QR check-in | Each confirmed registration gets a check-in code. Confirmation email carries the QR (inline table plus PNG); the booking page shows it. The QR opens Event 360 with `c__checkin=CODE` and checks the attendee in (staff must be signed in). `AssemvoQrCode` is a pure-Apex QR encoder (byte mode, level L, versions 1 to 6), verified with OpenCV |
| No-show follow-ups | `AssemvoNoShowJob` (daily 7:00) emails confirmed registrants who did not attend, 2+ hours after the event ends; staff can also send from Event 360. Nobody is emailed twice |
| Tests | `AssemvoTests` (11) and `AssemvoStaffTests` (8): booking flows, duplicates, clashes, declines, refunds, waitlist, webhook, QR encoding and PNG, check-in, attendance, no-shows |

### Deploy to another org

```bash
sf project deploy start -d force-app --test-level RunSpecifiedTests --tests AssemvoTests --tests AssemvoStaffTests --tests AssemvoLifecycleTests
sf org assign permset -n Assemvo_Admin
# assign Assemvo_Guest to the site's guest user, publish the site, then:
sf apex run -f scripts/sample-data.apex
sf apex run -f scripts/sample-data-lifecycle.apex
```

Notes: `Assemvo_Payment_Gateway.Test_Gateway` holds a signing secret for the test gateway only; real
gateways keep keys in Named Credentials. Pause the `Assemvo hold release` scheduled jobs before
redeploying Apex (or keep the org's "deploy with pending jobs" setting on), then run
`AssemvoHoldReleaseJob.scheduleEvery15Minutes()` and `AssemvoNoShowJob.scheduleDaily()`.
