@IsTest
private class AssemvoAiTests {
    public class ClaudeMock implements HttpCalloutMock {
        public String stopReason = 'end_turn';
        public HttpRequest last;
        public HttpResponse respond(HttpRequest req) {
            last = req;
            HttpResponse res = new HttpResponse();
            res.setStatusCode(200);
            if (req.getMethod() == 'GET') {
                res.setBody('{"id":"claude-opus-5-5","display_name":"Claude Opus 5.5"}');
                return res;
            }
            String copy = JSON.serialize(new Map<String, Object>{ 'headline' => 'Beat cancer early', 'summary' => 'A free forum on screening.',
                'description' => 'Para one.\n\nPara two.', 'emailSubject' => 'Join us', 'emailBody' => 'Hello. Register today.', 'socialPost' => 'Join us!' });
            res.setBody(JSON.serialize(new Map<String, Object>{
                'id' => 'msg_1', 'type' => 'message', 'stop_reason' => stopReason,
                'content' => new List<Object>{ new Map<String, Object>{ 'type' => 'thinking', 'thinking' => '' }, new Map<String, Object>{ 'type' => 'text', 'text' => copy } }
            }));
            return res;
        }
    }

    static Assemvo_Event__c event(String name, String type, Integer startDays, Integer capacity, String status) {
        return new Assemvo_Event__c(Name = name, Type__c = type, Format__c = 'In Person', Status__c = status, Waitlist_Enabled__c = true,
            Start__c = System.now().addDays(startDays), End__c = System.now().addDays(startDays).addHours(3), Capacity__c = capacity);
    }

    @TestSetup
    static void setup() {
        insert new Assemvo_Integration_Config__c(Name = 'AI', Kind__c = 'AI', Provider__c = 'Anthropic Claude', Active__c = true,
            Secret_Key__c = 'sk-ant-test-key-1234', Model__c = 'claude-opus-5-5');
        Assemvo_Event__c soldOut = event('Heart Healthy Cooking Demo', 'Class', 20, 2, 'Published');
        Assemvo_Event__c lowFill = event('Cancer Survivorship Workshop', 'Class', 8, 20, 'Published');
        Assemvo_Event__c pastCancer = event('Cancer Screening Night', 'Class', -30, 10, 'Completed');
        Assemvo_Event__c fast = event('AI in Clinical Practice Summit', 'Conference', 40, 10, 'Published');
        insert new List<Assemvo_Event__c>{ soldOut, lowFill, pastCancer, fast };
        Assemvo_Ticket_Type__c t = new Assemvo_Ticket_Type__c(Name = 'Free', Event__c = soldOut.Id, Price__c = 0, Active__c = true);
        insert t;
        Assemvo_Session__c full = new Assemvo_Session__c(Name = 'Generative AI for documentation', Event__c = fast.Id, Start__c = fast.Start__c,
            End__c = fast.Start__c.addHours(1), Capacity__c = 2, Seats_Taken__c = 2);
        insert full;
        insert new Assemvo_Session_Speaker__c(Session__c = full.Id, Speaker__c = null, Role__c = 'Speaker');

        List<Assemvo_Registration__c> regs = new List<Assemvo_Registration__c>();
        Integer k = 0;
        for (Integer i = 0; i < 2; i++) {
            regs.add(r(soldOut, 'sold' + i, false, k++));
        }
        for (Integer i = 0; i < 2; i++) {
            regs.add(r(lowFill, 'low' + i, false, k++));
        }
        for (Integer i = 0; i < 6; i++) {
            regs.add(r(pastCancer, 'past' + i, i < 3, k++));
        }
        for (Integer i = 0; i < 6; i++) {
            regs.add(r(fast, 'fast' + i, false, k++));
        }
        insert regs;
        soldOut.Seats_Taken__c = 2;
        lowFill.Seats_Taken__c = 2;
        pastCancer.Seats_Taken__c = 6;
        fast.Seats_Taken__c = 6;
        update new List<Assemvo_Event__c>{ soldOut, lowFill, pastCancer, fast };

        List<Assemvo_Waitlist_Entry__c> wl = new List<Assemvo_Waitlist_Entry__c>();
        for (Integer i = 0; i < 3; i++) {
            wl.add(new Assemvo_Waitlist_Entry__c(Event__c = soldOut.Id, First_Name__c = 'W', Last_Name__c = 'L' + i, Email__c = 'w' + i + '@example.com',
                Status__c = 'Waiting', Unique_Key__c = soldOut.Id + ':event:w' + i + '@example.com'));
        }
        for (Integer i = 0; i < 2; i++) {
            wl.add(new Assemvo_Waitlist_Entry__c(Event__c = fast.Id, Session__c = full.Id, First_Name__c = 'S', Last_Name__c = 'W' + i, Email__c = 's' + i + '@example.com',
                Status__c = 'Waiting', Unique_Key__c = fast.Id + ':' + full.Id + ':s' + i + '@example.com'));
        }
        insert wl;
    }

