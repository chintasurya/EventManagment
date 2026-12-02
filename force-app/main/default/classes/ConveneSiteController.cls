/**
 * Apex entry points for the public Convene site (Experience Cloud, guest user, no login).
 * Read methods expose only published events and public fields; write methods delegate to the
 * services, which validate every input and take prices from the server.
 */
public without sharing class ConveneSiteController {

    @AuraEnabled
    public static List<Map<String, Object>> getEvents(String typeFilter) {
        try {
            Datetime cutoff = System.now().addDays(-1);
            List<Convene_Event__c> evs = String.isBlank(typeFilter) || typeFilter == 'All'
                ? [SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Summary__c, Image_URL__c, Capacity__c, Seats_Available__c, Waitlist_Enabled__c,
                      (SELECT Price__c FROM Ticket_Types__r WHERE Active__c = true ORDER BY Price__c), (SELECT Id FROM Sessions__r)
                   FROM Convene_Event__c WHERE Status__c = 'Published' AND (Start__c = null OR Start__c >= :cutoff) ORDER BY Start__c LIMIT 100]
                : [SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Summary__c, Image_URL__c, Capacity__c, Seats_Available__c, Waitlist_Enabled__c,
                      (SELECT Price__c FROM Ticket_Types__r WHERE Active__c = true ORDER BY Price__c), (SELECT Id FROM Sessions__r)
                   FROM Convene_Event__c WHERE Status__c = 'Published' AND Type__c = :typeFilter AND (Start__c = null OR Start__c >= :cutoff) ORDER BY Start__c LIMIT 100];
            List<Map<String, Object>> out = new List<Map<String, Object>>();
            for (Convene_Event__c e : evs) {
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
            List<Convene_Event__c> evs = [
                SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Summary__c, Description__c, Image_URL__c,
                    Capacity__c, Seats_Available__c, Waitlist_Enabled__c, Registration_Opens__c, Registration_Closes__c
                FROM Convene_Event__c WHERE Id = :eventId AND Status__c = 'Published'
            ];
            if (evs.isEmpty()) {
                throw new ConveneRegistrationService.ConveneException('This event is not available.');
            }
            Convene_Event__c e = evs[0];
            Map<String, Object> m = eventSummary(e);
            m.put('description', e.Description__c);
            m.put('registrationOpen', isOpen(e));

            List<Map<String, Object>> tickets = new List<Map<String, Object>>();
            for (Convene_Ticket_Type__c t : [SELECT Id, Name, Price__c, Audience__c FROM Convene_Ticket_Type__c WHERE Event__c = :e.Id AND Active__c = true ORDER BY Sort_Order__c, Price__c]) {
                tickets.add(new Map<String, Object>{ 'id' => t.Id, 'name' => t.Name, 'price' => t.Price__c == null ? 0 : t.Price__c, 'audience' => t.Audience__c });
            }
            m.put('tickets', tickets);

            Map<Id, List<String>> speakersBySession = new Map<Id, List<String>>();
            for (Convene_Session_Speaker__c ss : [SELECT Session__c, Speaker__r.Name, Speaker__r.Title__c, Role__c FROM Convene_Session_Speaker__c WHERE Session__r.Event__c = :e.Id]) {
                if (!speakersBySession.containsKey(ss.Session__c)) {
                    speakersBySession.put(ss.Session__c, new List<String>());
                }
                speakersBySession.get(ss.Session__c).add(ss.Speaker__r.Name + (String.isNotBlank(ss.Speaker__r.Title__c) ? ', ' + ss.Speaker__r.Title__c : ''));
            }
            List<Map<String, Object>> sessions = new List<Map<String, Object>>();
            for (Convene_Session__c s : [
                SELECT Id, Name, Start__c, End__c, Room__c, Abstract__c, Capacity__c, Seats_Available__c, CME_Credits__c, Track__r.Name, Track__r.Color__c
                FROM Convene_Session__c WHERE Event__c = :e.Id ORDER BY Start__c, Name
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
    public static ConveneRegistrationService.RegisterResult register(String requestJson) {
        try {
            ConveneRegistrationService.RegisterRequest req =
                (ConveneRegistrationService.RegisterRequest) JSON.deserialize(requestJson, ConveneRegistrationService.RegisterRequest.class);
            return ConveneRegistrationService.register(req);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** Details for the test gateway's hosted page. */
    @AuraEnabled
    public static Map<String, Object> getTestPayment(String ref, String sig) {
        try {
            if (String.isBlank(ref) || ConveneTestGateway.sign(ref) != sig) {
                throw new ConveneRegistrationService.ConveneException('This payment link is not valid.');
            }
            Convene_Payment__c p = [
                SELECT Amount__c, Status__c, Registration__r.Name, Registration__r.Status__c, Registration__r.Hold_Expires__c,
                    Registration__r.Event__r.Name, Registration__r.Ticket_Type__r.Name
                FROM Convene_Payment__c WHERE Gateway_Reference__c = :ref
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
    @AuraEnabled
    public static ConveneRegistrationService.PaymentResult completeTestPayment(String ref, String sig, String result, String last4, String returnUrl) {
        try {
            ConvenePaymentTypes.Outcome o = new ConveneTestGateway().parseWebhook(
                new Map<String, String>{ 'ref' => ref, 'sig' => sig, 'result' => result, 'last4' => last4 }, null);
            if (o.gatewayReference == null) {
                throw new ConveneRegistrationService.ConveneException(o.message);
            }
            return ConveneRegistrationService.applyPaymentOutcome(o, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> getBooking(String token) {
        try {
            Convene_Registration__c ref = ConveneRegistrationService.findByToken(token, false);
            Convene_Registration__c r = [
                SELECT Id, Name, Status__c, First_Name__c, Last_Name__c, Email__c, Amount__c, Ticket_Type__r.Name,
                    Event__c, Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Format__c, Event__r.Online_Join_Link__c,
                    (SELECT Session__c FROM Session_Registrations__r WHERE Status__c = 'Confirmed')
                FROM Convene_Registration__c WHERE Id = :ref.Id
            ];
            Set<Id> mine = new Set<Id>();
            for (Convene_Session_Registration__c sr : r.Session_Registrations__r) {
                mine.add(sr.Session__c);
            }
            List<Map<String, Object>> sessions = new List<Map<String, Object>>();
            for (Convene_Session__c s : [
                SELECT Id, Name, Start__c, End__c, Room__c, Capacity__c, Seats_Available__c, Track__r.Name
                FROM Convene_Session__c WHERE Event__c = :r.Event__c ORDER BY Start__c, Name
            ]) {
                sessions.add(new Map<String, Object>{
                    'id' => s.Id, 'name' => s.Name, 'start' => s.Start__c, 'end' => s.End__c, 'room' => s.Room__c, 'track' => s.Track__r.Name,
                    'selected' => mine.contains(s.Id),
                    'full' => !mine.contains(s.Id) && s.Capacity__c != null && s.Seats_Available__c <= 0
                });
            }
            Boolean confirmed = r.Status__c == ConveneRegistrationService.CONFIRMED;
            return new Map<String, Object>{
                'registrationNumber' => r.Name, 'status' => r.Status__c, 'name' => r.First_Name__c + ' ' + r.Last_Name__c,
                'email' => r.Email__c, 'amount' => r.Amount__c, 'ticket' => r.Ticket_Type__r.Name,
                'eventId' => r.Event__c, 'eventName' => r.Event__r.Name, 'start' => r.Event__r.Start__c, 'end' => r.Event__r.End__c,
                'venue' => r.Event__r.Venue__c, 'format' => r.Event__r.Format__c,
                'joinLink' => confirmed ? r.Event__r.Online_Join_Link__c : null,
                'sessions' => sessions, 'canChange' => confirmed && (r.Event__r.Start__c == null || System.now() < r.Event__r.Start__c)
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void cancelBooking(String token, String returnUrl) {
        try {
            ConveneRegistrationService.cancel(token, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void updateSessions(String token, List<String> sessionIds, String returnUrl) {
        try {
            ConveneRegistrationService.updateSessions(token, sessionIds, returnUrl);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static String joinWaitlist(String requestJson) {
        try {
            ConveneWaitlistService.JoinRequest req =
                (ConveneWaitlistService.JoinRequest) JSON.deserialize(requestJson, ConveneWaitlistService.JoinRequest.class);
            return ConveneWaitlistService.join(req);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    // ---------- helpers ----------

    private static Map<String, Object> eventSummary(Convene_Event__c e) {
        return new Map<String, Object>{
            'id' => e.Id, 'name' => e.Name, 'type' => e.Type__c, 'format' => e.Format__c, 'start' => e.Start__c, 'end' => e.End__c,
            'venue' => e.Venue__c, 'summary' => e.Summary__c, 'imageUrl' => e.Image_URL__c, 'capacity' => e.Capacity__c,
            'available' => e.Seats_Available__c, 'full' => e.Capacity__c != null && e.Seats_Available__c <= 0,
            'waitlistEnabled' => e.Waitlist_Enabled__c
        };
    }

    private static Boolean isOpen(Convene_Event__c e) {
        Datetime now = System.now();
        return (e.Registration_Opens__c == null || now >= e.Registration_Opens__c)
            && (e.Registration_Closes__c == null || now <= e.Registration_Closes__c)
            && (e.Start__c == null || now < e.Start__c);
    }

    private static AuraHandledException fail(Exception e) {
        String msg = e instanceof ConveneRegistrationService.ConveneException || e instanceof AuraHandledException
            ? e.getMessage()
            : 'Something went wrong. Please try again.';
        if (!(e instanceof ConveneRegistrationService.ConveneException)) {
            System.debug(LoggingLevel.ERROR, e.getTypeName() + ': ' + e.getMessage() + '\n' + e.getStackTraceString());
        }
        AuraHandledException ex = new AuraHandledException(msg);
        ex.setMessage(msg);
        return ex;
    }
}
