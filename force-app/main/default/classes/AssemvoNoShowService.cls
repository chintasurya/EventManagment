/**
 * After an event: registrants who were confirmed but never checked in get a kind follow-up
 * ("we missed you, we'll tell you when the next one is on"). Runs daily and from Event 360.
 */
public without sharing class AssemvoNoShowService {
    public static Integer sendForEvent(Id eventId) {
        List<Assemvo_Registration__c> missed = [
            SELECT Id FROM Assemvo_Registration__c
            WHERE Event__c = :eventId AND Status__c = 'Confirmed' AND Attended__c = false AND No_Show_Email_Sent__c = false
            LIMIT 500
        ];
        for (Assemvo_Registration__c r : missed) {
            r.No_Show_Email_Sent__c = true;
        }
        update missed;
        update new Assemvo_Event__c(Id = eventId, No_Shows_Processed__c = true);
        if (!missed.isEmpty()) {
            AssemvoNotificationService.sendNoShow(new Map<Id, Assemvo_Registration__c>(missed).keySet(), null);
        }
        return missed.size();
    }

    /** Events that ended at least two hours ago and have not had follow-ups yet. */
    public static Integer processEndedEvents() {
        Datetime cutoff = System.now().addHours(-2);
        Integer total = 0;
        for (Assemvo_Event__c e : [
            SELECT Id FROM Assemvo_Event__c
            WHERE No_Shows_Processed__c = false AND End__c < :cutoff AND Status__c IN ('Published', 'Closed', 'Completed')
            ORDER BY End__c LIMIT 10
        ]) {
            total += sendForEvent(e.Id);
        }
        return total;
    }
}
