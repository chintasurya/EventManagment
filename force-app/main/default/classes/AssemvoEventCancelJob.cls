/** Cancels an event's confirmed registrations one per run: refund, then the cancellation email. */
public without sharing class AssemvoEventCancelJob implements Queueable, Database.AllowsCallouts {
    private Id eventId;
    private String reason;

    public AssemvoEventCancelJob(Id eventId, String reason) {
        this.eventId = eventId;
        this.reason = reason;
    }

    public void execute(QueueableContext ctx) {
        List<Assemvo_Registration__c> next = [
            SELECT Id FROM Assemvo_Registration__c WHERE Event__c = :eventId AND Status__c = 'Confirmed' ORDER BY CreatedDate LIMIT 1
        ];
        if (next.isEmpty()) {
            return;
        }
        AssemvoRegistrationService.cancelForEvent(next[0].Id, reason);
        Boolean more = [SELECT COUNT() FROM Assemvo_Registration__c WHERE Event__c = :eventId AND Status__c = 'Confirmed'] > 0;
        if (more && !Test.isRunningTest()) {
            System.enqueueJob(new AssemvoEventCancelJob(eventId, reason));
        }
    }
}
