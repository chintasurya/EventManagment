// Demo data for AI Studio: conferences, classes and events with real demand signals
// (sold out with waitlists, full sessions, fast sellers, low fill, past attendance history).
// Dates are relative to today, so the signals stay realistic whenever this runs.
// Safe to re-run: removes earlier 'Sample AI' records first. All names and emails are fictional.
// Run: sf apex run --file scripts/sample-data-ai.apex
delete [SELECT Id FROM Assemvo_Registration__c WHERE Event__r.Business_Unit__c = 'Sample AI'];
delete [SELECT Id FROM Assemvo_Waitlist_Entry__c WHERE Event__r.Business_Unit__c = 'Sample AI'];
delete [SELECT Id FROM Assemvo_Event__c WHERE Business_Unit__c = 'Sample AI'];
delete [SELECT Id FROM Assemvo_Speaker__c WHERE Organization__c = 'Sample Health AI'];

// Local time in Houston (UTC-6 in winter) on today + days.
Datetime d(Integer days, Integer h, Integer mi) {
    return Datetime.newInstanceGmt(Date.today().addDays(days), Time.newInstance(h, mi, 0, 0)).addHours(6);
}
Assemvo_Event__c ev(String name, String type, String format, Integer days, Integer h, Integer hours, Integer cap, String venue, String summary) {
    Datetime s = d(days, h, 0);
    return new Assemvo_Event__c(Name = name, Type__c = type, Format__c = format, Status__c = days < -1 ? 'Completed' : 'Published',
        Start__c = s, End__c = s.addHours(hours), Capacity__c = cap, Venue__c = venue, Summary__c = summary,
        Waitlist_Enabled__c = true, Business_Unit__c = 'Sample AI', No_Shows_Processed__c = days < 0,
        Online_Join_Link__c = format == 'In Person' ? null : 'https://example.com/join/' + name.toLowerCase().replaceAll('[^a-z0-9]+', '-').left(40));
}

// ---------- events ----------
Assemvo_Event__c aiSummit = ev('AI in Clinical Practice Summit 2027', 'Conference', 'Hybrid', 34, 8, 33, 120, 'Sample Health Conference Center, Hall A',
    'Two days on where AI helps at the bedside today: documentation, imaging, predicting risk, and keeping patient trust.');
Assemvo_Event__c oncology = ev('Gulf Coast Oncology Nursing Symposium', 'Conference', 'In Person', 68, 8, 9, 200, 'Sample Health Conference Center',
    'Oncology nurses share practice updates on immunotherapy, symptom management and survivorship care.');
Assemvo_Event__c leaders = ev('Nursing Leadership Forum 2027', 'Conference', 'Hybrid', 45, 8, 8, 150, 'Sample Health Learning Center',
    'For charge nurses and nurse managers: staffing, coaching, wellbeing and leading change.');
Assemvo_Event__c asthma = ev('Pediatric Asthma Family Class', 'Class', 'In Person', 9, 18, 2, 30, 'Sample Health Children\'s Clinic',
    'Parents and kids learn triggers, inhaler technique and an asthma action plan.');
Assemvo_Event__c cooking = ev('Heart Healthy Cooking Demo', 'Class', 'In Person', 18, 17, 2, 24, 'Sample Health Teaching Kitchen',
    'A chef and a dietitian cook three heart-healthy dishes. Tasting included.');
Assemvo_Event__c mindful = ev('Mindfulness for Caregivers', 'Class', 'Online', 6, 18, 1, 80, 'Online',
    'Short, practical mindfulness practices for people caring for a loved one.');
Assemvo_Event__c blood = ev('Community Blood Drive', 'Event', 'In Person', 40, 8, 6, 120, 'Sample Health Main Lobby',
    'Book a donation slot. One donation can help up to three patients.');
Assemvo_Event__c genai = ev('Generative AI Literacy for Staff', 'Class', 'Online', 12, 12, 1, 200, 'Online',
    'A lunch-and-learn on using generative AI tools safely at work: what to share, what not to, and how to check the output.');