    static Assemvo_Registration__c r(Assemvo_Event__c e, String who, Boolean attended, Integer k) {
        return new Assemvo_Registration__c(Event__c = e.Id, First_Name__c = 'P', Last_Name__c = who, Email__c = who + '@example.com',
            Status__c = 'Confirmed', Confirmed_At__c = System.now().addDays(-1), Attended__c = attended, Unique_Key__c = e.Id + ':' + who,
            Check_In_Code__c = 'CODE' + String.valueOf(1000 + k));
    }

    static Id eventId(String name) {
        return [SELECT Id FROM Assemvo_Event__c WHERE Name = :name].Id;
    }

    @IsTest
    static void insightsFindDemandSignalsAndCalendarIdeas() {
        Map<String, Object> data = AssemvoAiController.getInsights();
        Set<String> kinds = new Set<String>();
        for (Object o : (List<Object>) data.get('radar')) {
            kinds.add((String) ((Map<String, Object>) o).get('kind'));
        }
        Assert.isTrue(kinds.containsAll(new Set<String>{ 'SOLD_OUT', 'SESSION_FULL', 'LOW_FILL', 'FAST' }), String.valueOf(kinds));
        List<Object> calendar = (List<Object>) data.get('calendar');
        Assert.isFalse(calendar.isEmpty());
        Map<String, Object> first = (Map<String, Object>) calendar[0];
        Assert.isNotNull(first.get('title'));
        Assert.isFalse(((List<Object>) first.get('reasons')).isEmpty());
        Assert.isFalse(((List<Object>) data.get('topics')).isEmpty());
        Assert.isFalse(((List<Object>) data.get('briefing')).isEmpty());
        Assert.isTrue((Boolean) data.get('claude'));
    }

    @IsTest
    static void calendarDateRules() {
        Assert.areEqual(Date.newInstance(2027, 2, 5), AssemvoHealthCalendar.dateIn(AssemvoHealthCalendar.byKey('wear-red'), 2027), 'First Friday of February');
        Assert.areEqual(Date.newInstance(2027, 3, 11), AssemvoHealthCalendar.dateIn(AssemvoHealthCalendar.byKey('world-kidney-day'), 2027), 'Second Thursday of March');
        Assert.areEqual(Date.newInstance(2028, 2, 29), AssemvoHealthCalendar.dateIn(AssemvoHealthCalendar.byKey('rare-disease-day'), 2028), 'Last day of February');
        Assert.areEqual(Date.newInstance(2027, 2, 4), AssemvoHealthCalendar.nextDate(AssemvoHealthCalendar.byKey('world-cancer-day'), Date.newInstance(2026, 12, 5)));
        Assert.areEqual(6, AssemvoHealthCalendar.weekday(Date.newInstance(2026, 12, 5)), 'Saturday');
        Assert.isTrue(AssemvoAiService.matches('AI in Clinical Practice', new List<String>{ 'ai' }));
        Assert.isFalse(AssemvoAiService.matches('World AIDS Day', new List<String>{ 'ai' }));
        Assert.isTrue(AssemvoAiService.matches('Cancers and survivors', new List<String>{ 'cancer' }));
    }

    @IsTest
    static void createDraftFromSuggestion() {
        Id evId = AssemvoAiController.createFromSuggestion('world-cancer-day');
        Assemvo_Event__c e = [SELECT Status__c, Type__c, Capacity__c, Business_Unit__c, (SELECT Id FROM Sessions__r), (SELECT Price__c FROM Ticket_Types__r) FROM Assemvo_Event__c WHERE Id = :evId];
        Assert.areEqual('Draft', e.Status__c);
        Assert.areEqual('AI Studio', e.Business_Unit__c);
        Assert.areEqual(3, e.Sessions__r.size());
        Assert.areEqual(1, e.Ticket_Types__r.size());
        Assert.isTrue(e.Capacity__c >= 150);
    }

