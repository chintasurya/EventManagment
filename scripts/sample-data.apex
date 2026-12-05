// Loads demo data for Assemvo. Safe to re-run: removes earlier sample events first.
delete [SELECT Id FROM Assemvo_Registration__c WHERE Event__r.Business_Unit__c = 'Sample'];
delete [SELECT Id FROM Assemvo_Waitlist_Entry__c WHERE Event__r.Business_Unit__c = 'Sample'];
delete [SELECT Id FROM Assemvo_Event__c WHERE Business_Unit__c = 'Sample'];
delete [SELECT Id FROM Assemvo_Speaker__c WHERE Organization__c = 'Sample Health'];

// Times are Houston (Central Standard Time, UTC-6) for the sample dates.
Datetime d(Integer y, Integer mo, Integer dd, Integer h, Integer mi) { return Datetime.newInstanceGmt(y, mo, dd, h, mi, 0).addHours(6); }

Assemvo_Event__c conf = new Assemvo_Event__c(Name = 'Heart and Vascular Symposium 2027', Type__c = 'Conference', Format__c = 'Hybrid', Status__c = 'Published',
    Start__c = d(2027, 3, 12, 8, 0), End__c = d(2027, 3, 13, 17, 0), Venue__c = 'Texas Medical Center, Hall A and B', Capacity__c = 450,
    Summary__c = 'Two days of cardiology and nursing sessions for providers, nurses and the community. CME credits available [sample].',
    Description__c = '<p>Join clinicians and the community for two days of talks, case reviews and workshops. Attend in person or online from anywhere.</p>',
    Online_Join_Link__c = 'https://example.com/join/heart-symposium', Waitlist_Enabled__c = true, Business_Unit__c = 'Sample');
Assemvo_Event__c birth = new Assemvo_Event__c(Name = 'Childbirth Preparation', Type__c = 'Class', Format__c = 'In Person', Status__c = 'Published',
    Start__c = d(2027, 1, 16, 9, 0), End__c = d(2027, 1, 16, 12, 0), Venue__c = 'Memorial Hermann Katy (sample)', Capacity__c = 12,
    Summary__c = 'Prepare for labor and delivery with an experienced nurse educator. Price is per couple.', Waitlist_Enabled__c = true, Business_Unit__c = 'Sample');
Assemvo_Event__c cpr = new Assemvo_Event__c(Name = 'CPR and AED for Family and Friends', Type__c = 'Class', Format__c = 'Online', Status__c = 'Published',
    Start__c = d(2027, 1, 19, 18, 30), End__c = d(2027, 1, 19, 20, 0), Venue__c = 'Online', Capacity__c = 20,
    Summary__c = 'Learn hands-only CPR and how to use an AED. Live online class.', Online_Join_Link__c = 'https://example.com/join/cpr-class',
    Waitlist_Enabled__c = true, Business_Unit__c = 'Sample');
Assemvo_Event__c tour = new Assemvo_Event__c(Name = 'Maternity Center Tour', Type__c = 'Event', Format__c = 'In Person', Status__c = 'Published',
    Start__c = d(2027, 1, 24, 14, 0), End__c = d(2027, 1, 24, 15, 0), Venue__c = 'Memorial Hermann The Woodlands (sample)', Capacity__c = 20, Seats_Taken__c = 20,
    Summary__c = 'Tour the labor and delivery and mother-baby units.', Waitlist_Enabled__c = true, Business_Unit__c = 'Sample');
Assemvo_Event__c screening = new Assemvo_Event__c(Name = 'Heart Health Screening Day', Type__c = 'Event', Format__c = 'In Person', Status__c = 'Published',
    Start__c = d(2027, 2, 6, 8, 0), End__c = d(2027, 2, 6, 13, 0), Venue__c = 'Memorial Hermann Sugar Land (sample)', Capacity__c = 60,
    Summary__c = 'Free blood pressure, cholesterol and glucose checks.', Waitlist_Enabled__c = true, Business_Unit__c = 'Sample');