Assemvo_Event__c baby = ev('Breastfeeding Basics for New Families', 'Class', 'In Person', 25, 18, 2, 20, 'Sample Health Women\'s Center',
    'Lactation consultants cover positioning, supply and returning to work. Partners welcome.');
// Past events (history the AI learns from)
Assemvo_Event__c survivor = ev('Cancer Survivorship Conference 2026', 'Conference', 'Hybrid', -45, 8, 8, 150, 'Sample Health Conference Center',
    'Survivors, families and oncology teams on life after cancer treatment.');
Assemvo_Event__c mammo = ev('Pink October: Breast Health and Mammogram Day', 'Event', 'In Person', -50, 9, 6, 100, 'Sample Health Breast Center',
    'Same-day screening mammograms and a breast surgeon talk.');
Assemvo_Event__c diabetes = ev('Diabetes Prevention Workshop', 'Class', 'Hybrid', -20, 10, 3, 40, 'Sample Health Learning Center',
    'Know your risk, eat well and move more with a diabetes educator.');
Assemvo_Event__c asthmaPast = ev('Pediatric Asthma Basics', 'Class', 'In Person', -60, 18, 2, 30, 'Sample Health Children\'s Clinic',
    'Triggers, inhalers and action plans for families of children with asthma.');
Assemvo_Event__c mhfa = ev('Mental Health First Aid', 'Class', 'In Person', -30, 9, 7, 40, 'Sample Health Learning Center',
    'Learn to recognise and respond to signs of mental health and substance use challenges.');
Assemvo_Event__c aiWebinar = ev('AI for Healthcare Leaders Webinar', 'Event', 'Online', -15, 12, 1, 300, 'Online',
    'How health systems are adopting AI responsibly: governance, quick wins and pitfalls.');
Assemvo_Event__c stroke = ev('Know the Signs: Stroke Awareness Talk', 'Class', 'Online', -36, 12, 1, 60, 'Online',
    'BE FAST: recognise a stroke and act quickly.');
List<Assemvo_Event__c> events = new List<Assemvo_Event__c>{ aiSummit, oncology, leaders, asthma, cooking, mindful, blood, genai, baby,
    survivor, mammo, diabetes, asthmaPast, mhfa, aiWebinar, stroke };
insert events;

// ---------- tickets ----------
Map<Id, List<Assemvo_Ticket_Type__c>> ticketsByEvent = new Map<Id, List<Assemvo_Ticket_Type__c>>();
List<Assemvo_Ticket_Type__c> tickets = new List<Assemvo_Ticket_Type__c>();
void t(List<Assemvo_Ticket_Type__c> acc, Assemvo_Event__c e, String name, Decimal price, String audience, Integer sortNo) {
    acc.add(new Assemvo_Ticket_Type__c(Event__c = e.Id, Name = name, Price__c = price, Audience__c = audience, Active__c = true, Sort_Order__c = sortNo));
}
t(tickets, aiSummit, 'Provider (2 days)', 249, 'Provider', 1);
t(tickets, aiSummit, 'Nurse and allied health (2 days)', 149, 'Nurse and Allied Health', 2);
t(tickets, aiSummit, 'Student', 0, 'Everyone', 3);
t(tickets, oncology, 'Nurse', 149, 'Nurse and Allied Health', 1);
t(tickets, oncology, 'Student nurse', 49, 'Nurse and Allied Health', 2);
t(tickets, leaders, 'Leader', 99, 'Nurse and Allied Health', 1);
t(tickets, survivor, 'Survivor or caregiver', 0, 'Caregiver', 1);
t(tickets, survivor, 'Clinician', 99, 'Provider', 2);
t(tickets, cooking, 'Standard', 15, 'Community', 1);
for (Assemvo_Event__c e : new List<Assemvo_Event__c>{ asthma, mindful, blood, genai, baby, mammo, diabetes, asthmaPast, mhfa, aiWebinar, stroke }) {
    t(tickets, e, 'Free registration', 0, 'Everyone', 1);
}
insert tickets;
for (Assemvo_Ticket_Type__c tt : tickets) {
    if (!ticketsByEvent.containsKey(tt.Event__c)) ticketsByEvent.put(tt.Event__c, new List<Assemvo_Ticket_Type__c>());
    ticketsByEvent.get(tt.Event__c).add(tt);
}

