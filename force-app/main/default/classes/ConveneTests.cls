@IsTest
private class ConveneTests {

    @TestSetup
    static void setup() {
        Convene_Event__c ev = new Convene_Event__c(Name = 'Test Symposium', Type__c = 'Conference', Format__c = 'Hybrid',
            Status__c = 'Published', Start__c = System.now().addDays(30), End__c = System.now().addDays(31),
            Capacity__c = 2, Venue__c = 'Hall A', Waitlist_Enabled__c = true, Online_Join_Link__c = 'https://example.com/join');
        insert ev;
        insert new List<Convene_Ticket_Type__c>{
            new Convene_Ticket_Type__c(Name = 'Community', Event__c = ev.Id, Price__c = 0, Active__c = true, Sort_Order__c = 1),
            new Convene_Ticket_Type__c(Name = 'Provider', Event__c = ev.Id, Price__c = 295, Active__c = true, Sort_Order__c = 2)
        };
        Convene_Track__c tr = new Convene_Track__c(Name = 'Cardiology', Event__c = ev.Id, Color__c = '#b0004f');
        insert tr;
        Datetime d = ev.Start__c;
        insert new List<Convene_Session__c>{
            new Convene_Session__c(Name = 'Heart failure', Event__c = ev.Id, Track__c = tr.Id, Start__c = d, End__c = d.addMinutes(75), Capacity__c = 1, Room__c = 'A'),
            new Convene_Session__c(Name = 'Cardiac ICU', Event__c = ev.Id, Start__c = d, End__c = d.addMinutes(75), Capacity__c = 5, Room__c = 'B'),
            new Convene_Session__c(Name = 'Structural heart', Event__c = ev.Id, Start__c = d.addMinutes(90), End__c = d.addMinutes(165), Room__c = 'A')
        };
        Convene_Speaker__c sp = new Convene_Speaker__c(Name = 'Dr. Test', Title__c = 'Cardiologist');
        insert sp;
        insert new Convene_Session_Speaker__c(Session__c = [SELECT Id FROM Convene_Session__c WHERE Name = 'Heart failure'].Id, Speaker__c = sp.Id, Role__c = 'Speaker');
    }

    static Convene_Event__c ev() {
        return [SELECT Id, Capacity__c, Seats_Taken__c, Seats_Held__c, Seats_Available__c FROM Convene_Event__c LIMIT 1];
    }

    static Id ticket(String name) {
        return [SELECT Id FROM Convene_Ticket_Type__c WHERE Name = :name].Id;
    }

    static Id session(String name) {
        return [SELECT Id FROM Convene_Session__c WHERE Name = :name].Id;
    }

    static String req(String email, String ticketName, List<Id> sessions) {
        Map<String, Object> m = new Map<String, Object>{
            'eventId' => ev().Id, 'ticketTypeId' => ticket(ticketName), 'sessionIds' => sessions == null ? new List<Id>() : sessions,
            'firstName' => 'Ana', 'lastName' => 'Rivera', 'email' => email, 'phone' => '7135550100',
            'attendeeType' => 'Provider', 'returnUrl' => 'https://site.example.com/events'
        };
        return JSON.serialize(m);
    }

    static Map<String, String> query(String url) {
        Map<String, String> out = new Map<String, String>();
        for (String part : url.substringAfter('?').split('&')) {
            out.put(part.substringBefore('='), part.substringAfter('='));
        }
        return out;
    }

