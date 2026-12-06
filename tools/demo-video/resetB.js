const O = require('./org'); const ev = require('./event.json');
O.apex(`List<Assemvo_Registration__c> rs = [SELECT Id FROM Assemvo_Registration__c WHERE Event__c = '${ev.id}'];
for (Assemvo_Registration__c r : rs) { r.Attended__c = false; r.Attended_At__c = null; r.No_Show_Email_Sent__c = false; }
update rs;
update new Assemvo_Event__c(Id = '${ev.id}', Status__c = 'Published', No_Shows_Processed__c = false);`);
console.log('reset');