// ---------- AI summit agenda ----------
Assemvo_Track__c clinical = new Assemvo_Track__c(Event__c = aiSummit.Id, Name = 'Clinical AI', Color__c = '#b0004f');
Assemvo_Track__c ops = new Assemvo_Track__c(Event__c = aiSummit.Id, Name = 'Operations', Color__c = '#0b5c80');
Assemvo_Track__c ethics = new Assemvo_Track__c(Event__c = aiSummit.Id, Name = 'Ethics and trust', Color__c = '#45289f');
insert new List<Assemvo_Track__c>{ clinical, ops, ethics };
List<Assemvo_Speaker__c> speakers = new List<Assemvo_Speaker__c>{
    new Assemvo_Speaker__c(Name = 'Dr. N. Rao', Title__c = 'Chief Medical Information Officer', Organization__c = 'Sample Health AI'),
    new Assemvo_Speaker__c(Name = 'K. Alvarez, RN', Title__c = 'Nursing Informatics Lead', Organization__c = 'Sample Health AI'),
    new Assemvo_Speaker__c(Name = 'Dr. S. Kim', Title__c = 'Radiologist', Organization__c = 'Sample Health AI'),
    new Assemvo_Speaker__c(Name = 'T. Brooks', Title__c = 'Director of Data Science', Organization__c = 'Sample Health AI'),
    new Assemvo_Speaker__c(Name = 'Dr. L. Mensah', Title__c = 'Clinical Ethicist', Organization__c = 'Sample Health AI')
};
insert speakers;
List<Assemvo_Session__c> sessions = new List<Assemvo_Session__c>{
    new Assemvo_Session__c(Event__c = aiSummit.Id, Name = 'Keynote: where AI helps at the bedside today', Track__c = clinical.Id, Room__c = 'Hall A', Start__c = d(34, 9, 0), End__c = d(34, 10, 0), Capacity__c = 120, Seats_Taken__c = 104, CME_Credits__c = 1),
    new Assemvo_Session__c(Event__c = aiSummit.Id, Name = 'Generative AI for clinical documentation', Track__c = clinical.Id, Room__c = 'Room 201', Start__c = d(34, 10, 30), End__c = d(34, 11, 30), Capacity__c = 40, Seats_Taken__c = 40, CME_Credits__c = 1),
    new Assemvo_Session__c(Event__c = aiSummit.Id, Name = 'AI-assisted imaging: what is real today', Track__c = clinical.Id, Room__c = 'Room 202', Start__c = d(34, 10, 30), End__c = d(34, 11, 30), Capacity__c = 60, Seats_Taken__c = 44, CME_Credits__c = 1),
    new Assemvo_Session__c(Event__c = aiSummit.Id, Name = 'Predicting no-shows and readmissions', Track__c = ops.Id, Room__c = 'Room 203', Start__c = d(34, 13, 0), End__c = d(34, 14, 0), Capacity__c = 50, Seats_Taken__c = 37),
    new Assemvo_Session__c(Event__c = aiSummit.Id, Name = 'Ethics, bias and patient trust', Track__c = ethics.Id, Room__c = 'Hall A', Start__c = d(35, 9, 0), End__c = d(35, 10, 0), Capacity__c = 120, Seats_Taken__c = 71),
    new Assemvo_Session__c(Event__c = aiSummit.Id, Name = 'Hands-on: prompt writing for clinicians', Track__c = ops.Id, Room__c = 'Lab 1', Start__c = d(35, 10, 30), End__c = d(35, 12, 0), Capacity__c = 30, Seats_Taken__c = 30)
};
insert sessions;
insert new List<Assemvo_Session_Speaker__c>{
    new Assemvo_Session_Speaker__c(Session__c = sessions[0].Id, Speaker__c = speakers[0].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = sessions[1].Id, Speaker__c = speakers[1].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = sessions[2].Id, Speaker__c = speakers[2].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = sessions[3].Id, Speaker__c = speakers[3].Id, Role__c = 'Speaker'),
    new Assemvo_Session_Speaker__c(Session__c = sessions[4].Id, Speaker__c = speakers[4].Id, Role__c = 'Moderator'),
    new Assemvo_Session_Speaker__c(Session__c = sessions[5].Id, Speaker__c = speakers[1].Id, Role__c = 'Speaker')
};

