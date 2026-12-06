const O = require('./org'); const ev = require('./event.json');
const logs = O.apex(`Assemvo_Ticket_Type__c t = [SELECT Id FROM Assemvo_Ticket_Type__c WHERE Event__c = '${ev.id}' AND Price__c = 0 LIMIT 1];
List<List<String>> people = new List<List<String>>{ new List<String>{'James','Carter','james.carter@example.com','Caregiver'}, new List<String>{'Priya','Shah','priya.shah@example.com','Community'}, new List<String>{'Michael','Nguyen','michael.nguyen@example.com','Patient'} };
for (List<String> pp : people) {
  AssemvoRegistrationService.RegisterRequest r = new AssemvoRegistrationService.RegisterRequest();
  r.eventId = '${ev.id}'; r.ticketTypeId = t.Id; r.sessionIds = new List<String>(); r.firstName = pp[0]; r.lastName = pp[1]; r.email = pp[2]; r.attendeeType = pp[3];
  r.returnUrl = 'https://orgfarm-0054ddc238-dev-ed.develop.my.site.com/events/';
  System.debug('REG:' + AssemvoRegistrationService.register(r).registrationNumber);
}`);
console.log((logs.match(/\|DEBUG\|REG:\S+/g) || []).join(' '));
