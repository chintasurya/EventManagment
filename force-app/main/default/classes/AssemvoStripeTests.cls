@IsTest
private class AssemvoStripeTests {
    static final String PENDING_REF = 'cs_test_PENDING0000000001';
    static final String PAID_REF = 'cs_test_PAID00000000000001';
    static final String PENDING_KEY = 'a'.repeat(40);
    static final String WHSEC = 'whsec_testsecret123';

    /** Stands in for api.stripe.com; records what Salesforce sent. */
    public class StripeMock implements HttpCalloutMock {
        public List<HttpRequest> requests = new List<HttpRequest>();
        public String paymentStatus = 'paid';
        public HttpResponse respond(HttpRequest req) {
            requests.add(req);
            String url = req.getEndpoint();
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            if (req.getMethod() == 'POST' && url.endsWith('/v1/checkout/sessions')) {
                res.setBody('{"id":"cs_test_NEWSESSION000001","url":"https://checkout.stripe.com/c/pay/cs_test_NEWSESSION000001"}');
            } else if (req.getMethod() == 'GET' && url.contains('/v1/checkout/sessions/')) {
                String id = url.substringAfter('/v1/checkout/sessions/').substringBefore('?');
                res.setBody('{"id":"' + id + '","status":"' + (paymentStatus == 'paid' ? 'complete' : 'open') + '","payment_status":"' + paymentStatus
                    + '","payment_intent":{"id":"pi_123","latest_charge":{"payment_method_details":{"card":{"last4":"4242"}}}}}');
            } else if (url.endsWith('/expire')) {
                res.setBody('{"id":"' + PENDING_REF + '","status":"expired"}');
            } else if (url.endsWith('/v1/refunds')) {
                res.setBody('{"id":"re_123","status":"succeeded"}');
            } else if (url.endsWith('/v1/balance')) {
                res.setBody('{"livemode":false,"available":[{"amount":12345,"currency":"usd"}]}');
            } else {
                res.setStatusCode(401);
                res.setBody('{"error":{"message":"Invalid API Key provided"}}');
            }
            return res;
        }
    }

    @TestSetup
    static void setup() {
        insert new Assemvo_Integration_Config__c(Name = 'Payments', Kind__c = 'Payment', Provider__c = 'Stripe', Active__c = true,
            Secret_Key__c = 'sk_test_abcdefghijklmnop1234', Webhook_Secret__c = WHSEC, Currency__c = 'usd');
        Assemvo_Event__c ev = new Assemvo_Event__c(Name = 'Stripe Conference', Type__c = 'Conference', Format__c = 'In Person', Status__c = 'Published',
            Start__c = System.now().addDays(20), End__c = System.now().addDays(21), Capacity__c = 10, Seats_Taken__c = 1, Seats_Held__c = 1);
        Assemvo_Event__c tiny = new Assemvo_Event__c(Name = 'Tiny Class', Type__c = 'Class', Format__c = 'In Person', Status__c = 'Published',
            Start__c = System.now().addDays(5), End__c = System.now().addDays(5).addHours(2), Capacity__c = 1, Seats_Held__c = 1);
        insert new List<Assemvo_Event__c>{ ev, tiny };
        Assemvo_Ticket_Type__c paid = new Assemvo_Ticket_Type__c(Name = 'Paid', Event__c = ev.Id, Price__c = 125, Active__c = true);
        Assemvo_Ticket_Type__c tinyPaid = new Assemvo_Ticket_Type__c(Name = 'Tiny paid', Event__c = tiny.Id, Price__c = 50, Active__c = true);
        insert new List<Assemvo_Ticket_Type__c>{ paid, tinyPaid };

        Assemvo_Registration__c pending = new Assemvo_Registration__c(Event__c = ev.Id, Ticket_Type__c = paid.Id, First_Name__c = 'Pen', Last_Name__c = 'Ding',
            Email__c = 'pending@example.com', Status__c = 'Pending Payment', Amount__c = 125, Unique_Key__c = ev.Id + ':pending@example.com',
            Hold_Expires__c = System.now().addMinutes(10));
        Assemvo_Registration__c done = new Assemvo_Registration__c(Event__c = ev.Id, Ticket_Type__c = paid.Id, First_Name__c = 'Pai', Last_Name__c = 'D',
            Email__c = 'paid@example.com', Status__c = 'Confirmed', Amount__c = 125, Unique_Key__c = ev.Id + ':paid@example.com',
            Confirmed_At__c = System.now(), Check_In_Code__c = 'PAIDCODE22');
        Assemvo_Registration__c stale = new Assemvo_Registration__c(Event__c = tiny.Id, Ticket_Type__c = tinyPaid.Id, First_Name__c = 'Sta', Last_Name__c = 'Le',
            Email__c = 'stale@example.com', Status__c = 'Pending Payment', Amount__c = 50, Unique_Key__c = tiny.Id + ':stale@example.com',
            Hold_Expires__c = System.now().addMinutes(-5));
        insert new List<Assemvo_Registration__c>{ pending, done, stale };
        insert new List<Assemvo_Payment__c>{
            new Assemvo_Payment__c(Registration__c = pending.Id, Gateway__c = 'Stripe', Gateway_Reference__c = PENDING_REF, Idempotency_Key__c = PENDING_KEY,
                Amount__c = 125, Status__c = 'Initiated'),
            new Assemvo_Payment__c(Registration__c = done.Id, Gateway__c = 'Stripe', Gateway_Reference__c = PAID_REF, Idempotency_Key__c = 'b'.repeat(40),
                Amount__c = 125, Status__c = 'Succeeded', Token__c = 'pi_paid', Last4__c = '4242')
        };
    }

