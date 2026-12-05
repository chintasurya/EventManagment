/**
 * Waitlist: people who miss out are stored in Salesforce and invited first when a seat is
 * released or a new date opens.
 */
public without sharing class AssemvoWaitlistService {
    public class JoinRequest {
        public String eventId;
        public String sessionId;
        public String firstName;
        public String lastName;
        public String email;
        public String preferences;
        public String returnUrl;
    }

    public static String join(JoinRequest req) {
        if (req == null || String.isBlank(req.eventId) || String.isBlank(req.firstName) || String.isBlank(req.lastName)
                || String.isBlank(req.email) || !Pattern.matches('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$', req.email.trim())) {
            throw new AssemvoRegistrationService.AssemvoException('Please enter your name and a valid email address.');
        }
        List<Assemvo_Event__c> evs = [SELECT Id, Waitlist_Enabled__c, Status__c FROM Assemvo_Event__c WHERE Id = :req.eventId];
        if (evs.isEmpty() || evs[0].Status__c != 'Published' || !evs[0].Waitlist_Enabled__c) {
            throw new AssemvoRegistrationService.AssemvoException('The waitlist is not available for this event.');
        }
        Id sessionId = String.isBlank(req.sessionId) ? null : Id.valueOf(req.sessionId);
        if (sessionId != null && [SELECT Id FROM Assemvo_Session__c WHERE Id = :sessionId AND Event__c = :req.eventId].isEmpty()) {
            throw new AssemvoRegistrationService.AssemvoException('Session not found.');
        }
        String email = req.email.trim().toLowerCase();
        String key = req.eventId + ':' + (sessionId == null ? 'event' : String.valueOf(sessionId)) + ':' + email;
        List<Assemvo_Waitlist_Entry__c> existing = [SELECT Id, Status__c FROM Assemvo_Waitlist_Entry__c WHERE Unique_Key__c = :key LIMIT 1];
        if (!existing.isEmpty()) {
            return 'You are already on this waitlist. We will email you as soon as a seat opens.';
        }
        Assemvo_Waitlist_Entry__c w = new Assemvo_Waitlist_Entry__c(Event__c = req.eventId, Session__c = sessionId,
            First_Name__c = req.firstName.trim().left(80), Last_Name__c = req.lastName.trim().left(80), Email__c = email,
            Preferences__c = req.preferences == null ? null : req.preferences.left(255), Status__c = 'Waiting', Unique_Key__c = key);
        insert w;
        AssemvoNotificationService.sendWaitlistJoined(w.Id, req.returnUrl);
        return 'You are on the waitlist. You will be invited first when a seat opens or a new date is added.';
    }

    /** Invites the next person waiting for the event and for each freed session. */
    public static void inviteNext(Id eventId, Set<Id> freedSessionIds, String returnUrl) {
        List<Assemvo_Waitlist_Entry__c> toInvite = new List<Assemvo_Waitlist_Entry__c>();
        if (eventId != null) {
            toInvite.addAll([SELECT Id FROM Assemvo_Waitlist_Entry__c WHERE Event__c = :eventId AND Session__c = null AND Status__c = 'Waiting' ORDER BY CreatedDate LIMIT 1]);
        }
        for (Id sid : freedSessionIds == null ? new Set<Id>() : freedSessionIds) {
            toInvite.addAll([SELECT Id FROM Assemvo_Waitlist_Entry__c WHERE Session__c = :sid AND Status__c = 'Waiting' ORDER BY CreatedDate LIMIT 1]);
            if (toInvite.size() >= 20) {
                break;
            }
        }
        markInvited(toInvite, returnUrl);
    }

    /** Invites everyone waiting for an event, for example when staff add seats or a new date. */
    public static Integer inviteAll(Id eventId, String returnUrl) {
        List<Assemvo_Waitlist_Entry__c> waiting = [SELECT Id FROM Assemvo_Waitlist_Entry__c WHERE Event__c = :eventId AND Status__c = 'Waiting' ORDER BY CreatedDate LIMIT 200];
        markInvited(waiting, returnUrl);
        return waiting.size();
    }

    /** Invites specific waiting entries (for example people moved to a new date or overflow session). */
    public static Integer inviteEntries(List<Assemvo_Waitlist_Entry__c> entries, String returnUrl) {
        markInvited(entries, returnUrl);
        return entries.size();
    }

    private static void markInvited(List<Assemvo_Waitlist_Entry__c> entries, String returnUrl) {
        if (entries.isEmpty()) {
            return;
        }
        for (Assemvo_Waitlist_Entry__c w : entries) {
            w.Status__c = 'Invited';
            w.Invited_At__c = System.now();
        }
        update entries;
        AssemvoNotificationService.sendWaitlistInvites(new Map<Id, Assemvo_Waitlist_Entry__c>(entries).keySet(), returnUrl);
    }
}