    @IsTest
    static void freeRegistrationConfirmsAndBlocksDuplicates() {
        Test.startTest();
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('ana@example.com', 'Community', new List<Id>{ session('Heart failure'), session('Structural heart') }));
        ConveneRegistrationService.RegisterResult dup = ConveneSiteController.register(req('ANA@example.com ', 'Community', null));
        Test.stopTest();
        Assert.areEqual('CONFIRMED', r.status);
        Assert.isNotNull(r.manageToken);
        Assert.areEqual('DUPLICATE', dup.status);
        Assert.areEqual(1, ev().Seats_Taken__c);
        Assert.areEqual(1, [SELECT Seats_Taken__c FROM Convene_Session__c WHERE Name = 'Heart failure'].Seats_Taken__c);
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'ana@example.com']);
        Map<String, Object> booking = ConveneSiteController.getBooking(r.manageToken);
        Assert.areEqual('Confirmed', booking.get('status'));
        Assert.areEqual('https://example.com/join', booking.get('joinLink'));
    }

    @IsTest
    static void paidRegistrationHoldsThenConfirmsOnce() {
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('pay@example.com', 'Provider', new List<Id>{ session('Cardiac ICU') }));
        Assert.areEqual('PAYMENT_REQUIRED', r.status);
        Assert.areEqual(1, ev().Seats_Held__c);
        Map<String, String> q = query(r.paymentUrl);
        Map<String, Object> page = ConveneSiteController.getTestPayment(q.get('ref'), q.get('sig'));
        Assert.areEqual(295, (Decimal) page.get('amount'));

        Test.startTest();
        ConveneRegistrationService.PaymentResult pr = ConveneSiteController.completeTestPayment(q.get('ref'), q.get('sig'), 'approved', '1111', null);
        ConveneRegistrationService.PaymentResult again = ConveneSiteController.completeTestPayment(q.get('ref'), q.get('sig'), 'approved', '1111', null);
        Test.stopTest();
        Assert.areEqual('CONFIRMED', pr.status);
        Assert.areEqual('CONFIRMED', again.status);
        Convene_Event__c e = ev();
        Assert.areEqual(1, e.Seats_Taken__c);
        Assert.areEqual(0, e.Seats_Held__c);
        Convene_Payment__c p = [SELECT Status__c, Last4__c FROM Convene_Payment__c];
        Assert.areEqual('Succeeded', p.Status__c);
        Assert.areEqual('1111', p.Last4__c);
    }

    @IsTest
    static void declinedPaymentReleasesSeat() {
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('decline@example.com', 'Provider', null));
        Map<String, String> q = query(r.paymentUrl);
        ConveneRegistrationService.PaymentResult pr = ConveneSiteController.completeTestPayment(q.get('ref'), q.get('sig'), 'declined', null, null);
        Assert.areEqual('DECLINED', pr.status);
        Assert.areEqual(0, ev().Seats_Held__c);
        Assert.areEqual('Expired', [SELECT Status__c FROM Convene_Registration__c].Status__c);
        // Can register again after a decline.
        Assert.areEqual('PAYMENT_REQUIRED', ConveneSiteController.register(req('decline@example.com', 'Provider', null)).status);
    }

    @IsTest
    static void badSignatureIsRejected() {
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('sig@example.com', 'Provider', null));
        Map<String, String> q = query(r.paymentUrl);
        try {
            ConveneSiteController.completeTestPayment(q.get('ref'), 'forged', 'approved', '1111', null);
            Assert.fail('Expected an error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Invalid signature'));
        }
    }

    @IsTest
    static void fullEventWaitlistAndCancelWithRefund() {
        ConveneRegistrationService.RegisterResult a = ConveneSiteController.register(req('a@example.com', 'Community', null));
        ConveneRegistrationService.RegisterResult b = ConveneSiteController.register(req('b@example.com', 'Provider', null));
        Map<String, String> q = query(b.paymentUrl);
        ConveneRegistrationService.PaymentResult pb = ConveneSiteController.completeTestPayment(q.get('ref'), q.get('sig'), 'approved', '4242', null);
        ConveneRegistrationService.RegisterResult c = ConveneSiteController.register(req('c@example.com', 'Community', null));
        Assert.areEqual('FULL', c.status);

        String msg = ConveneSiteController.joinWaitlist(JSON.serialize(new Map<String, Object>{
            'eventId' => ev().Id, 'firstName' => 'Cy', 'lastName' => 'Lee', 'email' => 'c@example.com', 'preferences' => 'Weekends' }));
        Assert.isTrue(msg.contains('waitlist'));
        String again = ConveneSiteController.joinWaitlist(JSON.serialize(new Map<String, Object>{
            'eventId' => ev().Id, 'firstName' => 'Cy', 'lastName' => 'Lee', 'email' => 'c@example.com' }));
        Assert.isTrue(again.contains('already'));
        String sessionMsg = ConveneSiteController.joinWaitlist(JSON.serialize(new Map<String, Object>{
            'eventId' => ev().Id, 'sessionId' => session('Heart failure'), 'firstName' => 'Cy', 'lastName' => 'Lee', 'email' => 'c@example.com' }));
        Assert.isTrue(sessionMsg.contains('waitlist'));
        try {
            ConveneSiteController.joinWaitlist(JSON.serialize(new Map<String, Object>{ 'eventId' => ev().Id, 'firstName' => 'X' }));
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }

        Test.startTest();
        ConveneSiteController.cancelBooking(pb.manageToken, null);
        Test.stopTest();
        Assert.areEqual(1, ev().Seats_Taken__c);
        Assert.areEqual('Refunded', [SELECT Status__c FROM Convene_Payment__c].Status__c);
        Assert.areEqual(1, [SELECT COUNT() FROM Convene_Refund__c WHERE Status__c = 'Succeeded']);
        Assert.areEqual('Invited', [SELECT Status__c FROM Convene_Waitlist_Entry__c WHERE Session__c = null].Status__c);
        try {
            ConveneSiteController.cancelBooking(pb.manageToken, null);
            Assert.fail('Expected an error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('already'));
        }
        // Cancelled person can book again.
        Assert.areEqual('CONFIRMED', ConveneSiteController.register(req('b@example.com', 'Community', null)).status);
        Assert.isNotNull(a.manageToken);
    }

    @IsTest
    static void clashesAndFullSessionsAreBlocked() {
        try {
            ConveneSiteController.register(req('clash@example.com', 'Community', new List<Id>{ session('Heart failure'), session('Cardiac ICU') }));
            Assert.fail('Expected a clash');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('same time'));
        }
        ConveneSiteController.register(req('first@example.com', 'Community', new List<Id>{ session('Heart failure') }));
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('second@example.com', 'Community', new List<Id>{ session('Heart failure') }));
        Assert.areEqual('SESSION_FULL', r.status);
    }

    @IsTest
    static void changeSessions() {
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('change@example.com', 'Community', new List<Id>{ session('Heart failure') }));
        Test.startTest();
        ConveneSiteController.updateSessions(r.manageToken, new List<String>{ session('Cardiac ICU'), session('Structural heart') }, null);
        Test.stopTest();
        Assert.areEqual(0, [SELECT Seats_Taken__c FROM Convene_Session__c WHERE Name = 'Heart failure'].Seats_Taken__c);
        Assert.areEqual(1, [SELECT Seats_Taken__c FROM Convene_Session__c WHERE Name = 'Cardiac ICU'].Seats_Taken__c);
        Assert.areEqual(2, [SELECT COUNT() FROM Convene_Session_Registration__c WHERE Status__c = 'Confirmed']);
        ConveneSiteController.updateSessions(r.manageToken, new List<String>{ session('Heart failure') }, null);
        Assert.areEqual(1, [SELECT Seats_Taken__c FROM Convene_Session__c WHERE Name = 'Heart failure'].Seats_Taken__c);
    }

    @IsTest
    static void expiredHoldsAreReleasedAndLatePaymentStillWorks() {
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('late@example.com', 'Provider', null));
        Convene_Registration__c reg = [SELECT Id FROM Convene_Registration__c];
        reg.Hold_Expires__c = System.now().addMinutes(-1);
        update reg;
        Test.startTest();
        new ConveneHoldReleaseJob().execute(null);
        Test.stopTest();
        Assert.areEqual('Expired', [SELECT Status__c FROM Convene_Registration__c].Status__c);
        Assert.areEqual(0, ev().Seats_Held__c);
        Map<String, String> q = query(r.paymentUrl);
        ConveneRegistrationService.PaymentResult pr = ConveneSiteController.completeTestPayment(q.get('ref'), q.get('sig'), 'approved', '4242', null);
        Assert.areEqual('CONFIRMED', pr.status);
        Assert.areEqual(1, ev().Seats_Taken__c);
    }

    @IsTest
    static void webhookEndpoint() {
        ConveneRegistrationService.RegisterResult r = ConveneSiteController.register(req('hook@example.com', 'Provider', null));
        Map<String, String> q = query(r.paymentUrl);
        RestRequest rq = new RestRequest();
        rq.requestURI = '/services/apexrest/convene/webhook/Test_Gateway';
        rq.httpMethod = 'POST';
        rq.addParameter('ref', q.get('ref'));
        rq.addParameter('sig', q.get('sig'));
        rq.addParameter('result', 'approved');
        RestContext.request = rq;
        RestContext.response = new RestResponse();
        ConvenePaymentWebhook.receive();
        Assert.areEqual(200, RestContext.response.statusCode);
        Assert.areEqual('Confirmed', [SELECT Status__c FROM Convene_Registration__c].Status__c);

        RestRequest bad = new RestRequest();
        bad.requestURI = '/services/apexrest/convene/webhook/Test_Gateway';
        bad.addParameter('ref', q.get('ref'));
        bad.addParameter('sig', 'nope');
        RestContext.request = bad;
        RestContext.response = new RestResponse();
        ConvenePaymentWebhook.receive();
        Assert.areEqual(401, RestContext.response.statusCode);

        RestRequest unknown = new RestRequest();
        unknown.requestURI = '/services/apexrest/convene/webhook/Nope';
        RestContext.request = unknown;
        RestContext.response = new RestResponse();
        ConvenePaymentWebhook.receive();
        Assert.areEqual(404, RestContext.response.statusCode);
    }

    @IsTest
    static void catalogAndStaffAction() {
        List<Map<String, Object>> all = ConveneSiteController.getEvents('All');
        Assert.areEqual(1, all.size());
        Assert.areEqual(3, all[0].get('sessionCount'));
        Assert.areEqual(0, ConveneSiteController.getEvents('Class').size());
        Map<String, Object> d = ConveneSiteController.getEventDetail(ev().Id);
        Assert.areEqual(2, ((List<Object>) d.get('tickets')).size());
        Assert.areEqual(3, ((List<Object>) d.get('sessions')).size());
        insert new Convene_Waitlist_Entry__c(Event__c = ev().Id, First_Name__c = 'W', Last_Name__c = 'L', Email__c = 'w@example.com', Status__c = 'Waiting', Unique_Key__c = 'k1');
        ConveneInviteWaitlistAction.Request rq = new ConveneInviteWaitlistAction.Request();
        rq.eventId = ev().Id;
        Assert.areEqual(1, ConveneInviteWaitlistAction.invite(new List<ConveneInviteWaitlistAction.Request>{ rq })[0].invited);
        Test.startTest();
        ConveneHoldReleaseJob.scheduleEvery15Minutes();
        Test.stopTest();
        Assert.areEqual(4, [SELECT COUNT() FROM CronTrigger WHERE CronJobDetail.Name LIKE 'Convene hold release%']);
        Assert.areEqual(10, ConveneConfig.holdMinutes());
        Assert.isNotNull(ConveneConfig.senderName());
    }

    @IsTest
    static void validationErrors() {
        for (String bad : new List<String>{ 'not-an-email', '' }) {
            try {
                ConveneSiteController.register(req(bad, 'Community', null));
                Assert.fail('Expected validation error');
            } catch (AuraHandledException e) {
                Assert.isNotNull(e.getMessage());
            }
        }
        try {
            ConveneSiteController.getBooking('short');
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('not valid'));
        }
        try {
            ConveneSiteController.getEventDetail(UserInfo.getUserId());
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isNotNull(e.getMessage());
        }
        Convene_Event__c e = ev();
        e.Registration_Closes__c = System.now().addDays(-1);
        update e;
        try {
            ConveneSiteController.register(req('closed@example.com', 'Community', null));
            Assert.fail('Expected closed');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('closed'));
        }
    }
}
