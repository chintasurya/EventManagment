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
| Data model | Event Program, Session, Track, Speaker, Event Speaker, Session Speaker, Ticket Type, Registration, Session Registration, Waitlist Entry, Payment, Refund (`tools/gen-metadata.py` generates them) |
| Staff app | Lightning app **Assemvo** with tabs, related lists and an **Invite Waitlist** button (screen flow) |
| Booking engine (Apex) | `AssemvoRegistrationService`: duplicate check, seat limits with 10-minute holds (row locking, no overbooking), confirm, change sessions, cancel with refund, hold expiry job |
| Payments | Bring-your-own gateway: `AssemvoPaymentGateway` interface, `AssemvoPaymentRouter`, `Assemvo_Payment_Gateway__mdt`; `AssemvoTestGateway` simulates a hosted page with signed results; `AssemvoPaymentWebhook` REST endpoint for real gateways |
| Waitlist | `AssemvoWaitlistService`: join per event or session, invite next when a seat frees, invite all from staff button |
| Emails | `AssemvoNotificationService`: confirmation with .ics invite and secure manage link, change, cancel, waitlist emails (Salesforce email) |
| Public site | Experience Cloud LWR site **Assemvo Events** (no login). Catalog: featured carousel, search, type, format and topic filters, sort, image cards with seat bars and badges (almost full, waitlist open, free). Event page: image header with countdown, add to calendar, directions and share, seats card, location card. Booking flow, test payment page, manage booking with a themed thank-you, waitlist |
| Speakers and instructors | Speaker profiles: name, credentials (MD, FACC; RN, IBCLC), title, organization, specialty, bio, qualifications (one per line), CME disclosure, photo, staff-only email. One profile is reused across events. A speaker joins a whole event (**Event Speaker**: instructor, keynote, host) or a session (**Session Speaker**). Event 360 > event > **Speakers** tab: add an existing speaker or create one, choose the role and the whole event or a session, **Add to** another session, edit the profile, remove a link (the profile is kept). Speakers on CME sessions without a disclosure are flagged. The event page shows instructor or faculty cards with a profile, qualifications and disclosure; invitation and confirmation emails get a **Led by** line. `AssemvoSpeakers` |
| Topic themes | `AssemvoTheme` picks one of 14 topics (CPR and first aid, heart, cancer, diabetes, nutrition, maternity, child health, mind, AI, nursing, blood donation, conference, class, community) from the title and summary, or from the event's **Theme** field. Each topic has its own artwork (`AssemvoArt` static resource, see `tools/art/`) and colors, used on the site and in emails. An event's **Image URL** replaces the artwork |
| Themed emails | Invitation (Event 360 > Actions > **Email invitation**): topic banner, details, highlights and a **Register now** button to the event page. Thank-you confirmation: banner, booking details, the meeting link for online events, and for in-person events the address, a **Get directions** button, a Google Maps QR code and the check-in QR code. QR codes are small PNGs from `AssemvoQrImage` (public, only draws check-in and Maps links) so emails stay well under Gmail's clipping size. Times use the `Time_Zone__c` setting (America/Chicago) |
| Event 360 (staff) | `assemvoEvent360` LWC on the **Event 360** tab (`/lightning/n/Assemvo_360`), the app's main page: all events with search and filters, KPIs (registered, attended, no-shows, waitlist, revenue), attendees with check-in, sessions and tickets edited in place, waitlist invites, publish, new event. Works at phone width and in the Salesforce mobile app |
| Staff dashboard | Dashboard view in Event 360: events by lifecycle phase, registrations over 30 days, attendance at recent events, seats filled for upcoming events, attendance rate, no-shows, revenue (SVG charts, no external libraries) |
| Lifecycle | Phases with their own colors: Upcoming (blue), In progress (green), Completed (purple), On hold (orange), Cancelled (red), Draft (gray). Events complete automatically when their schedule ends (`AssemvoLifecycleService.completeEnded`, run every 15 minutes). Actions: publish, put on hold or resume, reschedule (moves sessions, emails a new calendar invite), mark completed, cancel (refunds and emails every registrant through `AssemvoEventCancelJob`) |
| Meeting providers | Plug and play: `AssemvoMeetingProvider` with Zoom (Server-to-Server OAuth), Microsoft Teams (Graph) and Google Meet (service account) adapters. Keys are entered in Event 360 > Meeting settings and stored in `Assemvo_Meeting_Config__c` (private, secret encrypted, never sent back to the browser). Publishing a virtual or hybrid event creates the meeting link, which goes into confirmation emails. Adapters are tested with mocks; they need real keys to work live |
| QR check-in | Each confirmed registration gets a check-in code. Confirmation email carries the QR (inline table plus PNG); the booking page shows it. The QR opens Event 360 with `c__checkin=CODE` and checks the attendee in (staff must be signed in). `AssemvoQrCode` is a pure-Apex QR encoder (byte mode, level L, versions 1 to 6), verified with OpenCV |
| No-show follow-ups | `AssemvoNoShowJob` (daily 7:00) emails confirmed registrants who did not attend, 2+ hours after the event ends; staff can also send from Event 360. Nobody is emailed twice |
| Stripe (test mode) | `AssemvoStripeGateway`: hosted Stripe Checkout Sessions, webhook signature check (HMAC-SHA256, 5-minute replay window), return-page confirmation as a backup to the webhook, cancel and expire, refunds through `/v1/refunds`. Seats are held while the payer is on Stripe; abandoned holds are released. Keys go in Event 360 > Settings > Payments (stored encrypted in `Assemvo_Integration_Config__c`, only a hint such as `sk_test_...1234` is ever shown). When Stripe is switched on it becomes the gateway for paid tickets; switched off, the built-in test gateway is used |
| AI Studio | Event 360 > AI Studio. **Briefing** of what needs attention, written by Prompt Builder (`Assemvo Studio Briefing` template) from the demand facts, with the rule-based lines shown first and kept as the fallback; cached for 30 minutes per browser session. **Demand radar**: sold out (one-click repeat date that moves the waitlist across and invites it), selling fast (projected sell-out), full sessions (one-click overflow room), low fill (lookalike audience to promote to), no-show risk. **Health calendar**: about 23 observances (World Health Day, World Cancer Day, Heart Month, Breast Cancer Awareness Month and more) turned into ready-to-create event ideas, scored on past demand for the topic and lead time, skipped when something is already planned. **Topic interest** from registrations and waitlists. **Copywriter**: titles, summaries and email copy, from templates or from Claude. All rules run in Apex with no external service |
| AI copywriting | **Salesforce Prompt Builder** first: the flex template `Assemvo Event Copy` (`genAiPromptTemplates/`) runs through the Einstein Trust Layer from `AssemvoPromptBuilder` (ConnectApi.EinsteinLLM). Admins change the wording or model in Setup > Prompt Builder. Fallbacks: a Claude API key (Event 360 > Settings, `AssemvoClaudeClient`), then built-in templates. Only event details are sent, never attendee data |
| Tests | `AssemvoTests`, `AssemvoStaffTests`, `AssemvoLifecycleTests`, `AssemvoStripeTests`, `AssemvoAiTests`, `AssemvoThemeTests`, `AssemvoSpeakerTests` (67 in total, external APIs mocked) |