    static Assemvo_Registration__c reg(String email) {
        return [SELECT Id, Status__c, Check_In_Code__c FROM Assemvo_Registration__c WHERE Email__c = :email];
    }

    static String body(HttpRequest r) {
        return EncodingUtil.urlDecode(r.getBody(), 'UTF-8');
    }

    @IsTest
    static void registerSendsAttendeeToStripeCheckout() {
        StripeMock mock = new StripeMock();
        Test.setMock(HttpCalloutMock.class, mock);
        AssemvoRegistrationService.RegisterRequest r = new AssemvoRegistrationService.RegisterRequest();
        r.eventId = [SELECT Id FROM Assemvo_Event__c WHERE Name = 'Stripe Conference'].Id;
        r.ticketTypeId = [SELECT Id FROM Assemvo_Ticket_Type__c WHERE Name = 'Paid'].Id;
        r.firstName = 'Ana';
        r.lastName = 'Rivera';
        r.email = 'ana@example.com';
        r.returnUrl = 'https://site.example.com/events';
        Test.startTest();
        AssemvoRegistrationService.RegisterResult res = AssemvoRegistrationService.register(r);
        Test.stopTest();
        Assert.areEqual('PAYMENT_REQUIRED', res.status);
        Assert.isTrue(res.paymentUrl.startsWith('https://checkout.stripe.com/'));
        Assemvo_Payment__c p = [SELECT Gateway__c, Gateway_Reference__c, Status__c FROM Assemvo_Payment__c WHERE Registration__r.Email__c = 'ana@example.com'];
        Assert.areEqual('Stripe', p.Gateway__c);
        Assert.areEqual('cs_test_NEWSESSION000001', p.Gateway_Reference__c);
        HttpRequest sent = mock.requests[0];
        Assert.areEqual('Bearer sk_test_abcdefghijklmnop1234', sent.getHeader('Authorization'));
        Assert.isNotNull(sent.getHeader('Idempotency-Key'));
        String b = body(sent);
        Assert.isTrue(b.contains('line_items[0][price_data][unit_amount]=12500'), b);
        Assert.isTrue(b.contains('customer_email=ana@example.com'));
        Assert.isTrue(b.contains('success_url=https://site.example.com/events?view=stripe-return&session_id={CHECKOUT_SESSION_ID}'));
    }

    @IsTest
    static void returnFromStripeConfirmsOnlyAfterVerifyingTheSession() {
        Test.setMock(HttpCalloutMock.class, new StripeMock());
        Test.startTest();
        AssemvoRegistrationService.PaymentResult pr = AssemvoSiteController.completeStripePayment(PENDING_REF, 'https://site.example.com/events');
        Test.stopTest();
        Assert.areEqual('CONFIRMED', pr.status);
        Assert.isNotNull(pr.manageToken);
        Assemvo_Payment__c p = [SELECT Status__c, Token__c, Last4__c FROM Assemvo_Payment__c WHERE Gateway_Reference__c = :PENDING_REF];
        Assert.areEqual('Succeeded', p.Status__c);
        Assert.areEqual('pi_123', p.Token__c);
        Assert.areEqual('4242', p.Last4__c);
        Assert.areEqual('Confirmed', reg('pending@example.com').Status__c);
        Assert.isNotNull(reg('pending@example.com').Check_In_Code__c);
    }

