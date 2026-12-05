@IsTest
private class AssemvoLifecycleTests {
    // Throwaway RSA key generated for this test only (lets the Google adapter sign a JWT).
    private static final String TEST_KEY = 'MIIEvAIBADANBgkqhkiG9w0BAQEFAASCBKYwggSiAgEAAoIBAQC2yvYEROim/ZUIcia5liN3n8HxfxkeUF0ql4oRVquPG6D8I48AbvbWGWCnhLfvQ4eRlUUx3fj1IJT/zux/wUv3fRaA3VsY9TYUpjda4db9h69xepPFC8bbnX9w24kq+Qo3LmwamD+EBNMFtmZI5wCGAd+1HajexFHfO9mHmFK31ycFFMEmgBmpxLtympnx/NugmtCtCPE+vvONVfURB+bHx7SWLN1aD0fvPi/QZsUJeiUSXJuh24DwCccpeeZEvHVpLLPqC+6yPsQIq6U2ubxact3JjyWynbRSMZFUE4lyYliJNExMZeAfyHQDcsHOumDrHqcu4lYlnH5zEb6i+Ph1AgMBAAECgf9XUPPgGwD2Ke07aRIhGKTwn9aarlI32G//RVeY+Vqz7eRFE+0xTRtP4izUhdQwmPftP9SgHrPpJJhRTsu4ig5WWhcZSEtAIURUXh1dOKukzzXthWEdiMpR7r1YMQdG8c9OOPVDWO0VWoWXdfA81k3kankIyzArFs9lXHhBKT43ggRSu2i5s3EZQZ/VgqvOrdXklmk/+Zjxf6UzfU8a23SJ1Z/vICfF2BVPhsIzg6Aat86jqmGcd8nlTjnGDFksmMgROY6cML+pzPiNJ8B//JeTHv80Apu8MOk5PTWHJVBXPJG6+MVLID4XkjqXftWyK56RiWfhLeFI0pCQgePBesECgYEA7AWvO5BF4rnXjdSXZLP7GuVhHlEKQbXmdxQD4D9iznZusmRUtbtcgUCId5KvZlhWb6JdcCI5RVlOj9wCRF//8NO9fUNXRNjQOeqTsWQyUesqxM0HlPWy/iIED+sBt5gMdviP0eAAcDf2vVUjEyrED34oQM0E7rS0C+LLRC275LUCgYEAxkPcLgwQKU8Ju2c6/+UiLGRiI0W+ouipq7Rt9pjgbljS4GvHXqCnvJiF3+DIX70KSOvcb4q3LxDWj+IT+YpkqcGxps5dM1B4A3TWIEcgoCQeDTwKo0QUVVBSyPntFEzVSdJLf2GTL1kJo5Pb2P1c3IIb5TiyJ2VlKCYnkQJu3MECgYEAkcldGPyfvlEurSPQs9pcU5u15oUGQdp61bjeQAjHHmKXM8e3b12g4RGcecd4Yk5UbbYr4xSwrX5hgYjTOarWq8oOdK5A3HzT+cJEokESt/j7vP4sHb26ZzFZsv9lWyMnJ+GW7Hthqe9XkFFjTfaPjkZN1OEOl+e0gtb+2UkqkzUCgYB8xqZiQGtHZBuu2nfyJiVMpNxycGlao2xsyH/QC0RrjfEhFhOCBT+rXJ4cWJ4iSpmXbQDtHfLNZx5xrQl/Kc7SWzlPzl4vdjwhiL1d0QXCYxiaoafcOnNFgein3UqMVRKChBvJjgIQcUu0q9BXjpSLnkKqDvVn/9Ma4nBSPaLBwQKBgQCQWev8P0FXasPF5AlEj2vYmcOG93BFF0HT5eOCCgnw6n1sYVAhgXwxXNA0PyRNZuQcNrCRC1zYoI+XHICN8dpQ3ie2LSDaNzDNexo8bmOyiZoVRzysxNjC1NLJLz0bVHo2Hrg6FscZdH9QmJnX6fOmKwLAkiWOE3MQCB70ZQro+w==';