Assemvo_Event__c draft = new Assemvo_Event__c(Name = 'Oncology Nursing Summit 2027 (draft)', Type__c = 'Conference', Format__c = 'In Person', Status__c = 'Draft',
    Start__c = d(2027, 9, 9, 8, 0), End__c = d(2027, 9, 10, 17, 0), Venue__c = 'Texas Medical Center', Capacity__c = 300, Business_Unit__c = 'Sample');
insert new List<Assemvo_Event__c>{ conf, birth, cpr, tour, screening, draft };

insert new List<Assemvo_Ticket_Type__c>{
    new Assemvo_Ticket_Type__c(Event__c = conf.Id, Name = 'Provider (2 days)', Audience__c = 'Provider', Price__c = 295, Sort_Order__c = 1),
    new Assemvo_Ticket_Type__c(Event__c = conf.Id, Name = 'Nurse and allied health (2 days)', Audience__c = 'Nurse and Allied Health', Price__c = 195, Sort_Order__c = 2),
    new Assemvo_Ticket_Type__c(Event__c = conf.Id, Name = 'Caregiver and community', Audience__c = 'Community', Price__c = 50, Sort_Order__c = 3),
    new Assemvo_Ticket_Type__c(Event__c = birth.Id, Name = 'Couple', Audience__c = 'Patient', Price__c = 80, Sort_Order__c = 1),
    new Assemvo_Ticket_Type__c(Event__c = cpr.Id, Name = 'Standard', Audience__c = 'Everyone', Price__c = 35, Sort_Order__c = 1),
    new Assemvo_Ticket_Type__c(Event__c = tour.Id, Name = 'Free tour', Audience__c = 'Patient', Price__c = 0, Sort_Order__c = 1),
    new Assemvo_Ticket_Type__c(Event__c = screening.Id, Name = 'Free entry', Audience__c = 'Community', Price__c = 0, Sort_Order__c = 1),
    new Assemvo_Ticket_Type__c(Event__c = draft.Id, Name = 'Nurse', Audience__c = 'Nurse and Allied Health', Price__c = 150, Sort_Order__c = 1)
};

Assemvo_Track__c cardio = new Assemvo_Track__c(Event__c = conf.Id, Name = 'Cardiology', Color__c = '#b0004f');
Assemvo_Track__c nursing = new Assemvo_Track__c(Event__c = conf.Id, Name = 'Nursing', Color__c = '#0b5c80');
Assemvo_Track__c community = new Assemvo_Track__c(Event__c = conf.Id, Name = 'Community', Color__c = '#1d6b3a');
insert new List<Assemvo_Track__c>{ cardio, nursing, community };

List<Assemvo_Speaker__c> sp = new List<Assemvo_Speaker__c>{
    new Assemvo_Speaker__c(Name = 'Dr. A. Patel', Title__c = 'Cardiologist', Organization__c = 'Sample Health'),
    new Assemvo_Speaker__c(Name = 'R. Chen, RN', Title__c = 'Cardiac ICU Nurse Lead', Organization__c = 'Sample Health'),
    new Assemvo_Speaker__c(Name = 'Dr. M. Lopez', Title__c = 'Structural Heart Specialist', Organization__c = 'Sample Health'),
    new Assemvo_Speaker__c(Name = 'J. Okafor', Title__c = 'Cardiac Rehab Coordinator', Organization__c = 'Sample Health')
};
insert sp;

