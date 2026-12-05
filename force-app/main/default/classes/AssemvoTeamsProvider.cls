/**
 * Microsoft Teams via Microsoft Graph with an app registration (Tenant Id, Client Id, Client
 * Secret) and an organizer user. The tenant must grant OnlineMeetings.ReadWrite.All and an
 * application access policy for the organizer.
 */
public without sharing class AssemvoTeamsProvider implements AssemvoMeetingProvider {
    private String token(Assemvo_Meeting_Config__c cfg) {
        HttpRequest req = new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('https://login.microsoftonline.com/' + EncodingUtil.urlEncode(AssemvoMeetingService.required(cfg.Tenant_Id__c, 'Tenant Id'), 'UTF-8') + '/oauth2/v2.0/token');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        req.setBody('grant_type=client_credentials&scope=' + EncodingUtil.urlEncode('https://graph.microsoft.com/.default', 'UTF-8')
            + '&client_id=' + EncodingUtil.urlEncode(AssemvoMeetingService.required(cfg.Client_Id__c, 'Client Id'), 'UTF-8')
            + '&client_secret=' + EncodingUtil.urlEncode(AssemvoMeetingService.required(cfg.Client_Secret__c, 'Client Secret'), 'UTF-8'));
        return (String) AssemvoMeetingService.send(req).get('access_token');
    }

    public String testConnection(Assemvo_Meeting_Config__c cfg) {
        token(cfg);
        return 'Connected to Microsoft Graph.';
    }

    public AssemvoMeetingService.Meeting createMeeting(Assemvo_Meeting_Config__c cfg, Assemvo_Event__c ev) {
        String organizer = AssemvoMeetingService.required(cfg.Organizer__c, 'Organizer user');
        HttpRequest req = new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('https://graph.microsoft.com/v1.0/users/' + EncodingUtil.urlEncode(organizer, 'UTF-8') + '/onlineMeetings');
        req.setHeader('Authorization', 'Bearer ' + token(cfg));
        req.setHeader('Content-Type', 'application/json');
        Datetime endDt = ev.End__c == null ? ev.Start__c.addHours(1) : ev.End__c;
        req.setBody(JSON.serialize(new Map<String, Object>{
            'subject' => ev.Name, 'startDateTime' => AssemvoMeetingService.iso(ev.Start__c), 'endDateTime' => AssemvoMeetingService.iso(endDt)
        }));
        Map<String, Object> body = AssemvoMeetingService.send(req);
        AssemvoMeetingService.Meeting m = new AssemvoMeetingService.Meeting();
        m.id = (String) body.get('id');
        m.joinUrl = (String) body.get('joinWebUrl');
        return m;
    }
}
