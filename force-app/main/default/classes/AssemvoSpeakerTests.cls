@IsTest
private class AssemvoSpeakerTests {
    @TestSetup
    static void setup() {
        Assemvo_Event__c conf = new Assemvo_Event__c(Name = 'Heart Symposium', Type__c = 'Conference', Format__c = 'In Person', Status__c = 'Published',
            Start__c = System.now().addDays(20), End__c = System.now().addDays(21), Capacity__c = 100, Venue__c = 'Hall A');
        Assemvo_Event__c cls = new Assemvo_Event__c(Name = 'CPR Class', Type__c = 'Class', Format__c = 'In Person', Status__c = 'Published',
            Start__c = System.now().addDays(5), End__c = System.now().addDays(5).addHours(2), Capacity__c = 20, Venue__c = 'Room 1');
        insert new List<Assemvo_Event__c>{ conf, cls };
        insert new List<Assemvo_Session__c>{
            new Assemvo_Session__c(Name = 'Heart failure update', Event__c = conf.Id, Start__c = conf.Start__c, End__c = conf.Start__c.addHours(1), CME_Credits__c = 1),
            new Assemvo_Session__c(Name = 'Valve imaging', Event__c = conf.Id, Start__c = conf.Start__c.addHours(2), End__c = conf.Start__c.addHours(3))
        };
        insert new List<Assemvo_Speaker__c>{
            new Assemvo_Speaker__c(Name = 'Dr. Anita Patel', Credentials__c = 'MD, FACC', Title__c = 'Cardiologist', Organization__c = 'Sample Heart Institute',
                Specialty__c = 'Heart failure', Qualifications__c = 'Board certified in cardiology\n- Fellow, American College of Cardiology\n\n', Email__c = 'anita@example.com'),
            new Assemvo_Speaker__c(Name = 'Maria Gomez', Credentials__c = 'RN', Title__c = 'CPR Instructor', Disclosure__c = 'None', Email__c = 'maria@example.com'),
            new Assemvo_Speaker__c(Name = 'Sam Lee')
        };
    }

    static Id eventId(String name) { return [SELECT Id FROM Assemvo_Event__c WHERE Name = :name].Id; }
    static Id sessionId(String name) { return [SELECT Id FROM Assemvo_Session__c WHERE Name = :name].Id; }
    static Id speakerId(String name) { return [SELECT Id FROM Assemvo_Speaker__c WHERE Name = :name].Id; }

    @IsTest
    static void namesAndInitials() {
        Assert.areEqual('Dr. Anita Patel, MD, FACC', AssemvoSpeakers.displayName('Dr. Anita Patel', 'MD, FACC'));
        Assert.areEqual('R. Chen, RN', AssemvoSpeakers.displayName('R. Chen, RN', 'RN'), 'Credentials are not repeated');
        Assert.areEqual('Sam Lee', AssemvoSpeakers.displayName('Sam Lee', null));
        Assert.areEqual('AP', AssemvoSpeakers.initials('Dr. Anita Patel'));
        Assert.areEqual('RC', AssemvoSpeakers.initials('R. Chen, RN'));
        Assert.areEqual('S', AssemvoSpeakers.initials('Sam'));
        Assert.areEqual('?', AssemvoSpeakers.initials(null));
    }

    @IsTest
    static void eventAndSessionSpeakersMergeIntoOneEntry() {
        Id conf = eventId('Heart Symposium');
        Id patel = speakerId('Dr. Anita Patel');
        AssemvoSpeakers.link(conf, patel, null, 'Keynote');
        AssemvoSpeakers.link(conf, patel, sessionId('Heart failure update'), 'Speaker');
        AssemvoSpeakers.link(conf, speakerId('Sam Lee'), sessionId('Valve imaging'), 'Not a role');

        List<Map<String, Object>> staff = AssemvoSpeakers.forEvent(conf, true);
        Assert.areEqual(2, staff.size());
        Map<String, Object> p = staff[0];
        Assert.areEqual('Dr. Anita Patel, MD, FACC', p.get('displayName'));
        Assert.areEqual('Keynote, Speaker', p.get('roleLabel'));
        Assert.areEqual(1, ((List<Object>) p.get('sessions')).size());
        Assert.areEqual(2, ((List<String>) p.get('qualifications')).size(), 'Blank lines dropped, list markers removed');
        Assert.areEqual('Fellow, American College of Cardiology', ((List<String>) p.get('qualifications'))[1]);
        Assert.areEqual('anita@example.com', p.get('email'));
        Assert.areEqual(true, p.get('needsDisclosure'), 'CME session speaker without a disclosure');
        Assert.areEqual(false, staff[1].get('needsDisclosure'));
        Assert.areEqual('Speaker', staff[1].get('roleLabel'), 'Unknown role falls back to Speaker');

        Map<String, Object> pub = AssemvoSpeakers.forEvent(conf, false)[0];
        Assert.isFalse(pub.containsKey('email'), 'Email never goes to the website');
        Assert.isFalse(pub.containsKey('needsDisclosure'));
        Assert.isFalse(pub.containsKey('cme'));

        Assert.areEqual('Dr. Anita Patel, MD, FACC and 1 more', AssemvoSpeakers.leadLine(conf, 1));
        Assert.areEqual('Dr. Anita Patel, MD, FACC; Sam Lee', AssemvoSpeakers.leadLine(conf, 3));
        Assert.isNull(AssemvoSpeakers.leadLine(eventId('CPR Class'), 3));
        Assert.areEqual('Dr. Anita Patel, MD, FACC', AssemvoSpeakers.namesBySession(conf).get(sessionId('Heart failure update')));
    }