### Deploy to another org

```bash
sf project deploy start -d force-app --test-level RunSpecifiedTests --tests AssemvoTests --tests AssemvoStaffTests \
  --tests AssemvoLifecycleTests --tests AssemvoStripeTests --tests AssemvoAiTests --tests AssemvoThemeTests --tests AssemvoSpeakerTests
sf org assign permset -n Assemvo_Admin
# assign Assemvo_Guest to the site's guest user, publish the site, then:
sf apex run -f scripts/sample-data.apex
sf apex run -f scripts/sample-data-lifecycle.apex
sf apex run -f scripts/sample-data-ai.apex   # AI Studio demo: sold-out, selling-fast and low-fill events, past attendance
sf apex run -f scripts/sample-data-themes.apex   # in-person CPR class with a street address
sf apex run -f scripts/sample-data-speakers.apex   # speaker profiles with credentials, class instructors
```

### Turn on Prompt Builder copywriting

1. Turn on Einstein generative AI (Setup > Einstein Setup, or deploy `settings/EinsteinGpt.settings-meta.xml`).
2. Assign the **Prompt Template User** permission set to staff who use AI Studio (Prompt Template Manager for admins who edit the template).
3. Deploy `genAiPromptTemplates/` (Assemvo Event Copy and Assemvo Studio Briefing). Published versions cannot be edited: to change a prompt, add a new `templateVersions` entry and point `activeVersionIdentifier` at it (or edit it in Prompt Builder). The version identifiers were captured from the dev org; in a new org, deploy it without that line (and without `versionIdentifier`), then activate the version in Prompt Builder or retrieve and redeploy with the new identifier.
4. Event 360 > Settings > **Test Prompt Builder**. The default model is Claude Sonnet 4.5 through the Trust Layer; change it in Prompt Builder.

### Connect Stripe (test mode)

1. In the Stripe dashboard (test mode), copy the secret key (`sk_test_...`, or a restricted `rk_test_...` key with Checkout Sessions, Payment Intents and Refunds write access).
2. Event 360 > Settings > Payments: paste the key, choose the currency, switch Stripe on, save, then **Test connection**.
3. Stripe dashboard > Developers > Webhooks: add the endpoint shown in Settings (it ends in `/services/apexrest/assemvo/webhook/Stripe`) for `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed` and `checkout.session.expired`. Paste its signing secret (`whsec_...`) back into Settings.
4. Book a paid ticket on the public site and pay with card `4242 4242 4242 4242`, any future date, any CVC.

Keys are never pasted into chat or committed; they live only in the org's encrypted fields.

`Assemvo_Setting.Default` holds the public site address (`/events/` on this org). Page links in
emails use it as is; the webhook address is derived from it, because on an LWR site Apex REST is
served from the `<prefix>vforcesite` path.

Notes: `Assemvo_Payment_Gateway.Test_Gateway` holds a signing secret for the test gateway only; real
gateways keep keys in Named Credentials. Pause the `Assemvo hold release` scheduled jobs before
redeploying Apex (or keep the org's "deploy with pending jobs" setting on), then run
`AssemvoHoldReleaseJob.scheduleEvery15Minutes()` and `AssemvoNoShowJob.scheduleDaily()`.
