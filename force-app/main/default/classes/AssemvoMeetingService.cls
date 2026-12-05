/** Chooses the configured meeting provider and creates meeting links for virtual events. */
public without sharing class AssemvoMeetingService {
    public class MeetingException extends Exception {}

    public class Meeting {
        public String id;
        public String joinUrl;
    }

    public static Assemvo_Meeting_Config__c config() {
        List<Assemvo_Meeting_Config__c> cfgs = [
            SELECT Id, Name, Provider__c, Active__c, Account_Id__c, Tenant_Id__c, Client_Id__c, Client_Secret__c, Organizer__c,
                Service_Account_Email__c, Private_Key__c, Last_Test_Result__c, Last_Tested__c
            FROM Assemvo_Meeting_Config__c ORDER BY CreatedDate LIMIT 1
        ];
        return cfgs.isEmpty() ? null : cfgs[0];
    }

    public static AssemvoMeetingProvider providerFor(String provider) {
        switch on provider {
            when 'Zoom' { return new AssemvoZoomProvider(); }
            when 'Microsoft Teams' { return new AssemvoTeamsProvider(); }
            when 'Google Meet' { return new AssemvoGoogleMeetProvider(); }
            when else { return null; }
        }
    }

    public static Boolean isVirtual(Assemvo_Event__c ev) {
        return ev.Format__c == 'Online' || ev.Format__c == 'Hybrid';
    }

    /**
     * Creates a meeting link for a virtual event that has none, using the active provider.
     * Returns the link, or null when the event is in person or no provider is active (staff then
     * paste a link by hand). The callout happens before any DML.
     */
    public static String ensureMeetingLink(Id eventId) {
        Assemvo_Event__c ev = [SELECT Id, Name, Format__c, Start__c, End__c, Online_Join_Link__c FROM Assemvo_Event__c WHERE Id = :eventId];
        if (!isVirtual(ev) || String.isNotBlank(ev.Online_Join_Link__c)) {
            return ev.Online_Join_Link__c;
        }
        Assemvo_Meeting_Config__c cfg = config();
        AssemvoMeetingProvider provider = cfg == null || !cfg.Active__c ? null : providerFor(cfg.Provider__c);
        if (provider == null) {
            return null;
        }
        if (ev.Start__c == null) {
            throw new MeetingException('Set the event start and end before creating a meeting link.');
        }
        Meeting m = provider.createMeeting(cfg, ev);
        ev.Online_Join_Link__c = m.joinUrl;
        ev.Meeting_Id__c = m.id;
        update ev;
        return m.joinUrl;
    }

    // ---------- shared HTTP helpers for providers ----------

    public static Map<String, Object> send(HttpRequest req) {
        req.setTimeout(20000);
        HttpResponse res = new Http().send(req);
        Map<String, Object> body;
        try {
            body = String.isBlank(res.getBody()) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        } catch (Exception e) {
            body = new Map<String, Object>();
        }
        if (res.getStatusCode() >= 300) {
            Object err = body.containsKey('error_description') ? body.get('error_description') : (body.containsKey('message') ? body.get('message') : body.get('error'));
            throw new MeetingException('Provider returned ' + res.getStatusCode() + (err == null ? '' : ': ' + String.valueOf(err).left(200)));
        }
        return body;
    }

    public static String iso(Datetime d) {
        return d.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'');
    }

    public static String required(String value, String label) {
        if (String.isBlank(value)) {
            throw new MeetingException(label + ' is missing in Meeting settings.');
        }
        return value.trim();
    }
}