    @IsTest
    static void linkRulesAndUnlink() {
        Id conf = eventId('Heart Symposium');
        Id cls = eventId('CPR Class');
        Id maria = speakerId('Maria Gomez');
        Id link = AssemvoSpeakers.link(cls, maria, null, 'Instructor');
        expectError(cls, maria, null, 'already on the event');
        expectError(cls, maria, sessionId('Valve imaging'), 'not part of this event');
        expectError(cls, null, null, 'Choose a speaker');
        Id sl = AssemvoSpeakers.link(conf, maria, sessionId('Valve imaging'), 'Panelist');
        expectError(conf, maria, sessionId('Valve imaging'), 'already on that session');

        AssemvoSpeakers.unlink(link);
        AssemvoSpeakers.unlink(sl);
        AssemvoSpeakers.unlink(null);
        Assert.areEqual(0, [SELECT COUNT() FROM Assemvo_Event_Speaker__c]);
        Assert.areEqual(0, [SELECT COUNT() FROM Assemvo_Session_Speaker__c]);
        Assert.areEqual(3, [SELECT COUNT() FROM Assemvo_Speaker__c], 'Profiles are kept');
        try {
            AssemvoSpeakers.unlink(maria);
            Assert.fail('Only links can be removed');
        } catch (AssemvoSpeakers.SpeakerException e) {
            Assert.isTrue(e.getMessage().contains('Not a speaker link'));
        }
    }

    static void expectError(Id ev, Id sp, Id ses, String text) {
        try {
            AssemvoSpeakers.link(ev, sp, ses, 'Speaker');
            Assert.fail('Expected: ' + text);
        } catch (AssemvoSpeakers.SpeakerException e) {
            Assert.isTrue(e.getMessage().contains(text), e.getMessage());
        }
    }

    @IsTest
    static void staffAndSiteControllersAndEmails() {
        Id cls = eventId('CPR Class');
        Id maria = speakerId('Maria Gomez');
        Id link = AssemvoStaffController.addSpeaker(cls, maria, null, 'Instructor');
        try {
            AssemvoStaffController.addSpeaker(cls, maria, null, 'Instructor');
            Assert.fail('Duplicate should fail');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('already on the event'), e.getMessage());
        }

        List<Object> staff = (List<Object>) AssemvoStaffController.getEvent360(cls).get('speakers');
        Assert.areEqual(1, staff.size());
        Map<String, Object> site = AssemvoSiteController.getEventDetail(cls);
        Map<String, Object> pub = (Map<String, Object>) ((List<Object>) site.get('speakers'))[0];
        Assert.areEqual('Maria Gomez, RN', pub.get('displayName'));
        Assert.isFalse(pub.containsKey('email'));

        Assemvo_Event__c e = [SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Summary__c, Theme__c, Image_URL__c,
            Online_Join_Link__c, Capacity__c, Seats_Available__c, (SELECT Name FROM Sessions__r), (SELECT Price__c FROM Ticket_Types__r) FROM Assemvo_Event__c WHERE Id = :cls];
        String html = AssemvoNotificationService.invitationHtml(e, null);
        Assert.isTrue(html.contains('Led by') && html.contains('Maria Gomez, RN'), 'Invitation names the instructor');
        Assert.isFalse(html.contains('maria@example.com'));

        AssemvoStaffController.removeSpeaker(link);
        Assert.areEqual(0, [SELECT COUNT() FROM Assemvo_Event_Speaker__c]);
        try {
            AssemvoStaffController.removeSpeaker(maria);
            Assert.fail('Expected an error');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('Not a speaker link'), ex.getMessage());
        }
    }
}
