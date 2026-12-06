@IsTest
private class AssemvoThemeTests {
    @TestSetup
    static void setup() {
        Assemvo_Event__c cpr = new Assemvo_Event__c(Name = 'CPR and First Aid Hands-on Class', Type__c = 'Class', Format__c = 'In Person',
            Status__c = 'Published', Start__c = System.now().addDays(10), End__c = System.now().addDays(10).addHours(3), Capacity__c = 20,
            Venue__c = 'Sample Learning Center', Address__c = '6411 Fannin St, Houston, TX 77030', Summary__c = 'Learn hands-only CPR.');
        Assemvo_Event__c web = new Assemvo_Event__c(Name = 'Mindfulness Online', Type__c = 'Class', Format__c = 'Online', Status__c = 'Published',
            Start__c = System.now().addDays(5), End__c = System.now().addDays(5).addHours(1), Capacity__c = 50, Venue__c = 'Online',
            Online_Join_Link__c = 'https://example.com/join/m');
        insert new List<Assemvo_Event__c>{ cpr, web };
        insert new List<Assemvo_Ticket_Type__c>{
            new Assemvo_Ticket_Type__c(Name = 'General', Event__c = cpr.Id, Price__c = 25, Active__c = true),
            new Assemvo_Ticket_Type__c(Name = 'Free', Event__c = web.Id, Price__c = 0, Active__c = true)
        };
        insert new Assemvo_Session__c(Name = 'Hands-only CPR practice', Event__c = cpr.Id, Start__c = cpr.Start__c, End__c = cpr.Start__c.addHours(1));
    }

    static Assemvo_Event__c ev(String name) {
        return [SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Summary__c, Theme__c, Image_URL__c, Online_Join_Link__c,
            Capacity__c, Seats_Available__c, (SELECT Name FROM Sessions__r), (SELECT Price__c FROM Ticket_Types__r) FROM Assemvo_Event__c WHERE Name = :name];
    }

    @IsTest
    static void detectsTopicsInOrder() {
        Assert.areEqual('cpr', AssemvoTheme.forEvent(null, 'CPR and AED for Family and Friends', null, 'Class').key);
        Assert.areEqual('nutrition', AssemvoTheme.forEvent(null, 'Heart Healthy Cooking Demo', null, 'Class').key);
        Assert.areEqual('heart', AssemvoTheme.forEvent(null, 'Heart and Vascular Symposium 2027', null, 'Conference').key);
        Assert.areEqual('cancer', AssemvoTheme.forEvent(null, 'Gulf Coast Oncology Nursing Symposium', null, 'Conference').key);
        Assert.areEqual('ai', AssemvoTheme.forEvent(null, 'Generative AI Literacy for Staff', null, 'Class').key);
        Assert.areEqual('maternity', AssemvoTheme.forEvent(null, 'Breastfeeding Basics for New Families', null, 'Class').key);
        Assert.areEqual('kids', AssemvoTheme.forEvent(null, 'Pediatric Asthma Family Class', null, 'Class').key);
        Assert.areEqual('blood', AssemvoTheme.forEvent(null, 'Community Blood Drive', null, 'Event').key);
        Assert.areEqual('mind', AssemvoTheme.forEvent(null, 'Evening Talk', 'Support for caregivers under stress', 'Event').key);
        Assert.areEqual('conference', AssemvoTheme.forEvent(null, 'Annual Summit', null, 'Conference').key);
        Assert.areEqual('community', AssemvoTheme.forEvent('Automatic', 'Open House', null, 'Event').key);
        Assert.areEqual('diabetes', AssemvoTheme.forEvent('Diabetes Care', 'Open House', null, 'Event').key, 'Picklist overrides detection');
        Assert.isNull(AssemvoTheme.detect('Main repair shop'), '"ai" must match whole words only');
    }

    @IsTest
    static void bannersAndMaps() {
        Assemvo_Event__c cpr = ev('CPR and First Aid Hands-on Class');
        AssemvoTheme.Theme t = AssemvoTheme.forEvent(cpr);
        String banner = AssemvoTheme.emailBanner(cpr, t);
        if (AssemvoConfig.siteUrl() != null) {
            Assert.isTrue(banner.endsWith('/resource/AssemvoArt/email/cpr.jpg'), banner);
        }
        Assert.isTrue(AssemvoTheme.mapsUrl(cpr).startsWith('https://maps.google.com/?q=6411+Fannin'));
        Assert.isNull(AssemvoTheme.mapsUrl(ev('Mindfulness Online')));
        cpr.Image_URL__c = 'https://example.com/own.jpg';
        Assert.areEqual('https://example.com/own.jpg', AssemvoTheme.emailBanner(cpr, t));
        Map<String, Object> site = AssemvoSiteController.getEventDetail(cpr.Id);
        Assert.areEqual('cpr', ((AssemvoTheme.Theme) site.get('theme')).key);
        Assert.isNotNull(site.get('mapsUrl'));
    }