    @IsTest
    static void repeatDateMovesAndInvitesWaitlist() {
        Map<String, Object> res = AssemvoAiController.createRepeat(eventId('Heart Healthy Cooking Demo'), true);
        Assert.areEqual('Published', res.get('status'));
        Assert.areEqual(3, res.get('moved'));
        Assert.areEqual(3, res.get('invited'));
        Id newId = (Id) res.get('eventId');
        Assert.areEqual(3, [SELECT COUNT() FROM Assemvo_Waitlist_Entry__c WHERE Event__c = :newId AND Status__c = 'Invited']);
        Assert.areEqual(3, [SELECT COUNT() FROM Assemvo_Waitlist_Entry__c WHERE Event__c = :eventId('Heart Healthy Cooking Demo') AND Status__c = 'Transferred']);
        Assert.areEqual(1, [SELECT COUNT() FROM Assemvo_Ticket_Type__c WHERE Event__c = :newId]);
    }

    @IsTest
    static void overflowSessionInvitesSessionWaitlist() {
        Assemvo_Session__c s = [SELECT Id FROM Assemvo_Session__c WHERE Name = 'Generative AI for documentation'];
        Map<String, Object> res = AssemvoAiController.createOverflow(s.Id, true);
        Assert.areEqual(2, res.get('invited'));
        Id newSession = (Id) res.get('sessionId');
        Assemvo_Session__c copy = [SELECT Name, Room__c, Capacity__c, (SELECT Id FROM Session_Speakers__r) FROM Assemvo_Session__c WHERE Id = :newSession];
        Assert.isTrue(copy.Name.endsWith('(overflow room)'));
        Assert.areEqual(1, copy.Session_Speakers__r.size());
        Assert.areEqual(2, [SELECT COUNT() FROM Assemvo_Waitlist_Entry__c WHERE Session__c = :newSession AND Status__c = 'Invited']);
    }

    @IsTest
    static void templateCopyWhenClaudeIsOff() {
        Assemvo_Integration_Config__c c = [SELECT Id FROM Assemvo_Integration_Config__c];
        c.Active__c = false;
        update c;
        Id evId = eventId('Cancer Survivorship Workshop');
        Map<String, Object> copy = AssemvoAiController.draftCopy(evId, null, null);
        Assert.areEqual('Template', copy.get('source'));
        Assert.isTrue(((String) copy.get('description')).contains('waitlist'));
        AssemvoAiController.applyCopy(evId, (String) copy.get('summary'), (String) copy.get('description'));
        Assert.areEqual(copy.get('description'), [SELECT Description__c FROM Assemvo_Event__c WHERE Id = :evId].Description__c);
        Assert.areEqual('Template', AssemvoAiController.draftCopy(null, 'world-health-day', 'upbeat').get('source'));
    }

    @IsTest
    static void claudeWritesCopyWithStructuredOutput() {
        ClaudeMock mock = new ClaudeMock();
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        Map<String, Object> copy = AssemvoAiController.draftCopy(null, 'world-cancer-day', 'warm');
        Test.stopTest();
        Assert.areEqual('Claude', copy.get('source'));
        Assert.areEqual('Beat cancer early', copy.get('headline'));
        Assert.areEqual('sk-ant-test-key-1234', mock.last.getHeader('x-api-key'));
        Assert.areEqual('2026-10-21', mock.last.getHeader('anthropic-version'));
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(mock.last.getBody());
        Assert.areEqual('claude-opus-5-5', body.get('model'));
        Assert.areEqual('default', body.get('fallbacks'));
        Map<String, Object> oc = (Map<String, Object>) body.get('output_config');
        Assert.areEqual('json_schema', ((Map<String, Object>) oc.get('format')).get('type'));
    }

