// Adds an in-person CPR class with a street address (Google Maps QR in emails) and sets
// Theme__c to Automatic on existing events. Re-runnable.
// sf apex run -f scripts/sample-data-themes.apex
String name = 'CPR and First Aid Hands-on Class';
List<Assemvo_Event__c> existing = [SELECT Id FROM Assemvo_Event__c WHERE Name = :name];
if (existing.isEmpty()) {
    Datetime s = Datetime.newInstanceGmt(Date.today().addDays(18), Time.newInstance(15, 0, 0, 0)); // 9:00 AM Central
    Assemvo_Event__c e = new Assemvo_Event__c(Name = name, Type__c = 'Class', Format__c = 'In Person', Status__c = 'Published',
        Start__c = s, End__c = s.addHours(3), Capacity__c = 24, Waitlist_Enabled__c = true, Business_Unit__c = 'Sample AI',
        Venue__c = 'Sample Health Learning Center, Texas Medical Center', Address__c = '6411 Fannin St, Houston, TX 77030',
        Summary__c = 'Learn hands-only CPR, how to use an AED and basic first aid in a friendly, hands-on class.',
        Description__c = '<p>What you will practice:</p><ul><li>Hands-only CPR on adult, child and infant manikins</li><li>Using an AED step by step</li><li>First aid for choking, bleeding and burns</li></ul><p>No experience needed. Wear comfortable clothes.</p>');
    insert e;
    insert new List<Assemvo_Ticket_Type__c>{
        new Assemvo_Ticket_Type__c(Name = 'Community (free)', Event__c = e.Id, Price__c = 0, Active__c = true, Sort_Order__c = 1, Audience__c = 'Everyone'),
        new Assemvo_Ticket_Type__c(Name = 'Certification card', Event__c = e.Id, Price__c = 35, Active__c = true, Sort_Order__c = 2, Audience__c = 'Everyone')
    };
}
List<Assemvo_Event__c> blank = [SELECT Id FROM Assemvo_Event__c WHERE Theme__c = null];
for (Assemvo_Event__c b : blank) {
    b.Theme__c = 'Automatic';
}
update blank;
System.debug('Theme sample data ready');