// ---------- people ----------
List<String> firsts = new List<String>{ 'Ana', 'Ben', 'Chloe', 'David', 'Elena', 'Farah', 'Grace', 'Hiro', 'Imani', 'Jamal', 'Kara', 'Luis', 'Maya', 'Noah', 'Olivia',
    'Priya', 'Quinn', 'Rosa', 'Sam', 'Tara', 'Umar', 'Vera', 'Wes', 'Ximena', 'Yusuf', 'Zoe' };
List<String> lasts = new List<String>{ 'Rivera', 'Nguyen', 'Patel', 'Okafor', 'Garcia', 'Smith', 'Kim', 'Haddad', 'Johnson', 'Lopez', 'Chen', 'Brown',
    'Martinez', 'Davis', 'Singh', 'Wilson', 'Ali', 'Moore', 'Taylor', 'Thomas', 'Clark', 'Lewis', 'Walker', 'Young', 'Hall', 'Allen', 'King', 'Wright', 'Scott', 'Green' };
Integer personCount = firsts.size() * lasts.size();

// registered = confirmed bookings; attended = for past events; recent = how many booked in the last 7 days;
// offset = which people (so audiences overlap realistically between similar events)
Integer seq = 0;
List<Assemvo_Registration__c> regs = new List<Assemvo_Registration__c>();
void book(List<Assemvo_Registration__c> out, Assemvo_Event__c e, Map<Id, List<Assemvo_Ticket_Type__c>> tix, Integer registered, Integer attendedCount,
        Integer recentCount, Integer offset, List<String> fs, List<String> ls) {
    Integer people = fs.size() * ls.size();
    List<Assemvo_Ticket_Type__c> options = tix.get(e.Id);
    Boolean past = e.Start__c < System.now();
    for (Integer i = 0; i < registered; i++) {
        Integer p = Math.mod(offset + i * 7, people);
        String first = fs[Math.mod(p, fs.size())];
        String last = ls[p / fs.size()];
        String email = (first + '.' + last + '.' + p).toLowerCase() + '@example.com';
        Assemvo_Ticket_Type__c tt = options[Math.mod(i, options.size())];
        // Spread booking dates: the most recent ones inside the last 7 days, the rest over the 8 to 40 days before.
        Datetime booked = i < recentCount ? System.now().addHours(-1 - Math.mod(i * 13, 160))
            : (past ? e.Start__c.addDays(-2 - Math.mod(i * 5, 38)) : System.now().addDays(-8 - Math.mod(i * 3, 32)));
        Boolean came = past && i < attendedCount;
        String code = 'Q0' + String.valueOf(100000000 + out.size() + e.Name.length() * 1000000).right(8);
        out.add(new Assemvo_Registration__c(Event__c = e.Id, Ticket_Type__c = tt.Id, First_Name__c = first, Last_Name__c = last, Email__c = email,
            Attendee_Type__c = tt.Audience__c == 'Provider' ? 'Provider' : 'Community', Status__c = 'Confirmed', Amount__c = tt.Price__c,
            Unique_Key__c = e.Id + ':' + email, Confirmed_At__c = booked, Check_In_Code__c = code,
            Attended__c = came, Attended_At__c = came ? e.Start__c.addMinutes(Math.mod(i, 20)) : null, No_Show_Email_Sent__c = past && !came));
    }
}
book(regs, aiSummit, ticketsByEvent, 120, 0, 21, 3, firsts, lasts);
book(regs, oncology, ticketsByEvent, 58, 0, 6, 101, firsts, lasts);
book(regs, leaders, ticketsByEvent, 96, 0, 38, 211, firsts, lasts);
book(regs, asthma, ticketsByEvent, 6, 0, 1, 330, firsts, lasts);
book(regs, cooking, ticketsByEvent, 24, 0, 9, 401, firsts, lasts);
book(regs, mindful, ticketsByEvent, 41, 0, 10, 452, firsts, lasts);
book(regs, blood, ticketsByEvent, 35, 0, 5, 520, firsts, lasts);
book(regs, genai, ticketsByEvent, 187, 0, 17, 9, firsts, lasts);
book(regs, baby, ticketsByEvent, 12, 0, 2, 600, firsts, lasts);
book(regs, survivor, ticketsByEvent, 150, 112, 0, 640, firsts, lasts);
book(regs, mammo, ticketsByEvent, 100, 81, 0, 646, firsts, lasts);
book(regs, diabetes, ticketsByEvent, 38, 30, 0, 700, firsts, lasts);
book(regs, asthmaPast, ticketsByEvent, 22, 15, 0, 337, firsts, lasts);
book(regs, mhfa, ticketsByEvent, 40, 26, 0, 455, firsts, lasts);
book(regs, aiWebinar, ticketsByEvent, 288, 201, 0, 5, firsts, lasts);
book(regs, stroke, ticketsByEvent, 31, 22, 0, 720, firsts, lasts);
insert regs;