    @TestSetup
    static void setup() {
        Assemvo_Event__c ev = new Assemvo_Event__c(Name = 'Lifecycle Event', Type__c = 'Conference', Format__c = 'Online', Status__c = 'Draft',
            Start__c = System.now().addDays(5), End__c = System.now().addDays(5).addHours(3), Capacity__c = 10, Waitlist_Enabled__c = true);
        insert ev;
        insert new List<Assemvo_Ticket_Type__c>{
            new Assemvo_Ticket_Type__c(Name = 'Free', Event__c = ev.Id, Price__c = 0, Active__c = true),
            new Assemvo_Ticket_Type__c(Name = 'Paid', Event__c = ev.Id, Price__c = 50, Active__c = true)
        };
        insert new Assemvo_Session__c(Name = 'Keynote', Event__c = ev.Id, Start__c = ev.Start__c, End__c = ev.Start__c.addHours(1));
    }

    static Assemvo_Event__c ev() {
        return [SELECT Id, Start__c, End__c, Status__c, Online_Join_Link__c, Meeting_Id__c, Cancellation_Reason__c FROM Assemvo_Event__c LIMIT 1];
    }

    static Id book(String email, String ticket) {
        Assemvo_Event__c e = ev();
        if (e.Status__c != 'Published') {
            e.Status__c = 'Published';
            update e;
        }
        AssemvoRegistrationService.RegisterRequest r = new AssemvoRegistrationService.RegisterRequest();
        r.eventId = e.Id;
        r.ticketTypeId = [SELECT Id FROM Assemvo_Ticket_Type__c WHERE Name = :ticket].Id;
        r.firstName = 'Kim';
        r.lastName = email.substringBefore('@');
        r.email = email;
        AssemvoRegistrationService.RegisterResult res = AssemvoRegistrationService.register(r);
        if (res.status == 'PAYMENT_REQUIRED') {
            AssemvoSiteController.completeTestPayment(res.paymentUrl.substringAfter('ref=').substringBefore('&'), res.paymentUrl.substringAfter('sig='), 'approved', '4242', null);
        }
        return [SELECT Id FROM Assemvo_Registration__c WHERE Email__c = :email].Id;
    }

