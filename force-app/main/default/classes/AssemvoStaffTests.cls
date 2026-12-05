@IsTest
private class AssemvoStaffTests {

    @TestSetup
    static void setup() {
        Assemvo_Event__c ev = new Assemvo_Event__c(Name = 'Staff Test Conference', Type__c = 'Conference', Format__c = 'In Person',
            Status__c = 'Published', Start__c = System.now().addDays(10), End__c = System.now().addDays(11), Capacity__c = 10, Waitlist_Enabled__c = true);
        insert ev;
        insert new List<Assemvo_Ticket_Type__c>{
            new Assemvo_Ticket_Type__c(Name = 'Free', Event__c = ev.Id, Price__c = 0, Active__c = true),
            new Assemvo_Ticket_Type__c(Name = 'Paid', Event__c = ev.Id, Price__c = 100, Active__c = true)
        };
        insert new Assemvo_Session__c(Name = 'Opening', Event__c = ev.Id, Start__c = ev.Start__c, End__c = ev.Start__c.addHours(1), Capacity__c = 5);
    }

    static Assemvo_Event__c ev() {
        return [SELECT Id, Start__c, End__c FROM Assemvo_Event__c LIMIT 1];
    }

    static AssemvoRegistrationService.RegisterResult book(String email, String ticketName) {
        AssemvoRegistrationService.RegisterRequest r = new AssemvoRegistrationService.RegisterRequest();
        r.eventId = ev().Id;
        r.ticketTypeId = [SELECT Id FROM Assemvo_Ticket_Type__c WHERE Name = :ticketName].Id;
        r.firstName = 'Pat';
        r.lastName = email.substringBefore('@');
        r.email = email;
        r.sessionIds = new List<String>();
        return AssemvoRegistrationService.register(r);
    }

    @IsTest
    static void qrEncoderProducesValidSizesAndImages() {
        List<String> small = AssemvoQrCode.encode('HELLO');
        Assert.areEqual(21, small.size());
        Assert.areEqual(21, small[0].length());
        Assert.areEqual('1111111', small[0].left(7), 'Finder pattern top row');
        List<String> big = AssemvoQrCode.encode(AssemvoConfig.checkInUrl('ABCDEFGHJK'));
        Assert.isTrue(big.size() >= 37 && big.size() <= 41, 'URL fits version 5 or 6: ' + big.size());
        Blob png = AssemvoQrCode.toPng(big, 4);
        Assert.areEqual('89504e470d0a1a0a', EncodingUtil.convertToHex(png).left(16));
        Assert.isTrue(AssemvoQrCode.toHtmlTable(small, 4).startsWith('<table'));
        try {
            AssemvoQrCode.encode('x'.repeat(200));
            Assert.fail('Expected too long');
        } catch (IllegalArgumentException e) {
            Assert.isTrue(e.getMessage().contains('too long'));
        }
    }

    @IsTest
    static void confirmedRegistrationsGetCheckInCodeAndQrOnBookingPage() {
        AssemvoRegistrationService.RegisterResult r = book('qr@example.com', 'Free');
        Assemvo_Registration__c reg = [SELECT Check_In_Code__c FROM Assemvo_Registration__c];
        Assert.areEqual(10, reg.Check_In_Code__c.length());
        Map<String, Object> booking = AssemvoSiteController.getBooking(r.manageToken);
        Assert.areEqual(reg.Check_In_Code__c, booking.get('checkInCode'));
        Assert.isNotNull(booking.get('qr'));
    }

    @IsTest
    static void paidRegistrationGetsCodeAfterPayment() {
        AssemvoRegistrationService.RegisterResult r = book('paid@example.com', 'Paid');
        Assert.isNull([SELECT Check_In_Code__c FROM Assemvo_Registration__c].Check_In_Code__c);
        String ref = r.paymentUrl.substringAfter('ref=').substringBefore('&');
        String sig = r.paymentUrl.substringAfter('sig=');
        AssemvoSiteController.completeTestPayment(ref, sig, 'approved', '4242', null);
        Assert.isNotNull([SELECT Check_In_Code__c FROM Assemvo_Registration__c].Check_In_Code__c);
    }

    @IsTest
    static void checkInByCodeAndByScannedLink() {
        book('a@example.com', 'Free');
        book('b@example.com', 'Free');
        List<Assemvo_Registration__c> regs = [SELECT Id, Check_In_Code__c FROM Assemvo_Registration__c ORDER BY Last_Name__c];
        Test.startTest();
        Map<String, Object> first = AssemvoStaffController.checkIn(regs[0].Check_In_Code__c.toLowerCase());
        Map<String, Object> again = AssemvoStaffController.checkIn(regs[0].Check_In_Code__c);
        Map<String, Object> byLink = AssemvoStaffController.checkIn(AssemvoConfig.checkInUrl(regs[1].Check_In_Code__c));
        Map<String, Object> missing = AssemvoStaffController.checkIn('NOPE123');
        Test.stopTest();
        Assert.areEqual('CHECKED_IN', first.get('result'));
        Assert.areEqual('ALREADY', again.get('result'));
        Assert.areEqual('CHECKED_IN', byLink.get('result'));
        Assert.areEqual('NOT_FOUND', missing.get('result'));
        Assert.areEqual(2, [SELECT COUNT() FROM Assemvo_Registration__c WHERE Attended__c = true]);
    }

