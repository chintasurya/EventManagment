/**
 * Plug-and-play contract for online meeting tools (Zoom, Microsoft Teams, Google Meet). The
 * customer picks a provider and enters its keys in Event 360 > Meeting settings; virtual events
 * then get a meeting link automatically when they are published.
 */
public interface AssemvoMeetingProvider {
    /** Gets an access token to prove the keys work; returns a short message. Throws on failure. */
    String testConnection(Assemvo_Meeting_Config__c cfg);

    /** Creates the online meeting for an event. */
    AssemvoMeetingService.Meeting createMeeting(Assemvo_Meeting_Config__c cfg, Assemvo_Event__c ev);
}