    class ProviderMock implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            String url = req.getEndpoint();
            if (url.contains('oauth') || url.contains('/token')) {
                res.setBody('{"access_token":"tok"}');
            } else if (url.contains('api.zoom.us')) {
                res.setStatusCode(201);
                res.setBody('{"id":123,"join_url":"https://zoom.us/j/123"}');
            } else if (url.contains('graph.microsoft.com')) {
                res.setStatusCode(201);
                res.setBody('{"id":"m1","joinWebUrl":"https://teams.microsoft.com/l/meetup-join/m1"}');
            } else if (url.contains('googleapis.com/calendar')) {
                res.setBody('{"id":"g1","hangoutLink":"https://meet.google.com/abc-defg-hij"}');
            } else {
                res.setStatusCode(400);
                res.setBody('{"error":"bad"}');
            }
            return res;
        }
    }

    static void configure(String provider) {
        AssemvoStaffController.saveMeetingSettings(JSON.serialize(new Map<String, Object>{
            'provider' => provider, 'active' => true, 'accountId' => 'acc', 'tenantId' => 'ten', 'clientId' => 'cid', 'clientSecret' => 'sec',
            'organizer' => 'organizer@example.com', 'serviceAccountEmail' => 'sa@example.iam.gserviceaccount.com', 'privateKey' => TEST_KEY
        }));
    }

    @IsTest
    static void phasesAndAutoComplete() {
        Datetime now = System.now();
        Assemvo_Event__c e = new Assemvo_Event__c(Status__c = 'Published', Start__c = now.addHours(-1), End__c = now.addHours(1));
        Assert.areEqual('In progress', AssemvoLifecycleService.phase(e, now));
        e.Start__c = now.addHours(1);
        Assert.areEqual('Upcoming', AssemvoLifecycleService.phase(e, now));
        e.End__c = now.addHours(-1);
        Assert.areEqual('Completed', AssemvoLifecycleService.phase(e, now));
        e.Status__c = 'On Hold';
        Assert.areEqual('On hold', AssemvoLifecycleService.phase(e, now));
        e.Status__c = 'Cancelled';
        Assert.areEqual('Cancelled', AssemvoLifecycleService.phase(e, now));
        e.Status__c = 'Draft';
        Assert.areEqual('Draft', AssemvoLifecycleService.phase(e, now));

        Assemvo_Event__c real = ev();
        real.Status__c = 'Published';
        real.Start__c = now.addDays(-2);
        real.End__c = now.addDays(-1);
        update real;
        Test.startTest();
        new AssemvoHoldReleaseJob().execute(null);
        Test.stopTest();
        Assert.areEqual('Completed', ev().Status__c);
        Assert.areEqual(1, AssemvoStaffController.listEvents(null, 'Completed').size());
        Assert.areEqual(0, AssemvoStaffController.listEvents(null, 'Upcoming').size());
    }

    @IsTest
    static void rescheduleMovesSessionsAndNotifies() {
        book('r@example.com', 'Free');
        Assemvo_Event__c before = ev();
        Datetime newStart = before.Start__c.addDays(7);
        Test.startTest();
        AssemvoStaffController.reschedule(before.Id, newStart, newStart.addHours(3), true, true);
        Test.stopTest();
        Assert.areEqual(newStart, ev().Start__c);
        Assert.areEqual(newStart, [SELECT Start__c FROM Assemvo_Session__c].Start__c);
        try {
            AssemvoStaffController.reschedule(before.Id, newStart, newStart.addHours(-1), true, false);
            Assert.fail('Expected error');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('after'));
        }
    }

    @IsTest
    static void holdResumeAndComplete() {
        AssemvoStaffController.setStatus(ev().Id, 'On Hold');
        Assert.areEqual('On Hold', ev().Status__c);
        Assert.areEqual(0, AssemvoSiteController.getEvents('All').size(), 'On-hold events are hidden from the website');
        AssemvoStaffController.setStatus(ev().Id, 'Completed');
        Assert.areEqual('Completed', ev().Status__c);
    }

    @IsTest
    static void cancelEventRefundsAndEmails() {
        book('p@example.com', 'Paid');
        insert new Assemvo_Waitlist_Entry__c(Event__c = ev().Id, First_Name__c = 'W', Last_Name__c = 'L', Email__c = 'w@example.com', Status__c = 'Waiting', Unique_Key__c = 'k');
        Test.startTest();
        AssemvoStaffController.cancelEvent(ev().Id, 'The speaker is unwell.', true);
        Test.stopTest();
        Assemvo_Event__c e = ev();
        Assert.areEqual('Cancelled', e.Status__c);
        Assert.areEqual('The speaker is unwell.', e.Cancellation_Reason__c);
        Assert.areEqual('Cancelled', [SELECT Status__c FROM Assemvo_Registration__c].Status__c);
        Assert.areEqual('Refunded', [SELECT Status__c FROM Assemvo_Payment__c].Status__c);
        Assert.areEqual('Expired', [SELECT Status__c FROM Assemvo_Waitlist_Entry__c].Status__c);
        try {
            AssemvoStaffController.setStatus(e.Id, 'Published');
            Assert.fail('Expected error');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('cancelled'));
        }
    }

    @IsTest
    static void dashboardData() {
        book('d1@example.com', 'Free');
        Map<String, Object> d = AssemvoStaffController.getDashboard();
        Assert.areEqual(30, ((List<Object>) d.get('registrationsByDay')).size());
        Assert.areEqual(1, d.get('registrations30'));
        Map<String, Integer> phases = (Map<String, Integer>) d.get('phases');
        Assert.areEqual(1, phases.get('Upcoming'));
        Assert.areEqual(1, ((List<Object>) d.get('fill')).size());
    }

    @IsTest
    static void settingsNeverReturnSecrets() {
        Assert.areEqual('Manual link', AssemvoStaffController.getMeetingSettings().get('provider'));
        configure('Zoom');
        Map<String, Object> s = AssemvoStaffController.getMeetingSettings();
        Assert.areEqual(true, s.get('hasSecret'));
        Assert.areEqual(true, s.get('hasKey'));
        Assert.isFalse(s.containsKey('clientSecret'), 'Secrets are never sent back to the browser');
        Assert.isFalse(s.containsKey('privateKey'));
        // Saving again without a secret keeps the stored one.
        AssemvoStaffController.saveMeetingSettings(JSON.serialize(new Map<String, Object>{ 'provider' => 'Zoom', 'active' => true, 'clientId' => 'cid2' }));
        Assert.areEqual('sec', [SELECT Client_Secret__c FROM Assemvo_Meeting_Config__c].Client_Secret__c);
    }

    // One callout-making call per test: Salesforce does not allow a callout after DML in the same transaction.
    static String runTest(String provider) {
        Test.setMock(HttpCalloutMock.class, new ProviderMock());
        configure(provider);
        Test.startTest();
        String r = AssemvoStaffController.testMeetingSettings();
        Test.stopTest();
        return r;
    }

    static String runLink(String provider, Boolean viaPublish) {
        Test.setMock(HttpCalloutMock.class, new ProviderMock());
        configure(provider);
        Test.startTest();
        String link = viaPublish ? AssemvoStaffController.setStatus(ev().Id, 'Published') : AssemvoStaffController.createMeetingLink(ev().Id);
        Test.stopTest();
        return link;
    }

    @IsTest
    static void zoomConnection() {
        Assert.areEqual('Connected to Zoom.', runTest('Zoom'));
    }

    @IsTest
    static void zoomLinkOnPublish() {
        Assert.areEqual('https://zoom.us/j/123', runLink('Zoom', true));
        Assert.areEqual('123', ev().Meeting_Id__c);
        Assert.areEqual('Published', ev().Status__c);
        Assert.areEqual('https://zoom.us/j/123', AssemvoStaffController.createMeetingLink(ev().Id), 'Existing link is reused');
    }

    @IsTest
    static void teamsConnection() {
        Assert.areEqual('Connected to Microsoft Graph.', runTest('Microsoft Teams'));
    }

    @IsTest
    static void teamsLink() {
        Assert.areEqual('https://teams.microsoft.com/l/meetup-join/m1', runLink('Microsoft Teams', false));
    }

    @IsTest
    static void googleConnection() {
        Assert.areEqual('Connected to Google.', runTest('Google Meet'));
    }

    @IsTest
    static void googleLink() {
        Assert.areEqual('https://meet.google.com/abc-defg-hij', runLink('Google Meet', false));
    }

    @IsTest
    static void missingKeysAndManualMode() {
        AssemvoStaffController.saveMeetingSettings(JSON.serialize(new Map<String, Object>{ 'provider' => 'Zoom', 'active' => true }));
        Assert.isTrue(AssemvoStaffController.testMeetingSettings().startsWith('Failed'));
        AssemvoStaffController.saveMeetingSettings(JSON.serialize(new Map<String, Object>{ 'provider' => 'Manual link', 'active' => true }));
        Assert.isTrue(AssemvoStaffController.testMeetingSettings().startsWith('Failed'));
        try {
            AssemvoStaffController.createMeetingLink(ev().Id);
            Assert.fail('Expected error');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('Meeting settings'));
        }
    }
}