    @IsTest
    static void invitationPriceCoversFreeAndPaidTickets() {
        Assemvo_Event__c cpr = ev('CPR and First Aid Hands-on Class');
        insert new List<Assemvo_Ticket_Type__c>{
            new Assemvo_Ticket_Type__c(Name = 'Community', Event__c = cpr.Id, Price__c = 0, Active__c = true),
            new Assemvo_Ticket_Type__c(Name = 'Card', Event__c = cpr.Id, Price__c = 40, Active__c = true)
        };
        String html = AssemvoNotificationService.invitationHtml(ev('CPR and First Aid Hands-on Class'), null);
        Assert.isTrue(html.contains('Free, or from $25.00'), 'Free plus several paid prices');
    }

    @IsTest
    static void invitationHasArtworkDetailsAndRegisterButton() {
        Assemvo_Event__c cpr = ev('CPR and First Aid Hands-on Class');
        String html = AssemvoNotificationService.invitationHtml(cpr, 'See you there');
        Assert.isTrue(html.contains('Register now'));
        Assert.isTrue(html.contains('?view=event&amp;id=' + cpr.Id) || html.contains('?view=event&id=' + cpr.Id), 'Register links to the event page');
        Assert.isTrue(html.contains('$25.00') && !html.contains('From $25.00'), 'One paid price is shown as is');
        Assert.isTrue(html.contains('Only 20 left'));
        Assert.isTrue(html.contains('Hands-only CPR practice'));
        Assert.isTrue(html.contains('#b3122d'), 'CPR color');
        Assert.areEqual(1, AssemvoStaffController.sendInvitation(cpr.Id, 'a@example.com, A@example.com', null));
        try {
            AssemvoStaffController.sendInvitation(cpr.Id, 'not-an-email', null);
            Assert.fail('Expected validation error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('not a valid email'), e.getMessage());
        }
    }

    @IsTest
    static void confirmationForInPersonAndOnline() {
        Test.startTest();
        AssemvoRegistrationService.RegisterResult inPerson = book('CPR and First Aid Hands-on Class', 'pat@example.com');
        AssemvoRegistrationService.RegisterResult online = book('Mindfulness Online', 'sam@example.com');
        Test.stopTest();
        Assert.areEqual('PAYMENT_REQUIRED', inPerson.status, 'Paid CPR ticket goes to payment');
        Assemvo_Registration__c r = reg('sam@example.com');
        String html = AssemvoNotificationService.confirmationHtml(r, 'https://example.com/manage');
        Assert.isTrue(html.contains('Thank you, Pat!'));
        Assert.isTrue(html.contains('Join the meeting'));
        Assert.isFalse(html.contains('Scan for directions'));

        Assemvo_Registration__c p = reg('pat@example.com');
        p.Check_In_Code__c = 'Q012345678';
        String html2 = AssemvoNotificationService.confirmationHtml(p, 'https://example.com/manage');
        Assert.isTrue(html2.contains('Getting there'));
        Assert.isTrue(html2.contains('Scan for directions'));
        Assert.isTrue(html2.contains('Your check-in pass'));
        Assert.isTrue(html2.contains('6411 Fannin St'));
        Assert.isTrue(html2.length() < 40000, 'Stays well under the Gmail clipping limit: ' + html2.length());
        Assert.isTrue(AssemvoQrImage.textFor('Q012345678', null).contains('c__checkin=Q012345678'));
        Assert.isTrue(AssemvoQrImage.textFor(null, '6411 Fannin St').startsWith('https://maps.google.com/?q=6411+Fannin'));
        Assert.isNull(AssemvoQrImage.textFor('bad code!', null));
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
        RestContext.request.params.put('c', 'Q012345678');
        AssemvoQrImage.image();
        Assert.areEqual(200, RestContext.response.statusCode);
        RestContext.request.params.clear();
        AssemvoQrImage.image();
        Assert.areEqual(400, RestContext.response.statusCode);
    }

    static AssemvoRegistrationService.RegisterResult book(String eventName, String email) {
        AssemvoRegistrationService.RegisterRequest q = new AssemvoRegistrationService.RegisterRequest();
        q.eventId = ev(eventName).Id;
        q.ticketTypeId = [SELECT Id FROM Assemvo_Ticket_Type__c WHERE Event__r.Name = :eventName LIMIT 1].Id;
        q.firstName = 'Pat';
        q.lastName = 'Lee';
        q.email = email;
        q.sessionIds = new List<String>();
        return AssemvoRegistrationService.register(q);
    }

    static Assemvo_Registration__c reg(String email) {
        return [SELECT Id, Name, First_Name__c, Email__c, Amount__c, Ticket_Type__r.Name, Check_In_Code__c,
            Event__c, Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Online_Join_Link__c, Event__r.Format__c,
            Event__r.Type__c, Event__r.Summary__c, Event__r.Theme__c, Event__r.Address__c, Event__r.Image_URL__c,
            (SELECT Session__r.Name, Session__r.Start__c, Session__r.End__c, Session__r.Room__c, Session__r.Online_Join_Link__c FROM Session_Registrations__r)
            FROM Assemvo_Registration__c WHERE Email__c = :email];
    }
}
