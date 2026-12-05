/**
 * Apex for the Event 360 staff workspace (assemvoEvent360). Runs with the staff user's sharing and
 * permissions. Creating and editing records happens in the component through Lightning record
 * forms; this class supplies the 360 view, check-in, and the bulk actions.
 */
public with sharing class AssemvoStaffController {

    @AuraEnabled
    public static List<Map<String, Object>> listEvents(String search, String filter) {
        try {
            String term = String.isBlank(search) ? '%' : '%' + search.trim() + '%';
            Datetime now = System.now();
            List<Assemvo_Event__c> evs;
            if (filter == 'Past') {
                evs = [SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Capacity__c FROM Assemvo_Event__c
                       WHERE Name LIKE :term AND End__c < :now ORDER BY Start__c DESC LIMIT 200];
            } else if (filter == 'Draft') {
                evs = [SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Capacity__c FROM Assemvo_Event__c
                       WHERE Name LIKE :term AND Status__c = 'Draft' ORDER BY Start__c LIMIT 200];
            } else if (filter == 'All') {
                evs = [SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Capacity__c FROM Assemvo_Event__c
                       WHERE Name LIKE :term ORDER BY Start__c DESC LIMIT 200];
            } else {
                evs = [SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Capacity__c FROM Assemvo_Event__c
                       WHERE Name LIKE :term AND (End__c = null OR End__c >= :now) ORDER BY Start__c LIMIT 200];
            }
            Map<Id, Map<String, Integer>> counts = registrationCounts(new Map<Id, Assemvo_Event__c>(evs).keySet());
            List<Map<String, Object>> out = new List<Map<String, Object>>();
            for (Assemvo_Event__c e : evs) {
                Map<String, Integer> c = counts.containsKey(e.Id) ? counts.get(e.Id) : new Map<String, Integer>();
                out.add(new Map<String, Object>{
                    'id' => e.Id, 'name' => e.Name, 'type' => e.Type__c, 'format' => e.Format__c, 'status' => e.Status__c,
                    'start' => e.Start__c, 'end' => e.End__c, 'venue' => e.Venue__c, 'capacity' => e.Capacity__c,
                    'registered' => n(c, 'registered'), 'attended' => n(c, 'attended'), 'waitlist' => n(c, 'waitlist'),
                    'ended' => e.End__c != null && e.End__c < now
                });
            }
            return out;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> getEvent360(Id eventId) {
        try {
            Assemvo_Event__c e = [
                SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Summary__c, Capacity__c, Seats_Taken__c, Seats_Held__c,
                    Seats_Available__c, Registration_Opens__c, Registration_Closes__c, Online_Join_Link__c, Waitlist_Enabled__c, No_Shows_Processed__c
                FROM Assemvo_Event__c WHERE Id = :eventId
            ];
            Datetime now = System.now();
            Boolean ended = e.End__c != null && e.End__c < now;

            List<Map<String, Object>> attendees = new List<Map<String, Object>>();
            Integer registered = 0, attended = 0, pending = 0, cancelled = 0, noShowSent = 0;
            Map<Id, Integer> soldByTicket = new Map<Id, Integer>();
            for (Assemvo_Registration__c r : [
                SELECT Id, Name, First_Name__c, Last_Name__c, Email__c, Phone__c, Attendee_Type__c, Status__c, Amount__c, Attended__c, Attended_At__c,
                    Check_In_Code__c, No_Show_Email_Sent__c, Ticket_Type__c, Ticket_Type__r.Name, Session_Count__c, CreatedDate
                FROM Assemvo_Registration__c WHERE Event__c = :eventId AND Status__c != 'Expired' ORDER BY Last_Name__c, First_Name__c LIMIT 2000
            ]) {
                if (r.Status__c == 'Confirmed') {
                    registered++;
                    if (r.Attended__c) {
                        attended++;
                    }
                    if (r.No_Show_Email_Sent__c) {
                        noShowSent++;
                    }
                    soldByTicket.put(r.Ticket_Type__c, (soldByTicket.containsKey(r.Ticket_Type__c) ? soldByTicket.get(r.Ticket_Type__c) : 0) + 1);
                } else if (r.Status__c == 'Pending Payment') {
                    pending++;
                } else if (r.Status__c == 'Cancelled') {
                    cancelled++;
                }
                attendees.add(new Map<String, Object>{
                    'id' => r.Id, 'number' => r.Name, 'name' => r.First_Name__c + ' ' + r.Last_Name__c, 'email' => r.Email__c,
                    'phone' => r.Phone__c, 'attendeeType' => r.Attendee_Type__c, 'status' => r.Status__c, 'amount' => r.Amount__c,
                    'attended' => r.Attended__c, 'attendedAt' => r.Attended_At__c, 'code' => r.Check_In_Code__c,
                    'noShowSent' => r.No_Show_Email_Sent__c, 'ticket' => r.Ticket_Type__r.Name, 'sessions' => r.Session_Count__c,
                    'registeredAt' => r.CreatedDate
                });
            }

            Decimal revenue = 0, refunded = 0;
            for (AggregateResult ar : [
                SELECT SUM(Amount__c) amt, SUM(Refunded_Amount__c) ref FROM Assemvo_Payment__c
                WHERE Registration__r.Event__c = :eventId AND Status__c IN ('Succeeded', 'Refunded', 'Partially Refunded')
            ]) {
                revenue = ar.get('amt') == null ? 0 : (Decimal) ar.get('amt');
                refunded = ar.get('ref') == null ? 0 : (Decimal) ar.get('ref');
            }

            Map<Id, List<String>> speakers = new Map<Id, List<String>>();
            for (Assemvo_Session_Speaker__c ss : [SELECT Session__c, Speaker__r.Name FROM Assemvo_Session_Speaker__c WHERE Session__r.Event__c = :eventId]) {
                if (!speakers.containsKey(ss.Session__c)) {
                    speakers.put(ss.Session__c, new List<String>());
                }
                speakers.get(ss.Session__c).add(ss.Speaker__r.Name);
            }
            List<Map<String, Object>> sessions = new List<Map<String, Object>>();
            for (Assemvo_Session__c s : [
                SELECT Id, Name, Start__c, End__c, Room__c, Capacity__c, Seats_Taken__c, Seats_Available__c, CME_Credits__c, Track__c, Track__r.Name, Track__r.Color__c
                FROM Assemvo_Session__c WHERE Event__c = :eventId ORDER BY Start__c, Name
            ]) {
                sessions.add(new Map<String, Object>{
                    'id' => s.Id, 'name' => s.Name, 'start' => s.Start__c, 'end' => s.End__c, 'room' => s.Room__c, 'capacity' => s.Capacity__c,
                    'taken' => s.Seats_Taken__c == null ? 0 : s.Seats_Taken__c, 'available' => s.Capacity__c == null ? null : s.Seats_Available__c,
                    'cme' => s.CME_Credits__c, 'track' => s.Track__r.Name, 'trackColor' => s.Track__r.Color__c,
                    'speakers' => speakers.containsKey(s.Id) ? String.join(speakers.get(s.Id), ', ') : null
                });
            }

            List<Map<String, Object>> tickets = new List<Map<String, Object>>();
            for (Assemvo_Ticket_Type__c t : [SELECT Id, Name, Price__c, Audience__c, Active__c FROM Assemvo_Ticket_Type__c WHERE Event__c = :eventId ORDER BY Sort_Order__c, Price__c]) {
                tickets.add(new Map<String, Object>{ 'id' => t.Id, 'name' => t.Name, 'price' => t.Price__c, 'audience' => t.Audience__c,
                    'active' => t.Active__c, 'sold' => soldByTicket.containsKey(t.Id) ? soldByTicket.get(t.Id) : 0 });
            }

            List<Map<String, Object>> waitlist = new List<Map<String, Object>>();
            Integer waiting = 0;
            for (Assemvo_Waitlist_Entry__c w : [
                SELECT Id, First_Name__c, Last_Name__c, Email__c, Status__c, Preferences__c, Session__r.Name, Invited_At__c, CreatedDate
                FROM Assemvo_Waitlist_Entry__c WHERE Event__c = :eventId ORDER BY CreatedDate LIMIT 1000
            ]) {
                if (w.Status__c == 'Waiting') {
                    waiting++;
                }
                waitlist.add(new Map<String, Object>{ 'id' => w.Id, 'name' => w.First_Name__c + ' ' + w.Last_Name__c, 'email' => w.Email__c,
                    'status' => w.Status__c, 'session' => w.Session__r.Name, 'preferences' => w.Preferences__c, 'invitedAt' => w.Invited_At__c, 'joinedAt' => w.CreatedDate });
            }

            String site = AssemvoConfig.siteUrl();
            return new Map<String, Object>{
                'event' => new Map<String, Object>{
                    'id' => e.Id, 'name' => e.Name, 'type' => e.Type__c, 'format' => e.Format__c, 'status' => e.Status__c,
                    'start' => e.Start__c, 'end' => e.End__c, 'venue' => e.Venue__c, 'summary' => e.Summary__c, 'capacity' => e.Capacity__c,
                    'joinLink' => e.Online_Join_Link__c, 'waitlistEnabled' => e.Waitlist_Enabled__c, 'noShowsProcessed' => e.No_Shows_Processed__c,
                    'ended' => ended, 'siteUrl' => String.isBlank(site) ? null : site + '?view=event&id=' + e.Id
                },
                'kpis' => new Map<String, Object>{
                    'capacity' => e.Capacity__c, 'registered' => registered, 'attended' => attended, 'pending' => pending, 'cancelled' => cancelled,
                    'notYetCheckedIn' => registered - attended, 'noShows' => ended ? registered - attended : null, 'noShowEmailsSent' => noShowSent,
                    'waitlist' => waiting, 'revenue' => revenue - refunded, 'refunded' => refunded, 'held' => e.Seats_Held__c
                },
                'attendees' => attendees, 'sessions' => sessions, 'tickets' => tickets, 'waitlist' => waitlist
            };
        } catch (Exception ex) {
            throw fail(ex);
        }
    }

    /** Accepts the code or the full link scanned from the QR code. */
    @AuraEnabled
    public static Map<String, Object> checkIn(String codeOrLink) {
        try {
            String code = codeOrLink == null ? '' : codeOrLink.trim();
            if (code.containsIgnoreCase('c__checkin=')) {
                code = code.substringAfter('c__checkin=').substringBefore('&');
            }
            code = code.toUpperCase().replaceAll('[^A-Z0-9]', '');
            Map<String, Object> out = new Map<String, Object>{ 'code' => code };
            List<Assemvo_Registration__c> regs = String.isBlank(code) ? new List<Assemvo_Registration__c>() : [
                SELECT Id, First_Name__c, Last_Name__c, Email__c, Status__c, Attended__c, Attended_At__c, Event__c, Event__r.Name, Ticket_Type__r.Name
                FROM Assemvo_Registration__c WHERE Check_In_Code__c = :code LIMIT 1
            ];
            if (regs.isEmpty()) {
                out.put('result', 'NOT_FOUND');
                return out;
            }
            Assemvo_Registration__c r = regs[0];
            out.putAll(new Map<String, Object>{ 'registrationId' => r.Id, 'name' => r.First_Name__c + ' ' + r.Last_Name__c, 'email' => r.Email__c,
                'eventId' => r.Event__c, 'eventName' => r.Event__r.Name, 'ticket' => r.Ticket_Type__r.Name, 'status' => r.Status__c });
            if (r.Status__c != 'Confirmed') {
                out.put('result', 'NOT_CONFIRMED');
            } else if (r.Attended__c) {
                out.put('result', 'ALREADY');
                out.put('attendedAt', r.Attended_At__c);
            } else {
                r.Attended__c = true;
                r.Attended_At__c = System.now();
                Database.update(r, AccessLevel.USER_MODE);
                out.put('result', 'CHECKED_IN');
                out.put('attendedAt', r.Attended_At__c);
            }
            return out;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void setAttendance(Id registrationId, Boolean attended) {
        try {
            Assemvo_Registration__c r = [SELECT Id, Status__c FROM Assemvo_Registration__c WHERE Id = :registrationId];
            if (attended && r.Status__c != 'Confirmed') {
                throw err('Only confirmed registrations can be checked in.');
            }
            r.Attended__c = attended;
            r.Attended_At__c = attended ? System.now() : null;
            Database.update(r, AccessLevel.USER_MODE);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void cancelRegistration(Id registrationId) {
        try {
            Assemvo_Registration__c r = [SELECT Id FROM Assemvo_Registration__c WHERE Id = :registrationId];
            AssemvoRegistrationService.cancelById(r.Id, AssemvoConfig.siteUrl());
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Integer sendNoShowEmails(Id eventId) {
        try {
            Assemvo_Event__c e = [SELECT Id, End__c FROM Assemvo_Event__c WHERE Id = :eventId];
            if (e.End__c == null || e.End__c > System.now()) {
                throw err('No-show follow-ups can be sent after the event ends.');
            }
            return AssemvoNoShowService.sendForEvent(e.Id);
        } catch (Exception ex) {
            throw fail(ex);
        }
    }

    @AuraEnabled
    public static Integer inviteWaitlist(Id eventId) {
        try {
            Assemvo_Event__c e = [SELECT Id FROM Assemvo_Event__c WHERE Id = :eventId];
            return AssemvoWaitlistService.inviteAll(e.Id, AssemvoConfig.siteUrl());
        } catch (Exception ex) {
            throw fail(ex);
        }
    }

    @AuraEnabled
    public static void setStatus(Id eventId, String status) {
        try {
            if (!new Set<String>{ 'Draft', 'Published', 'Closed', 'Cancelled' }.contains(status)) {
                throw err('Unknown status.');
            }
            Database.update(new Assemvo_Event__c(Id = eventId, Status__c = status), AccessLevel.USER_MODE);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** QR outline for an attendee (shown in the 360 view so staff can resend or print it). */
    @AuraEnabled
    public static List<String> getQr(Id registrationId) {
        try {
            Assemvo_Registration__c r = [SELECT Check_In_Code__c FROM Assemvo_Registration__c WHERE Id = :registrationId];
            return String.isBlank(r.Check_In_Code__c) ? new List<String>() : AssemvoQrCode.encode(AssemvoConfig.checkInUrl(r.Check_In_Code__c));
        } catch (Exception e) {
            throw fail(e);
        }
    }

    // ---------- helpers ----------

    private static Map<Id, Map<String, Integer>> registrationCounts(Set<Id> eventIds) {
        Map<Id, Map<String, Integer>> out = new Map<Id, Map<String, Integer>>();
        for (Id id : eventIds) {
            out.put(id, new Map<String, Integer>{ 'registered' => 0, 'attended' => 0, 'waitlist' => 0 });
        }
        for (AggregateResult ar : [
            SELECT Event__c ev, Attended__c att, COUNT(Id) c FROM Assemvo_Registration__c
            WHERE Event__c IN :eventIds AND Status__c = 'Confirmed' GROUP BY Event__c, Attended__c
        ]) {
            Map<String, Integer> m = out.get((Id) ar.get('ev'));
            Integer c = (Integer) ar.get('c');
            m.put('registered', m.get('registered') + c);
            if ((Boolean) ar.get('att')) {
                m.put('attended', m.get('attended') + c);
            }
        }
        for (AggregateResult ar : [
            SELECT Event__c ev, COUNT(Id) c FROM Assemvo_Waitlist_Entry__c WHERE Event__c IN :eventIds AND Status__c = 'Waiting' GROUP BY Event__c
        ]) {
            out.get((Id) ar.get('ev')).put('waitlist', (Integer) ar.get('c'));
        }
        return out;
    }

    private static Integer n(Map<String, Integer> m, String k) {
        return m.containsKey(k) ? m.get(k) : 0;
    }

    private static AuraHandledException err(String msg) {
        AuraHandledException ex = new AuraHandledException(msg);
        ex.setMessage(msg);
        return ex;
    }

    private static AuraHandledException fail(Exception e) {
        if (e instanceof AuraHandledException) {
            return (AuraHandledException) e;
        }
        return err(e instanceof AssemvoRegistrationService.AssemvoException ? e.getMessage() : e.getTypeName() + ': ' + e.getMessage());
    }
}
