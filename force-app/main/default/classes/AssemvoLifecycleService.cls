/**
 * Event lifecycle for staff: automatic completion when the schedule ends, reschedule (moving
 * sessions and emailing registrants), hold and resume, and cancellation with refunds.
 */
public without sharing class AssemvoLifecycleService {
    public class LifecycleException extends Exception {}

    /** Marks published or on-hold events whose end time has passed as Completed. */
    public static Integer completeEnded() {
        Datetime now = System.now();
        List<Assemvo_Event__c> ended = [
            SELECT Id FROM Assemvo_Event__c WHERE Status__c IN ('Published', 'On Hold') AND End__c < :now LIMIT 200
        ];
        for (Assemvo_Event__c e : ended) {
            e.Status__c = 'Completed';
        }
        update ended;
        return ended.size();
    }

    /** Lifecycle phase shown in Event 360 (colors and filters). */
    public static String phase(Assemvo_Event__c e, Datetime now) {
        if (e.Status__c == 'Cancelled') {
            return 'Cancelled';
        }
        if (e.Status__c == 'On Hold') {
            return 'On hold';
        }
        if (e.Status__c == 'Draft') {
            return 'Draft';
        }
        if (e.Status__c == 'Completed' || e.Status__c == 'Closed' || (e.End__c != null && e.End__c < now)) {
            return 'Completed';
        }
        if (e.Start__c != null && e.Start__c <= now && (e.End__c == null || e.End__c >= now)) {
            return 'In progress';
        }
        return 'Upcoming';
    }

    public static void reschedule(Id eventId, Datetime newStart, Datetime newEnd, Boolean moveSessions, Boolean notify) {
        if (newStart == null || newEnd == null || newEnd <= newStart) {
            throw new LifecycleException('Choose a new start and an end that is after it.');
        }
        Assemvo_Event__c ev = [SELECT Id, Start__c, End__c, Status__c FROM Assemvo_Event__c WHERE Id = :eventId FOR UPDATE];
        if (ev.Status__c == 'Cancelled') {
            throw new LifecycleException('A cancelled event cannot be rescheduled.');
        }
        Datetime oldStart = ev.Start__c;
        if (moveSessions && oldStart != null) {
            Long shiftSeconds = (newStart.getTime() - oldStart.getTime()) / 1000;
            List<Assemvo_Session__c> sessions = [SELECT Id, Start__c, End__c FROM Assemvo_Session__c WHERE Event__c = :eventId];
            for (Assemvo_Session__c s : sessions) {
                if (s.Start__c != null) {
                    s.Start__c = s.Start__c.addSeconds((Integer) shiftSeconds);
                }
                if (s.End__c != null) {
                    s.End__c = s.End__c.addSeconds((Integer) shiftSeconds);
                }
            }
            update sessions;
        }
        ev.Start__c = newStart;
        ev.End__c = newEnd;
        if (ev.Status__c == 'Completed' && newEnd > System.now()) {
            ev.Status__c = 'Published';
        }
        update ev;
        if (notify) {
            Set<Id> regIds = new Map<Id, Assemvo_Registration__c>([
                SELECT Id FROM Assemvo_Registration__c WHERE Event__c = :eventId AND Status__c = 'Confirmed'
            ]).keySet();
            AssemvoNotificationService.sendRescheduled(regIds, oldStart);
        }
    }

    /**
     * Cancels the event. Waitlist entries expire. When refundAndNotify is set, a queueable job
     * cancels each confirmed registration (refund through the gateway, then an email), one per
     * run so gateway callouts never follow other work in the same transaction.
     */
    public static void cancelEvent(Id eventId, String reason, Boolean refundAndNotify) {
        Assemvo_Event__c ev = [SELECT Id, Status__c FROM Assemvo_Event__c WHERE Id = :eventId FOR UPDATE];
        ev.Status__c = 'Cancelled';
        ev.Cancellation_Reason__c = reason == null ? null : reason.left(1000);
        update ev;
        List<Assemvo_Waitlist_Entry__c> waiting = [SELECT Id FROM Assemvo_Waitlist_Entry__c WHERE Event__c = :eventId AND Status__c IN ('Waiting', 'Invited')];
        for (Assemvo_Waitlist_Entry__c w : waiting) {
            w.Status__c = 'Expired';
        }
        update waiting;
        if (refundAndNotify) {
            System.enqueueJob(new AssemvoEventCancelJob(eventId, reason));
        }
    }

    public static void setStatus(Id eventId, String status) {
        if (!new Set<String>{ 'Draft', 'Published', 'On Hold', 'Completed' }.contains(status)) {
            throw new LifecycleException('Unknown status: ' + status);
        }
        Assemvo_Event__c ev = [SELECT Id, Status__c FROM Assemvo_Event__c WHERE Id = :eventId FOR UPDATE];
        if (ev.Status__c == 'Cancelled') {
            throw new LifecycleException('This event is cancelled.');
        }
        ev.Status__c = status;
        update ev;
    }
}