    @IsTest
    static void unpaidSessionStaysPendingAndBadIdsAreRejected() {
        StripeMock mock = new StripeMock();
        mock.paymentStatus = 'unpaid';
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        Assert.areEqual('PENDING', AssemvoSiteController.completeStripePayment(PENDING_REF, null).status);
        try {
            AssemvoSiteController.completeStripePayment('not-a-session', null);
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('not available') || e.getMessage().contains('not valid'), e.getMessage());
        }
        Test.stopTest();
        Assert.areEqual('Pending Payment', reg('pending@example.com').Status__c);
    }

    @IsTest
    static void backFromStripeReleasesTheSeat() {
        Test.setMock(HttpCalloutMock.class, new StripeMock());
        Test.startTest();
        AssemvoRegistrationService.PaymentResult pr = AssemvoSiteController.cancelStripePayment(PENDING_KEY, null);
        Test.stopTest();
        Assert.areEqual('CANCELLED', pr.status);
        Assert.areEqual('Expired', reg('pending@example.com').Status__c);
        Assert.areEqual('Failed', [SELECT Status__c FROM Assemvo_Payment__c WHERE Gateway_Reference__c = :PENDING_REF].Status__c);
        Assert.areEqual(0, [SELECT Seats_Held__c FROM Assemvo_Event__c WHERE Name = 'Stripe Conference'].Seats_Held__c);
    }

    @IsTest
    static void cancellingAPaidBookingRefundsThroughStripe() {
        StripeMock mock = new StripeMock();
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        AssemvoRegistrationService.cancelById(reg('paid@example.com').Id, null);
        Test.stopTest();
        Assemvo_Payment__c p = [SELECT Status__c, Refunded_Amount__c FROM Assemvo_Payment__c WHERE Gateway_Reference__c = :PAID_REF];
        Assert.areEqual('Refunded', p.Status__c);
        Assert.areEqual(125, p.Refunded_Amount__c);
        Assemvo_Refund__c rf = [SELECT Status__c, Gateway_Reference__c FROM Assemvo_Refund__c];
        Assert.areEqual('Succeeded', rf.Status__c);
        Assert.areEqual('re_123', rf.Gateway_Reference__c);
        String b = body(mock.requests[0]);
        Assert.isTrue(b.contains('payment_intent=pi_paid') && b.contains('amount=12500'), b);
    }

    static void webhook(String payload, String signature) {
        RestRequest req = new RestRequest();
        req.requestURI = '/services/apexrest/assemvo/webhook/Stripe';
        req.httpMethod = 'POST';
        req.requestBody = Blob.valueOf(payload);
        if (signature != null) {
            req.addHeader('Stripe-Signature', signature);
        }
        RestContext.request = req;
        RestContext.response = new RestResponse();
        AssemvoPaymentWebhook.receive();
    }

    static String sign(String payload, Long t) {
        return 't=' + t + ',v1=' + EncodingUtil.convertToHex(Crypto.generateMac('HmacSHA256', Blob.valueOf(t + '.' + payload), Blob.valueOf(WHSEC)));
    }

    @IsTest
    static void signedWebhookConfirmsAndUnsignedIsRejected() {
        String payload = '{"type":"checkout.session.completed","data":{"object":{"id":"' + PENDING_REF + '","payment_status":"paid","payment_intent":"pi_hook"}}}';
        Long now = System.now().getTime() / 1000;
        webhook(payload, 't=' + now + ',v1=deadbeef');
        Assert.areEqual(401, RestContext.response.statusCode);
        webhook(payload, sign(payload, now - 3600));
        Assert.areEqual(401, RestContext.response.statusCode, 'Old timestamps are replays');
        webhook('{"type":"customer.created","data":{"object":{"id":"cus_1"}}}', sign('{"type":"customer.created","data":{"object":{"id":"cus_1"}}}', now));
        Assert.areEqual(200, RestContext.response.statusCode);
        Assert.areEqual('Pending Payment', reg('pending@example.com').Status__c);
        webhook(payload, sign(payload, now));
        Assert.areEqual(200, RestContext.response.statusCode);
        Assert.areEqual('Confirmed', reg('pending@example.com').Status__c);
        Assert.areEqual('pi_hook', [SELECT Token__c FROM Assemvo_Payment__c WHERE Gateway_Reference__c = :PENDING_REF].Token__c);
    }

    @IsTest
    static void lapsedHoldIsReleasedAfterTheGatewayCallout() {
        Test.setMock(HttpCalloutMock.class, new StripeMock());
        Assemvo_Event__c tiny = [SELECT Id FROM Assemvo_Event__c WHERE Name = 'Tiny Class'];
        AssemvoRegistrationService.RegisterRequest r = new AssemvoRegistrationService.RegisterRequest();
        r.eventId = tiny.Id;
        r.ticketTypeId = [SELECT Id FROM Assemvo_Ticket_Type__c WHERE Name = 'Tiny paid'].Id;
        r.firstName = 'Late';
        r.lastName = 'Comer';
        r.email = 'stale@example.com';
        Test.startTest();
        AssemvoRegistrationService.RegisterResult res = AssemvoRegistrationService.register(r);
        Test.stopTest();
        Assert.areEqual('PAYMENT_REQUIRED', res.status, 'Message: ' + res.message);
        Assert.areEqual(1, [SELECT COUNT() FROM Assemvo_Registration__c WHERE Email__c = 'stale@example.com' AND Status__c = 'Expired']);
        Assert.areEqual(1, [SELECT COUNT() FROM Assemvo_Registration__c WHERE Email__c = 'stale@example.com' AND Status__c = 'Pending Payment']);
        Assert.areEqual(1, [SELECT Seats_Held__c FROM Assemvo_Event__c WHERE Id = :tiny.Id].Seats_Held__c);
    }

    @IsTest
    static void routerPrefersActiveStripe() {
        Assert.areEqual('Stripe', AssemvoPaymentRouter.configFor(null).DeveloperName);
        Assert.areEqual('Test_Gateway', AssemvoPaymentRouter.configFor('Test_Gateway').DeveloperName);
        Assemvo_Integration_Config__c c = [SELECT Id FROM Assemvo_Integration_Config__c];
        c.Active__c = false;
        update c;
        AssemvoIntegrations.clearCache();
        Assert.areEqual('Test_Gateway', AssemvoPaymentRouter.configFor(null).DeveloperName);
    }

    @IsTest
    static void settingsNeverReturnSecretsAndTestConnection() {
        Map<String, Object> s = AssemvoStaffController.getPaymentSettings();
        Assert.areEqual('sk_test_...1234', s.get('keyHint'));
        Assert.isFalse(JSON.serialize(s).contains('abcdefghijklmnop'), 'Secret must not leave the server');
        Assert.isTrue((Boolean) s.get('hasWebhookSecret'));
        String hook = (String) s.get('webhookUrl');
        if (String.isNotBlank(AssemvoConfig.siteUrl())) {
            Assert.isTrue(hook.endsWith('/services/apexrest/assemvo/webhook/Stripe'), hook);
            Assert.isTrue(new Url(hook).getPath().startsWith('/') && !hook.contains('//services'), hook);
        }
        try {
            AssemvoStaffController.savePaymentSettings('{"secretKey":"pk_test_nope","active":true}');
            Assert.fail('Expected validation error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('secret key'));
        }
        Test.setMock(HttpCalloutMock.class, new StripeMock());
        Test.startTest();
        String result = AssemvoStaffController.testPaymentSettings();
        Test.stopTest();
        Assert.isTrue(result.contains('test mode') && result.contains('123.45 USD'), result);
    }

    @IsTest
    static void saveKeepsExistingKeysWhenBlank() {
        AssemvoStaffController.savePaymentSettings('{"secretKey":"","webhookSecret":"","currency":"EUR","active":true}');
        Assemvo_Integration_Config__c c = [SELECT Secret_Key__c, Webhook_Secret__c, Currency__c, Active__c FROM Assemvo_Integration_Config__c];
        Assert.areEqual('sk_test_abcdefghijklmnop1234', c.Secret_Key__c);
        Assert.areEqual(WHSEC, c.Webhook_Secret__c);
        Assert.areEqual('eur', c.Currency__c);
        Assert.isTrue(c.Active__c);
        Assert.isFalse(AssemvoStripeGateway.validSignature(null, '{}', WHSEC, 0));
        Assert.areEqual(1999, AssemvoStripeGateway.cents(19.99));
    }
}
