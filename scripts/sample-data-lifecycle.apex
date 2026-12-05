// Extra sample events so Event 360 shows every lifecycle color. Safe to re-run.
delete [SELECT Id FROM Assemvo_Event__c WHERE Business_Unit__c = 'Sample' AND Name IN ('Diabetes Support Group (live now)', 'Healthy Heart Cooking Series')];
Assemvo_Event__c live = new Assemvo_Event__c(Name = 'Diabetes Support Group (live now)', Type__c = 'Event', Format__c = 'Hybrid', Status__c = 'Published',
    Start__c = System.now().addHours(-1), End__c = System.now().addHours(2), Venue__c = 'Memorial Hermann Memorial City (sample)', Capacity__c = 30,
    Summary__c = 'Monthly peer support group, in person and online.', Online_Join_Link__c = 'https://example.com/join/support-group',
    Waitlist_Enabled__c = true, Business_Unit__c = 'Sample', Seats_Taken__c = 3);
Assemvo_Event__c hold = new Assemvo_Event__c(Name = 'Healthy Heart Cooking Series', Type__c = 'Class', Format__c = 'In Person', Status__c = 'On Hold',
    Start__c = System.now().addDays(40), End__c = System.now().addDays(40).addHours(2), Venue__c = 'Memorial Hermann Sugar Land (sample)', Capacity__c = 16,
    Summary__c = 'Paused while the teaching kitchen is renovated.', Waitlist_Enabled__c = true, Business_Unit__c = 'Sample');
insert new List<Assemvo_Event__c>{ live, hold };
Assemvo_Ticket_Type__c t = new Assemvo_Ticket_Type__c(Event__c = live.Id, Name = 'Free', Audience__c = 'Patient', Price__c = 0, Sort_Order__c = 1);
insert new List<Assemvo_Ticket_Type__c>{ t, new Assemvo_Ticket_Type__c(Event__c = hold.Id, Name = 'Per class', Audience__c = 'Everyone', Price__c = 25, Sort_Order__c = 1) };
List<Assemvo_Registration__c> regs = new List<Assemvo_Registration__c>();
for (String n : new List<String>{ 'Olivia Reyes', 'Samir Patel', 'Hannah Lee' }) {
    String email = n.replace(' ', '.').toLowerCase() + '@example.com';
    regs.add(new Assemvo_Registration__c(Event__c = live.Id, Ticket_Type__c = t.Id, First_Name__c = n.substringBefore(' '), Last_Name__c = n.substringAfter(' '),
        Email__c = email, Status__c = 'Confirmed', Amount__c = 0, Unique_Key__c = live.Id + ':' + email, Confirmed_At__c = System.now().addDays(-3),
        Check_In_Code__c = AssemvoRegistrationService.newCheckInCode(), Attended__c = n != 'Hannah Lee', Attended_At__c = n != 'Hannah Lee' ? System.now().addMinutes(-50) : null));
}
insert regs;
System.debug(LoggingLevel.ERROR, 'completed now: ' + AssemvoLifecycleService.completeEnded());