    @IsTest
    static void cancelledRegistrationCannotCheckIn() {
        book('c@example.com', 'Free');
        Assemvo_Registration__c reg = [SELECT Id, Check_In_Code__c FROM Assemvo_Registration__c];
        AssemvoStaffController.cancelRegistration(reg.Id);
        Assert.areEqual('Cancelled', [SELECT Status__c FROM Assemvo_Registration__c].Status__c);
        Assert.areEqual('NOT_CONFIRMED', AssemvoStaffController.checkIn(reg.Check_In_Code__c).get('result'));
        try {
            AssemvoStaffController.setAttendance(reg.Id, true);
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('confirmed'));
        }
    }

    @IsTest
    static void event360AndListShowCounts() {
        book('d@example.com', 'Free');
        book('e@example.com', 'Free');
        Assemvo_Registration__c reg = [SELECT Id FROM Assemvo_Registration__c LIMIT 1];
        AssemvoStaffController.setAttendance(reg.Id, true);
        insert new Assemvo_Waitlist_Entry__c(Event__c = ev().Id, First_Name__c = 'W', Last_Name__c = 'L', Email__c = 'w@example.com', Status__c = 'Waiting', Unique_Key__c = 'k');

        Map<String, Object> data = AssemvoStaffController.getEvent360(ev().Id);
        Map<String, Object> k = (Map<String, Object>) data.get('kpis');
        Assert.areEqual(2, k.get('registered'));
        Assert.areEqual(1, k.get('attended'));
        Assert.areEqual(1, k.get('notYetCheckedIn'));
        Assert.areEqual(1, k.get('waitlist'));
        Assert.areEqual(2, ((List<Object>) data.get('attendees')).size());
        Assert.areEqual(1, ((List<Object>) data.get('sessions')).size());
        Assert.areEqual(2, ((List<Object>) data.get('tickets')).size());

        for (String f : new List<String>{ 'Upcoming', 'Past', 'Draft', 'All' }) {
            AssemvoStaffController.listEvents('Staff', f);
        }
        List<Map<String, Object>> upcoming = AssemvoStaffController.listEvents(null, 'Upcoming');
        Assert.areEqual(2, upcoming[0].get('registered'));
        Assert.areEqual(1, upcoming[0].get('attended'));
        Assert.areEqual(1, upcoming[0].get('waitlist'));

        AssemvoStaffController.setAttendance(reg.Id, false);
        Assert.isFalse([SELECT Attended__c FROM Assemvo_Registration__c WHERE Id = :reg.Id].Attended__c);
        Assert.areEqual(1, AssemvoStaffController.inviteWaitlist(ev().Id));
        AssemvoStaffController.setStatus(ev().Id, 'On Hold');
        Assert.areEqual('On Hold', [SELECT Status__c FROM Assemvo_Event__c].Status__c);
        Assert.isFalse(AssemvoStaffController.getQr(reg.Id).isEmpty());
        try {
            AssemvoStaffController.setStatus(ev().Id, 'Bogus');
            Assert.fail('Expected error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Unknown'));
        }
    }

    @IsTest
    static void noShowFollowUpsAfterEventEnds() {
        book('show@example.com', 'Free');
        book('noshow@example.com', 'Free');
        Assemvo_Registration__c attended = [SELECT Id FROM Assemvo_Registration__c WHERE Email__c = 'show@example.com'];
        AssemvoStaffController.setAttendance(attended.Id, true);
        try {
            AssemvoStaffController.sendNoShowEmails(ev().Id);
            Assert.fail('Expected error before the event ends');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('after the event'));
        }
        Assemvo_Event__c e = ev();
        e.Start__c = System.now().addDays(-2);
        e.End__c = System.now().addDays(-1);
        update e;
        Test.startTest();
        new AssemvoNoShowJob().execute(null);
        Test.stopTest();
        Assert.isTrue([SELECT No_Show_Email_Sent__c FROM Assemvo_Registration__c WHERE Email__c = 'noshow@example.com'].No_Show_Email_Sent__c);
        Assert.isFalse([SELECT No_Show_Email_Sent__c FROM Assemvo_Registration__c WHERE Email__c = 'show@example.com'].No_Show_Email_Sent__c);
        Assert.isTrue([SELECT No_Shows_Processed__c FROM Assemvo_Event__c].No_Shows_Processed__c);
        Assert.areEqual(0, AssemvoStaffController.sendNoShowEmails(ev().Id), 'Nobody is emailed twice');
        Map<String, Object> k = (Map<String, Object>) AssemvoStaffController.getEvent360(ev().Id).get('kpis');
        Assert.areEqual(1, k.get('noShows'));
        Assert.areEqual(1, k.get('noShowEmailsSent'));
    }

    @IsTest
    static void scheduleNoShowJobOnce() {
        Test.startTest();
        // The org may already run the real job; remove it inside the test (rolled back afterwards).
        for (CronTrigger ct : [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :AssemvoNoShowJob.JOB_NAME]) {
            System.abortJob(ct.Id);
        }
        Boolean first = AssemvoNoShowJob.scheduleDaily();
        Boolean second = AssemvoNoShowJob.scheduleDaily();
        Test.stopTest();
        Assert.isTrue(first);
        Assert.isFalse(second);
    }
}
