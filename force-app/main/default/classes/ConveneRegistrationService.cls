/**
 * Core booking logic for Convene: registration with duplicate and capacity checks, seat holds
 * while paying, payment outcomes, change and cancel with refunds, and hold expiry.
 *
 * Runs without sharing because the public site's guest user calls it through
 * ConveneSiteController; every input is validated here and prices always come from the server.
 * Order of work in each method: locking queries and checks, then any gateway callout, then DML.
 */
public without sharing class ConveneRegistrationService {
    public class ConveneException extends Exception {}

    public static final String CONFIRMED = 'Confirmed';
    public static final String PENDING = 'Pending Payment';
    public static final String CANCELLED = 'Cancelled';
    public static final String EXPIRED = 'Expired';

    public class RegisterRequest {
        public String eventId;
        public String ticketTypeId;
        public List<String> sessionIds;
        public String firstName;
        public String lastName;
        public String email;
        public String phone;
        public String attendeeType;
        public String returnUrl;
    }

    public class RegisterResult {
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        @AuraEnabled public String registrationId;
        @AuraEnabled public String registrationNumber;
        @AuraEnabled public String manageToken;
        @AuraEnabled public String paymentUrl;
        @AuraEnabled public Decimal amount;
    }

    // ---------- Register ----------

    public static RegisterResult register(RegisterRequest req) {
        validate(req);
        expireHolds(req.eventId);

        RegisterResult res = new RegisterResult();
        Datetime now = System.now();
        Convene_Event__c ev = lockEvent(req.eventId);
        if (ev.Status__c != 'Published') {
            throw new ConveneException('Registration is not open for this event.');
        }
        if (ev.Registration_Opens__c != null && now < ev.Registration_Opens__c) {
            throw new ConveneException('Registration has not opened yet.');
        }
        if ((ev.Registration_Closes__c != null && now > ev.Registration_Closes__c) || (ev.Start__c != null && now > ev.Start__c)) {
            throw new ConveneException('Registration for this event has closed.');
        }

        List<Convene_Ticket_Type__c> tickets = [
            SELECT Id, Name, Price__c FROM Convene_Ticket_Type__c
            WHERE Id = :req.ticketTypeId AND Event__c = :ev.Id AND Active__c = true
        ];
        if (tickets.isEmpty()) {
            throw new ConveneException('Please choose a ticket type.');
        }
        Convene_Ticket_Type__c ticket = tickets[0];

        String email = req.email.trim().toLowerCase();
        String key = ev.Id + ':' + email;
        if (![SELECT Id FROM Convene_Registration__c WHERE Unique_Key__c = :key LIMIT 1].isEmpty()) {
            res.status = 'DUPLICATE';
            res.message = 'You are already registered for this event. Use the link in your confirmation email to change or cancel.';
            return res;
        }

        List<Convene_Session__c> sessions = lockSessions(ev.Id, req.sessionIds);
        checkClashes(sessions);
        if (ev.Capacity__c != null && available(ev.Capacity__c, ev.Seats_Taken__c, ev.Seats_Held__c) < 1) {
            res.status = 'FULL';
            res.message = 'This event is fully booked. Join the waitlist and we will invite you first when a seat opens.';
            return res;
        }
        for (Convene_Session__c s : sessions) {
            if (s.Capacity__c != null && available(s.Capacity__c, s.Seats_Taken__c, s.Seats_Held__c) < 1) {
                res.status = 'SESSION_FULL';
                res.message = '"' + s.Name + '" is full. Choose another session or join its waitlist.';
                return res;
            }
        }

        Decimal amount = ticket.Price__c == null ? 0 : ticket.Price__c;
        Boolean free = amount == 0;
        List<Contact> contacts = [SELECT Id FROM Contact WHERE Email = :email ORDER BY CreatedDate LIMIT 1];
        String token = newToken();

        Convene_Registration__c reg = new Convene_Registration__c(
            Event__c = ev.Id,
            Ticket_Type__c = ticket.Id,
            First_Name__c = req.firstName.trim(),
            Last_Name__c = req.lastName.trim(),
            Email__c = email,
            Phone__c = req.phone,
            Attendee_Type__c = req.attendeeType,
            Amount__c = amount,
            Unique_Key__c = key,
            Manage_Token_Hash__c = hash(token),
            Status__c = free ? CONFIRMED : PENDING,
            Confirmed_At__c = free ? now : null,
            Hold_Expires__c = free ? null : now.addMinutes(ConveneConfig.holdMinutes())
        );

        // Gateway callout (if any) happens before the first DML.
        Convene_Payment__c payment;
        ConvenePaymentTypes.PaymentSession paySession;
        if (!free) {
            Convene_Payment_Gateway__mdt cfg = ConvenePaymentRouter.configFor(ev.Payment_Gateway__c);
            payment = new Convene_Payment__c(Gateway__c = cfg.DeveloperName, Amount__c = amount, Status__c = 'Initiated',
                Idempotency_Key__c = newToken().substring(0, 40));
            paySession = ConvenePaymentRouter.adapterFor(cfg.DeveloperName).createPayment(payment, reg, req.returnUrl);
            payment.Gateway_Reference__c = paySession.gatewayReference;
        }

        if (contacts.isEmpty()) {
            Contact c = new Contact(FirstName = reg.First_Name__c, LastName = reg.Last_Name__c, Email = email, Phone = req.phone);
            // Matched on email above; allow saving past name-based duplicate alerts (different people can share a name).
            Database.DMLOptions dml = new Database.DMLOptions();
            dml.DuplicateRuleHeader.allowSave = true;
            Database.insert(c, dml);
            reg.Contact__c = c.Id;
        } else {
            reg.Contact__c = contacts[0].Id;
        }
        insert reg;

        List<Convene_Session_Registration__c> picks = new List<Convene_Session_Registration__c>();
        for (Convene_Session__c s : sessions) {
            picks.add(new Convene_Session_Registration__c(Registration__c = reg.Id, Session__c = s.Id,
                Status__c = free ? 'Confirmed' : 'Held', Unique_Key__c = reg.Id + ':' + s.Id));
            if (free) {
                s.Seats_Taken__c = nz(s.Seats_Taken__c) + 1;
            } else {
                s.Seats_Held__c = nz(s.Seats_Held__c) + 1;
            }
        }
        insert picks;
        if (free) {
            ev.Seats_Taken__c = nz(ev.Seats_Taken__c) + 1;
        } else {
            ev.Seats_Held__c = nz(ev.Seats_Held__c) + 1;
        }
        update ev;
        update sessions;

        res.registrationId = reg.Id;
        res.registrationNumber = [SELECT Name FROM Convene_Registration__c WHERE Id = :reg.Id].Name;
        res.amount = amount;
        if (free) {
            res.status = 'CONFIRMED';
            res.manageToken = token;
            ConveneNotificationService.sendConfirmation(reg.Id, token, req.returnUrl);
        } else {
            payment.Registration__c = reg.Id;
            insert payment;
            res.status = 'PAYMENT_REQUIRED';
            res.paymentUrl = paySession.redirectUrl;
        }
        return res;
    }

    // ---------- Payment outcome (webhook or test gateway) ----------

    public class PaymentResult {
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        @AuraEnabled public String registrationNumber;
        @AuraEnabled public String manageToken;
    }

    public static PaymentResult applyPaymentOutcome(ConvenePaymentTypes.Outcome outcome, String returnUrl) {
        PaymentResult pr = new PaymentResult();
        if (outcome == null || String.isBlank(outcome.gatewayReference)) {
            throw new ConveneException(outcome != null && outcome.message != null ? outcome.message : 'Unknown payment.');
        }
        List<Convene_Payment__c> payments = [
            SELECT Id, Status__c, Amount__c, Gateway__c, Registration__c
            FROM Convene_Payment__c WHERE Gateway_Reference__c = :outcome.gatewayReference FOR UPDATE
        ];
        if (payments.isEmpty()) {
            throw new ConveneException('Payment not found.');
        }
        Convene_Payment__c p = payments[0];
        Convene_Registration__c reg = lockRegistration(p.Registration__c);
        pr.registrationNumber = reg.Name;
        if (p.Status__c != 'Initiated') {
            // Same webhook delivered twice: nothing more to do.
            pr.status = p.Status__c == 'Succeeded' ? 'CONFIRMED' : 'ALREADY_PROCESSED';
            pr.message = 'This payment was already processed.';
            return pr;
        }
        Convene_Event__c ev = lockEvent(reg.Event__c);
        List<Convene_Session_Registration__c> picks = activePicks(reg.Id);
        Map<Id, Convene_Session__c> sessions = lockSessionsById(picks);

        if (!outcome.success) {
            p.Status__c = 'Failed';
            update p;
            if (reg.Status__c == PENDING) {
                releaseHold(reg, ev, picks, sessions);
            }
            pr.status = 'DECLINED';
            pr.message = 'The payment was declined. Your seat has been released; you can try again.';
            return pr;
        }

        Boolean seatOk = reg.Status__c == PENDING;
        if (!seatOk && reg.Status__c == EXPIRED) {
            // Hold lapsed before the gateway confirmed: take a seat if one is still free.
            seatOk = ev.Capacity__c == null || available(ev.Capacity__c, ev.Seats_Taken__c, ev.Seats_Held__c) >= 1;
            for (Convene_Session__c s : sessions.values()) {
                if (s.Capacity__c != null && available(s.Capacity__c, s.Seats_Taken__c, s.Seats_Held__c) < 1) {
                    seatOk = false;
                }
            }
        }
        if (!seatOk) {
            ConvenePaymentTypes.Outcome refund = ConvenePaymentRouter.adapterFor(p.Gateway__c).refund(p, p.Amount__c, 'Seat no longer available');
            p.Status__c = refund.success ? 'Refunded' : 'Succeeded';
            p.Token__c = outcome.token;
            p.Last4__c = outcome.last4;
            p.Refunded_Amount__c = refund.success ? p.Amount__c : 0;
            update p;
            insert new Convene_Refund__c(Payment__c = p.Id, Amount__c = p.Amount__c, Reason__c = 'Seat no longer available',
                Status__c = refund.success ? 'Succeeded' : 'Failed', Gateway_Reference__c = refund.gatewayReference);
            pr.status = 'REFUNDED';
            pr.message = 'Sorry, the last seat was taken while you were paying. Your payment has been refunded.';
            return pr;
        }

        Boolean wasPending = reg.Status__c == PENDING;
        String token = newToken();
        p.Status__c = 'Succeeded';
        p.Token__c = outcome.token;
        p.Last4__c = outcome.last4;
        update p;
        for (Convene_Session_Registration__c sr : picks) {
            Convene_Session__c s = sessions.get(sr.Session__c);
            if (wasPending) {
                s.Seats_Held__c = minusOne(s.Seats_Held__c);
            }
            s.Seats_Taken__c = nz(s.Seats_Taken__c) + 1;
            sr.Status__c = 'Confirmed';
        }
        if (wasPending) {
            ev.Seats_Held__c = minusOne(ev.Seats_Held__c);
        }
        ev.Seats_Taken__c = nz(ev.Seats_Taken__c) + 1;
        reg.Status__c = CONFIRMED;
        reg.Confirmed_At__c = System.now();
        reg.Hold_Expires__c = null;
        reg.Manage_Token_Hash__c = hash(token);
        reg.Unique_Key__c = reg.Event__c + ':' + reg.Email__c;
        update ev;
        update sessions.values();
        update picks;
        update reg;
        ConveneNotificationService.sendConfirmation(reg.Id, token, returnUrl);
        pr.status = 'CONFIRMED';
        pr.manageToken = token;
        pr.message = 'Payment received. You are registered.';
        return pr;
    }

    // ---------- Manage booking ----------

    public static Convene_Registration__c findByToken(String token, Boolean forUpdate) {
        if (String.isBlank(token) || token.length() < 32) {
            throw new ConveneException('This link is not valid.');
        }
        String h = hash(token);
        List<Convene_Registration__c> regs = forUpdate
            ? [SELECT Id, Name, Event__c, Status__c, Email__c, Amount__c, Unique_Key__c FROM Convene_Registration__c WHERE Manage_Token_Hash__c = :h LIMIT 1 FOR UPDATE]
            : [SELECT Id, Name, Event__c, Status__c, Email__c, Amount__c, Unique_Key__c FROM Convene_Registration__c WHERE Manage_Token_Hash__c = :h LIMIT 1];
        if (regs.isEmpty()) {
            throw new ConveneException('This link is not valid or has expired.');
        }
        return regs[0];
    }

    public static void cancel(String token, String returnUrl) {
        Convene_Registration__c reg = findByToken(token, true);
        if (reg.Status__c != CONFIRMED) {
            throw new ConveneException('This registration is already ' + reg.Status__c.toLowerCase() + '.');
        }
        Convene_Event__c ev = lockEvent(reg.Event__c);
        List<Convene_Session_Registration__c> picks = activePicks(reg.Id);
        Map<Id, Convene_Session__c> sessions = lockSessionsById(picks);
        List<Convene_Payment__c> paid = [
            SELECT Id, Gateway__c, Amount__c, Refunded_Amount__c FROM Convene_Payment__c
            WHERE Registration__c = :reg.Id AND Status__c = 'Succeeded' FOR UPDATE
        ];

        // Refund callouts first, then DML (cancellation and refunds reuse the gateway adapter).
        List<Convene_Refund__c> refunds = new List<Convene_Refund__c>();
        Boolean beforeStart = ev.Start__c == null || System.now() < ev.Start__c;
        for (Convene_Payment__c p : paid) {
            if (!beforeStart) {
                continue;
            }
            Decimal amt = p.Amount__c - nz(p.Refunded_Amount__c);
            ConvenePaymentTypes.Outcome o = ConvenePaymentRouter.adapterFor(p.Gateway__c).refund(p, amt, 'Cancelled by attendee');
            refunds.add(new Convene_Refund__c(Payment__c = p.Id, Amount__c = amt, Reason__c = 'Cancelled by attendee',
                Status__c = o.success ? 'Succeeded' : 'Failed', Gateway_Reference__c = o.gatewayReference));
            if (o.success) {
                p.Status__c = 'Refunded';
                p.Refunded_Amount__c = p.Amount__c;
            }
        }

        Set<Id> freedSessions = new Set<Id>();
        for (Convene_Session_Registration__c sr : picks) {
            Convene_Session__c s = sessions.get(sr.Session__c);
            s.Seats_Taken__c = minusOne(s.Seats_Taken__c);
            sr.Status__c = 'Cancelled';
            freedSessions.add(s.Id);
        }
        ev.Seats_Taken__c = minusOne(ev.Seats_Taken__c);
        reg.Status__c = CANCELLED;
        reg.Cancelled_At__c = System.now();
        reg.Unique_Key__c = reg.Unique_Key__c + ':cancelled:' + reg.Id;
        update ev;
        update sessions.values();
        update picks;
        update reg;
        update paid;
        insert refunds;
        ConveneNotificationService.sendCancellation(reg.Id, returnUrl);
        ConveneWaitlistService.inviteNext(ev.Id, freedSessions, returnUrl);
    }

    public static void updateSessions(String token, List<String> sessionIds, String returnUrl) {
        Convene_Registration__c reg = findByToken(token, true);
        if (reg.Status__c != CONFIRMED) {
            throw new ConveneException('Only confirmed registrations can be changed.');
        }
        Set<Id> wanted = new Set<Id>();
        for (String s : sessionIds == null ? new List<String>() : sessionIds) {
            wanted.add(Id.valueOf(s));
        }
        List<Convene_Session_Registration__c> all = [
            SELECT Id, Session__c, Status__c FROM Convene_Session_Registration__c WHERE Registration__c = :reg.Id FOR UPDATE
        ];
        Map<Id, Convene_Session_Registration__c> bySession = new Map<Id, Convene_Session_Registration__c>();
        for (Convene_Session_Registration__c sr : all) {
            bySession.put(sr.Session__c, sr);
        }
        Set<Id> touched = new Set<Id>(wanted);
        touched.addAll(bySession.keySet());
        Map<Id, Convene_Session__c> sessions = new Map<Id, Convene_Session__c>([
            SELECT Id, Name, Event__c, Start__c, End__c, Capacity__c, Seats_Taken__c, Seats_Held__c
            FROM Convene_Session__c WHERE Id IN :touched AND Event__c = :reg.Event__c FOR UPDATE
        ]);
        List<Convene_Session__c> chosen = new List<Convene_Session__c>();
        for (Id sid : wanted) {
            if (!sessions.containsKey(sid)) {
                throw new ConveneException('One of the sessions is not part of this event.');
            }
            chosen.add(sessions.get(sid));
        }
        checkClashes(chosen);

        List<Convene_Session_Registration__c> upserts = new List<Convene_Session_Registration__c>();
        Set<Id> freed = new Set<Id>();
        for (Id sid : touched) {
            Convene_Session__c s = sessions.get(sid);
            if (s == null) {
                continue;
            }
            Convene_Session_Registration__c sr = bySession.get(sid);
            Boolean had = sr != null && sr.Status__c == 'Confirmed';
            Boolean wants = wanted.contains(sid);
            if (wants && !had) {
                if (s.Capacity__c != null && available(s.Capacity__c, s.Seats_Taken__c, s.Seats_Held__c) < 1) {
                    throw new ConveneException('"' + s.Name + '" is full. Choose another session or join its waitlist.');
                }
                s.Seats_Taken__c = nz(s.Seats_Taken__c) + 1;
                if (sr == null) {
                    upserts.add(new Convene_Session_Registration__c(Registration__c = reg.Id, Session__c = sid,
                        Status__c = 'Confirmed', Unique_Key__c = reg.Id + ':' + sid));
                } else {
                    sr.Status__c = 'Confirmed';
                    upserts.add(sr);
                }
            } else if (!wants && had) {
                s.Seats_Taken__c = minusOne(s.Seats_Taken__c);
                sr.Status__c = 'Cancelled';
                upserts.add(sr);
                freed.add(sid);
            }
        }
        update sessions.values();
        upsert upserts;
        ConveneNotificationService.sendUpdate(reg.Id, returnUrl);
        if (!freed.isEmpty()) {
            ConveneWaitlistService.inviteNext(null, freed, returnUrl);
        }
    }

    // ---------- Holds ----------

    /** Releases seats held by unpaid registrations whose hold time has passed. */
    public static Integer expireHolds(String eventId) {
        Datetime now = System.now();
        List<Convene_Registration__c> stale = String.isBlank(eventId)
            ? [SELECT Id, Name, Event__c, Status__c, Unique_Key__c, Email__c FROM Convene_Registration__c WHERE Status__c = :PENDING AND Hold_Expires__c < :now LIMIT 25]
            : [SELECT Id, Name, Event__c, Status__c, Unique_Key__c, Email__c FROM Convene_Registration__c WHERE Status__c = :PENDING AND Hold_Expires__c < :now AND Event__c = :eventId LIMIT 25];
        for (Convene_Registration__c reg : stale) {
            Convene_Event__c ev = lockEvent(reg.Event__c);
            List<Convene_Session_Registration__c> picks = activePicks(reg.Id);
            releaseHold(reg, ev, picks, lockSessionsById(picks));
        }
        return stale.size();
    }

    private static void releaseHold(Convene_Registration__c reg, Convene_Event__c ev, List<Convene_Session_Registration__c> picks, Map<Id, Convene_Session__c> sessions) {
        Set<Id> freed = new Set<Id>();
        for (Convene_Session_Registration__c sr : picks) {
            Convene_Session__c s = sessions.get(sr.Session__c);
            s.Seats_Held__c = minusOne(s.Seats_Held__c);
            sr.Status__c = 'Cancelled';
            freed.add(s.Id);
        }
        ev.Seats_Held__c = minusOne(ev.Seats_Held__c);
        reg.Status__c = EXPIRED;
        reg.Hold_Expires__c = null;
        reg.Unique_Key__c = reg.Event__c + ':' + reg.Email__c + ':expired:' + reg.Id;
        update ev;
        update sessions.values();
        update picks;
        update reg;
    }

    // ---------- Helpers ----------

    private static void validate(RegisterRequest req) {
        if (req == null || String.isBlank(req.eventId) || String.isBlank(req.ticketTypeId)) {
            throw new ConveneException('Please choose an event and a ticket type.');
        }
        if (String.isBlank(req.firstName) || String.isBlank(req.lastName)) {
            throw new ConveneException('Please enter your first and last name.');
        }
        if (String.isBlank(req.email) || !Pattern.matches('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$', req.email.trim())) {
            throw new ConveneException('Please enter a valid email address.');
        }
        if (req.firstName.length() > 80 || req.lastName.length() > 80 || (req.phone != null && req.phone.length() > 40)) {
            throw new ConveneException('Some details are too long.');
        }
    }

    private static Convene_Event__c lockEvent(Id eventId) {
        List<Convene_Event__c> evs = [
            SELECT Id, Name, Status__c, Capacity__c, Seats_Taken__c, Seats_Held__c, Start__c, End__c,
                Registration_Opens__c, Registration_Closes__c, Payment_Gateway__c
            FROM Convene_Event__c WHERE Id = :eventId FOR UPDATE
        ];
        if (evs.isEmpty()) {
            throw new ConveneException('Event not found.');
        }
        return evs[0];
    }

    private static Convene_Registration__c lockRegistration(Id regId) {
        return [SELECT Id, Name, Event__c, Status__c, Email__c, Unique_Key__c FROM Convene_Registration__c WHERE Id = :regId FOR UPDATE];
    }

    private static List<Convene_Session__c> lockSessions(Id eventId, List<String> ids) {
        Set<Id> sessionIds = new Set<Id>();
        for (String s : ids == null ? new List<String>() : ids) {
            sessionIds.add(Id.valueOf(s));
        }
        if (sessionIds.isEmpty()) {
            return new List<Convene_Session__c>();
        }
        List<Convene_Session__c> sessions = [
            SELECT Id, Name, Start__c, End__c, Capacity__c, Seats_Taken__c, Seats_Held__c
            FROM Convene_Session__c WHERE Id IN :sessionIds AND Event__c = :eventId FOR UPDATE
        ];
        if (sessions.size() != sessionIds.size()) {
            throw new ConveneException('One of the sessions is not part of this event.');
        }
        return sessions;
    }

    private static List<Convene_Session_Registration__c> activePicks(Id regId) {
        return [
            SELECT Id, Session__c, Status__c FROM Convene_Session_Registration__c
            WHERE Registration__c = :regId AND Status__c IN ('Held', 'Confirmed') FOR UPDATE
        ];
    }

    private static Map<Id, Convene_Session__c> lockSessionsById(List<Convene_Session_Registration__c> picks) {
        Set<Id> ids = new Set<Id>();
        for (Convene_Session_Registration__c sr : picks) {
            ids.add(sr.Session__c);
        }
        return new Map<Id, Convene_Session__c>([
            SELECT Id, Name, Capacity__c, Seats_Taken__c, Seats_Held__c FROM Convene_Session__c WHERE Id IN :ids FOR UPDATE
        ]);
    }

    private static void checkClashes(List<Convene_Session__c> sessions) {
        for (Integer i = 0; i < sessions.size(); i++) {
            for (Integer j = i + 1; j < sessions.size(); j++) {
                Convene_Session__c a = sessions[i];
                Convene_Session__c b = sessions[j];
                if (a.Start__c != null && b.Start__c != null && a.End__c != null && b.End__c != null
                        && a.Start__c < b.End__c && b.Start__c < a.End__c) {
                    throw new ConveneException('"' + a.Name + '" and "' + b.Name + '" run at the same time. Please pick one.');
                }
            }
        }
    }

    public static Decimal available(Decimal capacity, Decimal taken, Decimal held) {
        return nz(capacity) - nz(taken) - nz(held);
    }

    private static Decimal minusOne(Decimal d) {
        return d == null || d <= 1 ? 0 : d - 1;
    }

    private static Decimal nz(Decimal d) {
        return d == null ? 0 : d;
    }

    private static String newToken() {
        return EncodingUtil.convertToHex(Crypto.generateAesKey(256));
    }

    public static String hash(String token) {
        return EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(token)));
    }
}
