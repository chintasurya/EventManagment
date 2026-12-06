/**
 * Apex entry points for the public Assemvo site (Experience Cloud, guest user, no login).
 * Read methods expose only published events and public fields; write methods delegate to the
 * services, which validate every input and take prices from the server.
 */
public without sharing class AssemvoSiteController {

    @AuraEnabled
    public static List<Map<String, Object>> getEvents(String typeFilter) {
        try {
            Datetime cutoff = System.now().addDays(-1);
            List<Assemvo_Event__c> evs = String.isBlank(typeFilter) || typeFilter == 'All'
                ? [SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Theme__c, Summary__c, Image_URL__c, Capacity__c, Seats_Available__c, Waitlist_Enabled__c,
                      (SELECT Price__c FROM Ticket_Types__r WHERE Active__c = true ORDER BY Price__c), (SELECT Id FROM Sessions__r)
                   FROM Assemvo_Event__c WHERE Status__c = 'Published' AND (Start__c = null OR Start__c >= :cutoff) ORDER BY Start__c LIMIT 100]
                : [SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Theme__c, Summary__c, Image_URL__c, Capacity__c, Seats_Available__c, Waitlist_Enabled__c,
                      (SELECT Price__c FROM Ticket_Types__r WHERE Active__c = true ORDER BY Price__c), (SELECT Id FROM Sessions__r)
                   FROM Assemvo_Event__c WHERE Status__c = 'Published' AND Type__c = :typeFilter AND (Start__c = null OR Start__c >= :cutoff) ORDER BY Start__c LIMIT 100];
            List<Map<String, Object>> out = new List<Map<String, Object>>();
            for (Assemvo_Event__c e : evs) {
                Map<String, Object> m = eventSummary(e);
                m.put('minPrice', e.Ticket_Types__r.isEmpty() ? null : e.Ticket_Types__r[0].Price__c);
                m.put('sessionCount', e.Sessions__r.size());
                out.add(m);
            }
            return out;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> getEventDetail(String eventId) {
        try {
            List<Assemvo_Event__c> evs = [
                SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Theme__c, Summary__c, Description__c, Image_URL__c,
                    Capacity__c, Seats_Available__c, Waitlist_Enabled__c, Registration_Opens__c, Registration_Closes__c
                FROM Assemvo_Event__c WHERE Id = :eventId AND Status__c = 'Published'
            ];
            if (evs.isEmpty()) {
                throw new AssemvoRegistrationService.AssemvoException('This event is not available.');
            }
            Assemvo_Event__c e = evs[0];
            Map<String, Object> m = eventSummary(e);
            m.put('description', e.Description__c);
            m.put('registrationOpen', isOpen(e));

            List<Map<String, Object>> tickets = new List<Map<String, Object>>();
            for (Assemvo_Ticket_Type__c t : [SELECT Id, Name, Price__c, Audience__c FROM Assemvo_Ticket_Type__c WHERE Event__c = :e.Id AND Active__c = true ORDER BY Sort_Order__c, Price__c]) {
                tickets.add(new Map<String, Object>{ 'id' => t.Id, 'name' => t.Name, 'price' => t.Price__c == null ? 0 : t.Price__c, 'audience' => t.Audience__c });
            }
            m.put('tickets', tickets);

            Map<Id, List<String>> speakersBySession = new Map<Id, List<String>>();
            for (Assemvo_Session_Speaker__c ss : [SELECT Session__c, Speaker__r.Name, Speaker__r.Title__c, Role__c FROM Assemvo_Session_Speaker__c WHERE Session__r.Event__c = :e.Id]) {
                if (!speakersBySession.containsKey(ss.Session__c)) {
                    speakersBySession.put(ss.Session__c, new List<String>());
                }
                speakersBySession.get(ss.Session__c).add(ss.Speaker__r.Name + (String.isNotBlank(ss.Speaker__r.Title__c) ? ', ' + ss.Speaker__r.Title__c : ''));
            }
            List<Map<String, Object>> sessions = new List<Map<String, Object>>();
            for (Assemvo_Session__c s : [
                SELECT Id, Name, Start__c, End__c, Room__c, Abstract__c, Capacity__c, Seats_Available__c, CME_Credits__c, Track__r.Name, Track__r.Color__c
                FROM Assemvo_Session__c WHERE Event__c = :e.Id ORDER BY Start__c, Name
            ]) {
                sessions.add(new Map<String, Object>{
                    'id' => s.Id, 'name' => s.Name, 'start' => s.Start__c, 'end' => s.End__c, 'room' => s.Room__c,
                    'abstract' => s.Abstract__c, 'capacity' => s.Capacity__c,
                    'available' => s.Capacity__c == null ? null : s.Seats_Available__c,
                    'full' => s.Capacity__c != null && s.Seats_Available__c <= 0,
                    'cme' => s.CME_Credits__c, 'track' => s.Track__r.Name, 'trackColor' => s.Track__r.Color__c,
                    'speakers' => speakersBySession.containsKey(s.Id) ? String.join(speakersBySession.get(s.Id), '; ') : null
                });
            }
            m.put('sessions', sessions);
            return m;
        } catch (Exception ex) {
            throw fail(ex);
        }
    }

    @AuraEnabled
    public static AssemvoRegistrationService.RegisterResult register(String requestJson) {
        try {
            AssemvoRegistrationService.RegisterRequest req =
                (AssemvoRegistrationService.RegisterRequest) JSON.deserialize(requestJson, AssemvoRegistrationService.RegisterRequest.class);
            return AssemvoRegistrationService.register(req);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** Details for the test gateway's hosted page. */
    @AuraEnabled
    public static Map<String, Object> getTestPayment(String ref, String sig) {
        try {
            if (String.isBlank(ref) || AssemvoTestGateway.sign(ref) != sig) {
                throw new AssemvoRegistrationService.AssemvoException('This payment link is not valid.');
            }
            Assemvo_Payment__c p = [
                SELECT Amount__c, Status__c, Registration__r.Name, Registration__r.Status__c, Registration__r.Hold_Expires__c,
                    Registration__r.Event__r.Name, Registration__r.Ticket_Type__r.Name
                FROM Assemvo_Payment__c WHERE Gateway_Reference__c = :ref
            ];
            return new Map<String, Object>{
                'amount' => p.Amount__c, 'status' => p.Status__c, 'registrationNumber' => p.Registration__r.Name,
                'registrationStatus' => p.Registration__r.Status__c, 'holdExpires' => p.Registration__r.Hold_Expires__c,
                'eventName' => p.Registration__r.Event__r.Name, 'ticketName' => p.Registration__r.Ticket_Type__r.Name
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** The test gateway's "pay" button: sends a signed result back, like a real gateway webhook. */
    /** Stripe sent the attendee back: confirm only after Salesforce has read the session from Stripe. */
    @AuraEnabled
    public static AssemvoRegistrationService.PaymentResult completeStripePayment(String sessionId, String returnUrl) {
        try {
            AssemvoPaymentTypes.Outcome o = new AssemvoStripeGateway().verifySession(sessionId);
            if (o.pending) {
                AssemvoRegistrationService.PaymentResult pr = new AssemvoRegistrationService.PaymentResult();
                pr.status = 'PENDING';
                pr.message = 'Stripe has not confirmed the payment yet. We will email you as soon as it does.';
                return pr;
            }
            return AssemvoRegistrationService.applyPaymentOutcome(o, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** The attendee left Stripe's page without paying: end the checkout and free the held seat. */
    @AuraEnabled
    public static AssemvoRegistrationService.PaymentResult cancelStripePayment(String key, String returnUrl) {
        try {
            List<Assemvo_Payment__c> ps = String.isBlank(key) || key.length() < 32 ? new List<Assemvo_Payment__c>() : [
                SELECT Gateway_Reference__c, Status__c FROM Assemvo_Payment__c
                WHERE Idempotency_Key__c = :key AND Gateway__c = :AssemvoStripeGateway.NAME LIMIT 1
            ];
            if (ps.isEmpty()) {
                throw new AssemvoRegistrationService.AssemvoException('This payment link is not valid.');
            }
            AssemvoRegistrationService.PaymentResult pr = new AssemvoRegistrationService.PaymentResult();
            if (ps[0].Status__c != 'Initiated') {
                pr.status = ps[0].Status__c == 'Succeeded' ? 'CONFIRMED' : 'ALREADY_PROCESSED';
                pr.message = ps[0].Status__c == 'Succeeded' ? 'This payment already went through. Check your email for the confirmation.' : 'This checkout has already ended.';
                return pr;
            }
            AssemvoStripeGateway gw = new AssemvoStripeGateway();
            gw.expireSession(ps[0].Gateway_Reference__c);
            AssemvoPaymentTypes.Outcome o = new AssemvoPaymentTypes.Outcome();
            o.gatewayReference = ps[0].Gateway_Reference__c;
            o.success = false;
            pr = AssemvoRegistrationService.applyPaymentOutcome(o, returnUrl);
            pr.status = 'CANCELLED';
            pr.message = 'Payment cancelled. Your seat has been released; you can book again any time.';
            return pr;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static AssemvoRegistrationService.PaymentResult completeTestPayment(String ref, String sig, String result, String last4, String returnUrl) {
        try {
            AssemvoPaymentTypes.Outcome o = new AssemvoTestGateway().parseWebhook(
                new Map<String, String>{ 'ref' => ref, 'sig' => sig, 'result' => result, 'last4' => last4 }, null);
            if (o.gatewayReference == null) {
                throw new AssemvoRegistrationService.AssemvoException(o.message);
            }
            return AssemvoRegistrationService.applyPaymentOutcome(o, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> getBooking(String token) {
        try {
            Assemvo_Registration__c ref = AssemvoRegistrationService.findByToken(token, false);
            Assemvo_Registration__c r = [
                SELECT Id, Name, Status__c, First_Name__c, Last_Name__c, Email__c, Amount__c, Ticket_Type__r.Name, Check_In_Code__c, Attended__c,
                    Event__c, Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Format__c, Event__r.Online_Join_Link__c,
                    Event__r.Type__c, Event__r.Summary__c, Event__r.Theme__c, Event__r.Address__c, Event__r.Image_URL__c,
                    (SELECT Session__c FROM Session_Registrations__r WHERE Status__c = 'Confirmed')
                FROM Assemvo_Registration__c WHERE Id = :ref.Id
            ];
            Set<Id> mine = new Set<Id>();
            for (Assemvo_Session_Registration__c sr : r.Session_Registrations__r) {
                mine.add(sr.Session__c);
            }
            List<Map<String, Object>> sessions = new List<Map<String, Object>>();
            for (Assemvo_Session__c s : [
                SELECT Id, Name, Start__c, End__c, Room__c, Capacity__c, Seats_Available__c, Track__r.Name
                FROM Assemvo_Session__c WHERE Event__c = :r.Event__c ORDER BY Start__c, Name
            ]) {
                sessions.add(new Map<String, Object>{
                    'id' => s.Id, 'name' => s.Name, 'start' => s.Start__c, 'end' => s.End__c, 'room' => s.Room__c, 'track' => s.Track__r.Name,
                    'selected' => mine.contains(s.Id),
                    'full' => !mine.contains(s.Id) && s.Capacity__c != null && s.Seats_Available__c <= 0
                });
            }
            Boolean confirmed = r.Status__c == AssemvoRegistrationService.CONFIRMED;
            Boolean hasCode = confirmed && String.isNotBlank(r.Check_In_Code__c);
            return new Map<String, Object>{
                'registrationNumber' => r.Name, 'status' => r.Status__c, 'name' => r.First_Name__c + ' ' + r.Last_Name__c,
                'email' => r.Email__c, 'amount' => r.Amount__c, 'ticket' => r.Ticket_Type__r.Name,
                'eventId' => r.Event__c, 'eventName' => r.Event__r.Name, 'start' => r.Event__r.Start__c, 'end' => r.Event__r.End__c,
                'venue' => r.Event__r.Venue__c, 'format' => r.Event__r.Format__c,
                'joinLink' => confirmed ? r.Event__r.Online_Join_Link__c : null,
                'sessions' => sessions, 'canChange' => confirmed && (r.Event__r.Start__c == null || System.now() < r.Event__r.Start__c),
                'checkInCode' => hasCode ? r.Check_In_Code__c : null, 'attended' => r.Attended__c,
                'firstName' => r.First_Name__c, 'theme' => AssemvoTheme.forEvent(r.Event__r), 'imageUrl' => r.Event__r.Image_URL__c,
                'address' => r.Event__r.Format__c == 'Online' ? null : (String.isNotBlank(r.Event__r.Address__c) ? r.Event__r.Address__c : r.Event__r.Venue__c),
                'mapsUrl' => confirmed ? AssemvoTheme.mapsUrl(r.Event__r) : null,
                'qr' => hasCode ? AssemvoQrCode.encode(AssemvoConfig.checkInUrl(r.Check_In_Code__c)) : null
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void cancelBooking(String token, String returnUrl) {
        try {
            AssemvoRegistrationService.cancel(token, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void updateSessions(String token, List<String> sessionIds, String returnUrl) {
        try {
            AssemvoRegistrationService.updateSessions(token, sessionIds, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static String joinWaitlist(String requestJson) {
        try {
            AssemvoWaitlistService.JoinRequest req =
                (AssemvoWaitlistService.JoinRequest) JSON.deserialize(requestJson, AssemvoWaitlistService.JoinRequest.class);
            return AssemvoWaitlistService.join(req);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    // ---------- helpers ----------

    private static Map<String, Object> eventSummary(Assemvo_Event__c e) {
        return new Map<String, Object>{
            'id' => e.Id, 'name' => e.Name, 'type' => e.Type__c, 'format' => e.Format__c, 'start' => e.Start__c, 'end' => e.End__c,
            'venue' => e.Venue__c, 'summary' => e.Summary__c, 'imageUrl' => e.Image_URL__c, 'capacity' => e.Capacity__c,
            'available' => e.Seats_Available__c, 'full' => e.Capacity__c != null && e.Seats_Available__c <= 0,
            'waitlistEnabled' => e.Waitlist_Enabled__c, 'theme' => AssemvoTheme.forEvent(e),
            'address' => e.Format__c == 'Online' ? null : (String.isNotBlank(e.Address__c) ? e.Address__c : e.Venue__c),
            'mapsUrl' => AssemvoTheme.mapsUrl(e)
        };
    }

    private static Boolean isOpen(Assemvo_Event__c e) {
        Datetime now = System.now();
        return (e.Registration_Opens__c == null || now >= e.Registration_Opens__c)
            && (e.Registration_Closes__c == null || now <= e.Registration_Closes__c)
            && (e.Start__c == null || now < e.Start__c);
    }

    private static AuraHandledException fail(Exception e) {
        String msg = e instanceof AssemvoRegistrationService.AssemvoException || e instanceof AuraHandledException
            ? e.getMessage()
            : (e instanceof AssemvoStripeGateway.StripeException ? 'Online payment is not available right now. Please try again later.' : 'Something went wrong. Please try again.');
        if (!(e instanceof AssemvoRegistrationService.AssemvoException)) {
            System.debug(LoggingLevel.ERROR, e.getTypeName() + ': ' + e.getMessage() + '\n' + e.getStackTraceString());
        }
        AuraHandledException ex = new AuraHandledException(msg);
        ex.setMessage(msg);
        return ex;
    }
}