List<Assemvo_Session__c> ss = new List<Assemvo_Session__c>{
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Advances in heart failure care', Track__c = cardio.Id, Room__c = 'Hall A', Start__c = d(2027,3,12,9,0), End__c = d(2027,3,12,10,15), Capacity__c = 200, CME_Credits__c = 1.25, Abstract__c = 'New therapies and how they change everyday practice.'),
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Nursing in the cardiac ICU', Track__c = nursing.Id, Room__c = 'Room 204', Start__c = d(2027,3,12,9,0), End__c = d(2027,3,12,10,15), Capacity__c = 80),
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Structural heart: case reviews', Track__c = cardio.Id, Room__c = 'Hall B', Start__c = d(2027,3,12,10,30), End__c = d(2027,3,12,11,45), Capacity__c = 120, CME_Credits__c = 1.25),
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Living well after a heart attack', Track__c = community.Id, Room__c = 'Room 110', Start__c = d(2027,3,12,10,30), End__c = d(2027,3,12,11,45), Capacity__c = 60, Seats_Taken__c = 60),
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Imaging in valve disease', Track__c = cardio.Id, Room__c = 'Hall A', Start__c = d(2027,3,13,9,0), End__c = d(2027,3,13,10,15), Capacity__c = 200, CME_Credits__c = 1.0),
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Cardiac rehab essentials', Track__c = nursing.Id, Room__c = 'Room 204', Start__c = d(2027,3,13,9,0), End__c = d(2027,3,13,10,15), Capacity__c = 80),
    new Assemvo_Session__c(Event__c = conf.Id, Name = 'Heart-healthy cooking demo', Track__c = community.Id, Room__c = 'Room 110', Start__c = d(2027,3,13,10,30), End__c = d(2027,3,13,11,30), Capacity__c = 40)
};
insert ss;
insert new List<Assemvo_Session_Speaker__c>{
    new Assemvo_Session_Speaker__c(Session__c = ss[0].Id, Speaker__c = sp[0].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = ss[1].Id, Speaker__c = sp[1].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = ss[2].Id, Speaker__c = sp[2].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = ss[4].Id, Speaker__c = sp[0].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = ss[5].Id, Speaker__c = sp[3].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = ss[6].Id, Speaker__c = sp[3].Id, Role__c = 'Panelist')
};
System.debug(LoggingLevel.ERROR, 'Sample data loaded');

// A class that already happened, with attendance recorded, so Event 360 shows attended and no-shows.
Assemvo_Event__c past = new Assemvo_Event__c(Name = 'Diabetes Self-Management Class', Type__c = 'Class', Format__c = 'In Person', Status__c = 'Published',
    Start__c = System.now().addDays(-2), End__c = System.now().addDays(-2).addHours(2), Venue__c = 'Memorial Hermann Memorial City (sample)', Capacity__c = 15,
    Summary__c = 'Practical tips for managing blood sugar day to day.', Waitlist_Enabled__c = true, Business_Unit__c = 'Sample', Seats_Taken__c = 6);
insert past;
Assemvo_Ticket_Type__c pastTicket = new Assemvo_Ticket_Type__c(Event__c = past.Id, Name = 'Free', Audience__c = 'Patient', Price__c = 0, Sort_Order__c = 1);
insert pastTicket;
List<String> names = new List<String>{ 'Maria Gonzalez', 'James Carter', 'Linh Tran', 'Ahmed Khan', 'Grace Okoye', 'Daniel Brooks' };
List<Assemvo_Registration__c> pastRegs = new List<Assemvo_Registration__c>();
for (Integer i = 0; i < names.size(); i++) {
    String first = names[i].substringBefore(' ');
    String last = names[i].substringAfter(' ');
    String email = (first + '.' + last).toLowerCase() + '@example.com';
    pastRegs.add(new Assemvo_Registration__c(Event__c = past.Id, Ticket_Type__c = pastTicket.Id, First_Name__c = first, Last_Name__c = last,
        Email__c = email, Attendee_Type__c = 'Patient', Status__c = 'Confirmed', Amount__c = 0, Unique_Key__c = past.Id + ':' + email,
        Confirmed_At__c = System.now().addDays(-9), Check_In_Code__c = AssemvoRegistrationService.newCheckInCode(),
        Attended__c = i < 4, Attended_At__c = i < 4 ? past.Start__c.addMinutes(5 + i) : null));
}
insert pastRegs;
System.debug(LoggingLevel.ERROR, 'Past class loaded');
