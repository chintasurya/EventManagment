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
            List<Assemvo_Event__c> evs = [
                SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Capacity__c FROM Assemvo_Event__c
                WHERE Name LIKE :term ORDER BY Start__c LIMIT 500
            ];
            Map<Id, Map<String, Integer>> counts = registrationCounts(new Map<Id, Assemvo_Event__c>(evs).keySet());
            List<Map<String, Object>> out = new List<Map<String, Object>>();
            for (Assemvo_Event__c e : evs) {
                String ph = AssemvoLifecycleService.phase(e, now);
                if (String.isNotBlank(filter) && filter != 'All' && filter != ph) {
                    continue;
                }
                Map<String, Integer> c = counts.containsKey(e.Id) ? counts.get(e.Id) : new Map<String, Integer>();
                out.add(new Map<String, Object>{
                    'id' => e.Id, 'name' => e.Name, 'type' => e.Type__c, 'format' => e.Format__c, 'status' => e.Status__c, 'phase' => ph,
                    'start' => e.Start__c, 'end' => e.End__c, 'venue' => e.Venue__c, 'capacity' => e.Capacity__c,
                    'registered' => n(c, 'registered'), 'attended' => n(c, 'attended'), 'waitlist' => n(c, 'waitlist'),
                    'ended' => e.End__c != null && e.End__c < now
                });
            }
            if (filter == 'Completed' || filter == 'Cancelled') {
                List<Map<String, Object>> reversed = new List<Map<String, Object>>();
                for (Integer k = out.size() - 1; k >= 0; k--) {
                    reversed.add(out[k]);
                }
                return reversed;
            }
            return out;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** Staff dashboard across all events: phases, registrations over time, attendance and fill. */
    @AuraEnabled
    public static Map<String, Object> getDashboard() {
        try {
            Datetime now = System.now();
            List<Assemvo_Event__c> evs = [SELECT Id, Name, Status__c, Start__c, End__c, Capacity__c FROM Assemvo_Event__c ORDER BY Start__c LIMIT 1000];
            Map<String, Integer> phases = new Map<String, Integer>{ 'Upcoming' => 0, 'In progress' => 0, 'Completed' => 0, 'On hold' => 0, 'Cancelled' => 0, 'Draft' => 0 };
            List<Assemvo_Event__c> completed = new List<Assemvo_Event__c>();
            List<Assemvo_Event__c> upcoming = new List<Assemvo_Event__c>();
            for (Assemvo_Event__c e : evs) {
                String ph = AssemvoLifecycleService.phase(e, now);
                phases.put(ph, phases.get(ph) + 1);
                if (ph == 'Completed') {
                    completed.add(e);
                } else if (ph == 'Upcoming' || ph == 'In progress') {
                    upcoming.add(e);
                }
            }
            Map<Id, Map<String, Integer>> counts = registrationCounts(new Map<Id, Assemvo_Event__c>(evs).keySet());

            List<Map<String, Object>> attendance = new List<Map<String, Object>>();
            Integer regDone = 0, attDone = 0;
            for (Integer k = completed.size() - 1; k >= 0 && attendance.size() < 8; k--) {
                Assemvo_Event__c e = completed[k];
                Map<String, Integer> c = counts.get(e.Id);
                attendance.add(new Map<String, Object>{ 'id' => e.Id, 'name' => e.Name, 'start' => e.Start__c, 'registered' => n(c, 'registered'), 'attended' => n(c, 'attended') });
                regDone += n(c, 'registered');
                attDone += n(c, 'attended');
            }
            List<Map<String, Object>> fill = new List<Map<String, Object>>();
            for (Assemvo_Event__c e : upcoming) {
                if (fill.size() >= 8) {
                    break;
                }
                Map<String, Integer> c = counts.get(e.Id);
                fill.add(new Map<String, Object>{ 'id' => e.Id, 'name' => e.Name, 'start' => e.Start__c, 'registered' => n(c, 'registered'),
                    'capacity' => e.Capacity__c, 'waitlist' => n(c, 'waitlist'), 'phase' => AssemvoLifecycleService.phase(e, now) });
            }

            Map<String, Integer> byDay = new Map<String, Integer>();
            Integer last30 = 0;
            for (AggregateResult ar : [
                SELECT DAY_ONLY(convertTimezone(Confirmed_At__c)) d, COUNT(Id) c FROM Assemvo_Registration__c
                WHERE Confirmed_At__c = LAST_N_DAYS:29 AND Status__c IN ('Confirmed', 'Cancelled') GROUP BY DAY_ONLY(convertTimezone(Confirmed_At__c))
            ]) {
                Integer c = (Integer) ar.get('c');
                byDay.put(String.valueOf((Date) ar.get('d')), c);
                last30 += c;
            }
            List<Map<String, Object>> days = new List<Map<String, Object>>();
            Date today = Date.today();
            for (Integer k = 29; k >= 0; k--) {
                Date d = today.addDays(-k);
                days.add(new Map<String, Object>{ 'date' => d, 'count' => byDay.containsKey(String.valueOf(d)) ? byDay.get(String.valueOf(d)) : 0 });
            }

            Decimal revenue = 0;
            for (AggregateResult ar : [
                SELECT SUM(Amount__c) amt, SUM(Refunded_Amount__c) ref FROM Assemvo_Payment__c
                WHERE CreatedDate = LAST_N_DAYS:29 AND Status__c IN ('Succeeded', 'Refunded', 'Partially Refunded')
            ]) {
                revenue = (ar.get('amt') == null ? 0 : (Decimal) ar.get('amt')) - (ar.get('ref') == null ? 0 : (Decimal) ar.get('ref'));
            }
            return new Map<String, Object>{
                'phases' => phases, 'registrationsByDay' => days, 'attendance' => attendance, 'fill' => fill,
                'registrations30' => last30, 'revenue30' => revenue,
                'attendanceRate' => regDone == 0 ? null : Math.round(attDone * 100.0 / regDone), 'noShows' => regDone - attDone
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> getEvent360(Id eventId) {
        try {
            Assemvo_Event__c e = [
                SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Venue__c, Summary__c, Capacity__c, Seats_Taken__c, Seats_Held__c,
                    Seats_Available__c, Registration_Opens__c, Registration_Closes__c, Online_Join_Link__c, Waitlist_Enabled__c, No_Shows_Processed__c,
                    Cancellation_Reason__c, Meeting_Id__c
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

            Map<Id, String> speakers = AssemvoSpeakers.namesBySession(eventId);
            List<Map<String, Object>> sessions = new List<Map<String, Object>>();
            for (Assemvo_Session__c s : [
                SELECT Id, Name, Start__c, End__c, Room__c, Capacity__c, Seats_Taken__c, Seats_Available__c, CME_Credits__c, Track__c, Track__r.Name, Track__r.Color__c
                FROM Assemvo_Session__c WHERE Event__c = :eventId ORDER BY Start__c, Name
            ]) {
                sessions.add(new Map<String, Object>{
                    'id' => s.Id, 'name' => s.Name, 'start' => s.Start__c, 'end' => s.End__c, 'room' => s.Room__c, 'capacity' => s.Capacity__c,
                    'taken' => s.Seats_Taken__c == null ? 0 : s.Seats_Taken__c, 'available' => s.Capacity__c == null ? null : s.Seats_Available__c,
                    'cme' => s.CME_Credits__c, 'track' => s.Track__r.Name, 'trackColor' => s.Track__r.Color__c,
                    'speakers' => speakers.get(s.Id)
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
                    'ended' => ended, 'siteUrl' => String.isBlank(site) ? null : site + '?view=event&id=' + e.Id,
                    'phase' => AssemvoLifecycleService.phase(e, now), 'virtual' => AssemvoMeetingService.isVirtual(e),
                    'cancellationReason' => e.Cancellation_Reason__c, 'meetingProvider' => activeProvider()
                },
                'kpis' => new Map<String, Object>{
                    'capacity' => e.Capacity__c, 'registered' => registered, 'attended' => attended, 'pending' => pending, 'cancelled' => cancelled,
                    'notYetCheckedIn' => registered - attended, 'noShows' => ended ? registered - attended : null, 'noShowEmailsSent' => noShowSent,
                    'waitlist' => waiting, 'revenue' => revenue - refunded, 'refunded' => refunded, 'held' => e.Seats_Held__c
                },
                'attendees' => attendees, 'sessions' => sessions, 'tickets' => tickets, 'waitlist' => waitlist,
                'speakers' => AssemvoSpeakers.forEvent(eventId, true)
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

    /** Adds an existing speaker to the event (sessionId blank) or to one of its sessions. */
    @AuraEnabled
    public static Id addSpeaker(Id eventId, Id speakerId, Id sessionId, String role) {
        try {
            return AssemvoSpeakers.link(eventId, speakerId, sessionId, role);
        } catch (AssemvoSpeakers.SpeakerException e) {
            throw err(e.getMessage());
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** Removes a speaker from the event or a session. The speaker's profile is kept for other events. */
    @AuraEnabled
    public static void removeSpeaker(Id linkId) {
        try {
            AssemvoSpeakers.unlink(linkId);
        } catch (AssemvoSpeakers.SpeakerException e) {
            throw err(e.getMessage());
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

    /** Draft, Published, On Hold or Completed. Publishing a virtual event creates its meeting link first. */
    @AuraEnabled
    public static String setStatus(Id eventId, String status) {
        try {
            String link;
            if (status == 'Published') {
                link = AssemvoMeetingService.ensureMeetingLink(eventId);
            }
            AssemvoLifecycleService.setStatus(eventId, status);
            return link;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void reschedule(Id eventId, Datetime newStart, Datetime newEnd, Boolean moveSessions, Boolean notifyRegistrants) {
        try {
            AssemvoLifecycleService.reschedule(eventId, newStart, newEnd, moveSessions == true, notifyRegistrants == true);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** Emails a themed invitation with a Register button to up to 100 addresses. */
    @AuraEnabled
    public static Integer sendInvitation(Id eventId, String recipients, String note) {
        try {
            Assemvo_Event__c e = [SELECT Status__c FROM Assemvo_Event__c WHERE Id = :eventId WITH USER_MODE];
            if (e.Status__c != 'Published') {
                throw err('Publish the event first, so the Register button works.');
            }
            List<String> emails = new List<String>();
            Set<String> seen = new Set<String>();
            Pattern valid = Pattern.compile('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$');
            for (String part : (recipients == null ? '' : recipients).split('[,;\\s]+')) {
                String a = part.trim().toLowerCase();
                if (String.isBlank(a) || seen.contains(a)) {
                    continue;
                }
                if (!valid.matcher(a).matches()) {
                    throw err('"' + part.trim() + '" is not a valid email address.');
                }
                seen.add(a);
                emails.add(a);
            }
            if (emails.isEmpty()) {
                throw err('Add at least one email address.');
            }
            if (emails.size() > 100) {
                throw err('Send to 100 addresses or fewer at a time.');
            }
            return AssemvoNotificationService.sendInvitation(eventId, emails, String.isBlank(note) ? null : note.trim().left(1000));
        } catch (Exception ex) {
            throw fail(ex);
        }
    }

    @AuraEnabled
    public static void cancelEvent(Id eventId, String reason, Boolean refundAndNotify) {
        try {
            AssemvoLifecycleService.cancelEvent(eventId, reason, refundAndNotify == true);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static String createMeetingLink(Id eventId) {
        try {
            String link = AssemvoMeetingService.ensureMeetingLink(eventId);
            if (link == null) {
                throw err('No active meeting provider. Set one up in Meeting settings, or paste a link in the event details.');
            }
            return link;
        } catch (Exception e) {
            throw fail(e);
        }
    }

    // ---------- meeting provider settings (plug and play) ----------

    /** Settings without secrets: the secret and private key are only reported as set or not set. */
    @AuraEnabled
    public static Map<String, Object> getMeetingSettings() {
        try {
            Assemvo_Meeting_Config__c c = AssemvoMeetingService.config();
            if (c == null) {
                return new Map<String, Object>{ 'provider' => 'Manual link', 'active' => false };
            }
            return new Map<String, Object>{
                'provider' => c.Provider__c, 'active' => c.Active__c, 'accountId' => c.Account_Id__c, 'tenantId' => c.Tenant_Id__c,
                'clientId' => c.Client_Id__c, 'organizer' => c.Organizer__c, 'serviceAccountEmail' => c.Service_Account_Email__c,
                'hasSecret' => String.isNotBlank(c.Client_Secret__c), 'hasKey' => String.isNotBlank(c.Private_Key__c),
                'lastTestResult' => c.Last_Test_Result__c, 'lastTested' => c.Last_Tested__c
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void saveMeetingSettings(String settingsJson) {
        try {
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(settingsJson);
            Assemvo_Meeting_Config__c c = AssemvoMeetingService.config();
            if (c == null) {
                c = new Assemvo_Meeting_Config__c(Name = 'Default');
            }
            c.Provider__c = (String) m.get('provider');
            c.Active__c = m.get('active') == true && c.Provider__c != 'Manual link';
            c.Account_Id__c = (String) m.get('accountId');
            c.Tenant_Id__c = (String) m.get('tenantId');
            c.Client_Id__c = (String) m.get('clientId');
            c.Organizer__c = (String) m.get('organizer');
            c.Service_Account_Email__c = (String) m.get('serviceAccountEmail');
            if (String.isNotBlank((String) m.get('clientSecret'))) {
                c.Client_Secret__c = (String) m.get('clientSecret');
            }
            if (String.isNotBlank((String) m.get('privateKey'))) {
                c.Private_Key__c = (String) m.get('privateKey');
            }
            Database.upsert(c, AccessLevel.USER_MODE);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static String testMeetingSettings() {
        Assemvo_Meeting_Config__c c = AssemvoMeetingService.config();
        String result;
        try {
            AssemvoMeetingProvider p = c == null ? null : AssemvoMeetingService.providerFor(c.Provider__c);
            if (p == null) {
                throw err('Choose Zoom, Microsoft Teams or Google Meet and save the keys first.');
            }
            result = p.testConnection(c);
        } catch (Exception e) {
            result = 'Failed: ' + e.getMessage();
        }
        if (c != null) {
            c.Last_Test_Result__c = result.left(255);
            c.Last_Tested__c = System.now();
            update c;
        }
        return result;
    }

    // ---------- payment gateway settings (Stripe) ----------

    /** Payment settings without secrets: keys are only reported as a short hint. */
    @AuraEnabled
    public static Map<String, Object> getPaymentSettings() {
        try {
            Assemvo_Integration_Config__c c = AssemvoIntegrations.config(AssemvoIntegrations.PAYMENT);
            String webhookUrl = AssemvoConfig.webhookUrl(AssemvoStripeGateway.NAME);
            if (c == null) {
                return new Map<String, Object>{ 'provider' => 'Test gateway', 'active' => false, 'currency' => 'usd', 'testMode' => true,
                    'hasWebhookSecret' => false, 'webhookUrl' => webhookUrl };
            }
            return new Map<String, Object>{
                'provider' => c.Provider__c, 'active' => c.Active__c, 'currency' => String.isBlank(c.Currency__c) ? 'usd' : c.Currency__c,
                'publishableKey' => c.Public_Key__c, 'keyHint' => AssemvoIntegrations.keyHint(c.Secret_Key__c),
                'hasWebhookSecret' => String.isNotBlank(c.Webhook_Secret__c),
                'testMode' => c.Secret_Key__c == null || c.Secret_Key__c.contains('_test_'),
                'webhookUrl' => webhookUrl,
                'lastTestResult' => c.Last_Test_Result__c, 'lastTested' => c.Last_Tested__c
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void savePaymentSettings(String settingsJson) {
        try {
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(settingsJson);
            Assemvo_Integration_Config__c c = AssemvoIntegrations.config(AssemvoIntegrations.PAYMENT);
            if (c == null) {
                c = new Assemvo_Integration_Config__c(Name = 'Payments', Kind__c = AssemvoIntegrations.PAYMENT);
            }
            c.Provider__c = AssemvoIntegrations.STRIPE;
            String secret = (String) m.get('secretKey');
            if (String.isNotBlank(secret)) {
                secret = secret.trim();
                if (!Pattern.matches('(sk|rk)_(test|live)_[A-Za-z0-9]{10,160}', secret)) {
                    throw err('That does not look like a Stripe secret key (it starts with sk_test_ or sk_live_).');
                }
                c.Secret_Key__c = secret;
            }
            String hook = (String) m.get('webhookSecret');
            if (String.isNotBlank(hook)) {
                if (!hook.trim().startsWith('whsec_')) {
                    throw err('The webhook signing secret starts with whsec_.');
                }
                c.Webhook_Secret__c = hook.trim();
            }
            String pk = (String) m.get('publishableKey');
            c.Public_Key__c = String.isBlank(pk) ? null : pk.trim();
            String cur = (String) m.get('currency');
            c.Currency__c = String.isBlank(cur) ? 'usd' : cur.trim().toLowerCase().left(3);
            c.Active__c = m.get('active') == true && String.isNotBlank(c.Secret_Key__c);
            if (m.get('active') == true && String.isBlank(c.Secret_Key__c)) {
                throw err('Add the Stripe secret key before switching Stripe on.');
            }
            Database.upsert(c, AccessLevel.USER_MODE);
            AssemvoIntegrations.clearCache();
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static String testPaymentSettings() {
        Assemvo_Integration_Config__c c = AssemvoIntegrations.config(AssemvoIntegrations.PAYMENT);
        String result;
        try {
            if (c == null || String.isBlank(c.Secret_Key__c)) {
                throw err('Save a Stripe secret key first.');
            }
            result = AssemvoStripeGateway.testConnection(c);
        } catch (Exception e) {
            result = 'Failed: ' + e.getMessage();
        }
        if (c != null) {
            c.Last_Test_Result__c = result.left(255);
            c.Last_Tested__c = System.now();
            update c;
        }
        return result;
    }

    private static String activeProvider() {
        Assemvo_Meeting_Config__c c = AssemvoMeetingService.config();
        return c != null && c.Active__c ? c.Provider__c : null;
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
        return err((e instanceof AssemvoRegistrationService.AssemvoException || e instanceof AssemvoLifecycleService.LifecycleException || e instanceof AssemvoMeetingService.MeetingException || e instanceof AssemvoStripeGateway.StripeException) ? e.getMessage() : e.getTypeName() + ': ' + e.getMessage());
    }
}