    @IsTest
    static void claudeRefusalIsReported() {
        ClaudeMock mock = new ClaudeMock();
        mock.stopReason = 'refusal';
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        try {
            AssemvoAiController.draftCopy(eventId('Cancer Survivorship Workshop'), null, null);
            Assert.fail('Expected refusal');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('declined'), e.getMessage());
        }
        Test.stopTest();
    }

    @IsTest
    static void promptBuilderWritesCopyFirst() {
        AssemvoPromptBuilder.mockText = '```json\n{"headline":"Know your heart","summary":"A free class.","description":"Para one.\\n\\nPara two.",'
            + '"emailSubject":"Join us","emailBody":"Hello. Register today.","socialPost":"Join us!"}\n```';
        Map<String, Object> copy = AssemvoAiController.draftCopy(null, 'world-heart-day', 'upbeat');
        Assert.areEqual('Prompt Builder', copy.get('source'));
        Assert.areEqual('Know your heart', copy.get('headline'));
        Assert.isTrue(((String) copy.get('description')).contains('\n\nPara two'));
        Map<String, Object> brief = (Map<String, Object>) JSON.deserializeUntyped(AssemvoPromptBuilder.lastBrief);
        Assert.areEqual('upbeat', brief.get('tone'));
        Assert.isFalse(AssemvoPromptBuilder.lastBrief.contains('@'), 'No attendee data in the brief');
        Assert.isTrue(AssemvoAiController.testPromptBuilder().startsWith('Prompt Builder is working'));
    }

    @IsTest
    static void promptBuilderBadReplyFallsBack() {
        Assemvo_Integration_Config__c c = [SELECT Id FROM Assemvo_Integration_Config__c];
        c.Active__c = false;
        update c;
        AssemvoPromptBuilder.mockText = 'Sorry, I cannot help with that.';
        Map<String, Object> copy = AssemvoAiController.draftCopy(eventId('Cancer Survivorship Workshop'), null, null);
        Assert.areEqual('Template', copy.get('source'));
        Assert.isTrue(((String) copy.get('notice')).contains('unexpected format'), (String) copy.get('notice'));
        AssemvoPromptBuilder.mockText = '{"headline":"Only a headline"}';
        Assert.isTrue(AssemvoAiController.testPromptBuilder().startsWith('Failed'));
    }

    @IsTest
    static void promptBuilderLiveCallIsSafeInTests() {
        // Einstein generation is not available inside Apex tests: the call must fail cleanly.
        AssemvoPromptBuilder.liveInTest = true;
        String r = AssemvoAiController.testPromptBuilder();
        Assert.isTrue(r.startsWith('Failed') || r.startsWith('Prompt Builder is working'), r);
    }

    @IsTest
    static void promptBuilderFriendlyErrors() {
        Assert.isTrue(AssemvoPromptBuilder.friendly('No active template version', AssemvoPromptBuilder.BRIEFING_TEMPLATE).contains('Assemvo Studio Briefing'));
        Assert.isTrue(AssemvoPromptBuilder.friendly('Insufficient permission', AssemvoPromptBuilder.TEMPLATE).contains('Prompt Template User'));
        Assert.isTrue(AssemvoPromptBuilder.friendly('boom', AssemvoPromptBuilder.TEMPLATE).contains('boom'));
    }

    @IsTest
    static void promptBuilderWritesBriefing() {
        AssemvoPromptBuilder.mockText = '```json\n{"headline":"Two sold-out events to act on","points":["Open a repeat date.","Promote the class.",""]}\n```';
        Map<String, Object> b = AssemvoAiController.getAiBriefing();
        Assert.areEqual('Prompt Builder', b.get('source'));
        Assert.areEqual('Two sold-out events to act on', b.get('headline'));
        Assert.areEqual(2, ((List<Object>) b.get('points')).size());
        Map<String, Object> facts = (Map<String, Object>) JSON.deserializeUntyped(AssemvoPromptBuilder.lastBrief);
        Assert.isTrue(facts.containsKey('demandSignals') && facts.containsKey('ruleSummary'));
        Assert.isFalse(AssemvoPromptBuilder.lastBrief.contains('@'), 'No attendee data in the facts');
    }

    @IsTest
    static void briefingFallsBackToRules() {
        AssemvoPromptBuilder.mockText = '{"headline":"No points"}';
        Map<String, Object> b = AssemvoAiController.getAiBriefing();
        Assert.areEqual('Rules', b.get('source'));
        Assert.isFalse(((List<Object>) b.get('points')).isEmpty());
        Assert.isTrue(((String) b.get('notice')).contains('points'));
    }

    @IsTest
    static void aiSettings() {
        Map<String, Object> s = AssemvoAiController.getAiSettings();
        Assert.isTrue((Boolean) s.get('active'));
        Assert.isFalse(JSON.serialize(s).contains('test-key'), 'Key must not leave the server');
        try {
            AssemvoAiController.saveAiSettings('{"apiKey":"nope","active":true}');
            Assert.fail('Expected validation error');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('sk-ant-'));
        }
        Test.setMock(HttpCalloutMock.class, new ClaudeMock());
        Test.startTest();
        String result = AssemvoAiController.testAiSettings();
        Test.stopTest();
        Assert.isTrue(result.contains('Claude Opus 5.5'), result);
    }

    @IsTest
    static void saveAiSettingsKeepsKey() {
        AssemvoAiController.saveAiSettings('{"apiKey":"","model":"","active":false}');
        Assemvo_Integration_Config__c c = [SELECT Secret_Key__c, Model__c, Active__c FROM Assemvo_Integration_Config__c];
        Assert.areEqual('sk-ant-test-key-1234', c.Secret_Key__c);
        Assert.areEqual('claude-opus-5-5', c.Model__c);
        Assert.isFalse(c.Active__c);
    }
}