Map<Id, Integer> taken = new Map<Id, Integer>();
List<Assemvo_Payment__c> payments = new List<Assemvo_Payment__c>();
for (Assemvo_Registration__c r : regs) {
    taken.put(r.Event__c, (taken.containsKey(r.Event__c) ? taken.get(r.Event__c) : 0) + 1);
    if (r.Amount__c > 0) {
        String ref = 'SAMPLE-AI-' + r.Check_In_Code__c;
        payments.add(new Assemvo_Payment__c(Registration__c = r.Id, Gateway__c = 'Test_Gateway', Gateway_Reference__c = ref, Idempotency_Key__c = ref,
            Amount__c = r.Amount__c, Status__c = 'Succeeded', Last4__c = '4242', Token__c = 'tok_' + ref.toLowerCase()));
    }
}
insert payments;
for (Assemvo_Event__c e : events) {
    e.Seats_Taken__c = taken.containsKey(e.Id) ? taken.get(e.Id) : 0;
}
update events;

// ---------- waitlists ----------
List<Assemvo_Waitlist_Entry__c> waitlist = new List<Assemvo_Waitlist_Entry__c>();
void wait(List<Assemvo_Waitlist_Entry__c> out, Assemvo_Event__c e, Assemvo_Session__c s, Integer count, Integer offset, List<String> fs, List<String> ls) {
    Integer people = fs.size() * ls.size();
    for (Integer i = 0; i < count; i++) {
        Integer p = Math.mod(offset + i * 11, people);
        String first = fs[Math.mod(p, fs.size())];
        String last = ls[p / fs.size()];
        String email = ('wl.' + first + '.' + last + '.' + p).toLowerCase() + '@example.com';
        out.add(new Assemvo_Waitlist_Entry__c(Event__c = e.Id, Session__c = s == null ? null : s.Id, First_Name__c = first, Last_Name__c = last,
            Email__c = email, Status__c = 'Waiting', Unique_Key__c = e.Id + ':' + (s == null ? 'event' : String.valueOf(s.Id)) + ':' + email));
    }
}
wait(waitlist, aiSummit, null, 26, 13, firsts, lasts);
wait(waitlist, aiSummit, sessions[1], 12, 77, firsts, lasts);
wait(waitlist, aiSummit, sessions[5], 8, 150, firsts, lasts);
wait(waitlist, cooking, null, 11, 260, firsts, lasts);
wait(waitlist, survivor, null, 30, 300, firsts, lasts);
wait(waitlist, mammo, null, 18, 360, firsts, lasts);
wait(waitlist, mhfa, null, 9, 420, firsts, lasts);
wait(waitlist, aiWebinar, null, 40, 480, firsts, lasts);
insert waitlist;

System.debug('Sample AI data: ' + events.size() + ' events, ' + regs.size() + ' registrations, ' + waitlist.size() + ' waitlist entries, ' + payments.size() + ' payments.');
