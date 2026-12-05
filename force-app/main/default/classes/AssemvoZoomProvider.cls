/** Zoom, using a Server-to-Server OAuth app (Account Id, Client Id, Client Secret). */
public without sharing class AssemvoZoomProvider implements AssemvoMeetingProvider {
    private String token(Assemvo_Meeting_Config__c cfg) {
        HttpRequest req = new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('https://zoom.us/oauth/token?grant_type=account_credentials&account_id='
            + EncodingUtil.urlEncode(AssemvoMeetingService.required(cfg.Account_Id__c, 'Zoom Account Id'), 'UTF-8'));
        String basic = AssemvoMeetingService.required(cfg.Client_Id__c, 'Client Id') + ':' + AssemvoMeetingService.required(cfg.Client_Secret__c, 'Client Secret');
        req.setHeader('Authorization', 'Basic ' + EncodingUtil.base64Encode(Blob.valueOf(basic)));
        return (String) AssemvoMeetingService.send(req).get('access_token');
    }

    public String testConnection(Assemvo_Meeting_Config__c cfg) {
        token(cfg);
        return 'Connected to Zoom.';
    }

    public AssemvoMeetingService.Meeting createMeeting(Assemvo_Meeting_Config__c cfg, Assemvo_Event__c ev) {
        String user = String.isBlank(cfg.Organizer__c) ? 'me' : cfg.Organizer__c.trim();
        Integer minutes = ev.End__c == null ? 60 : (Integer) ((ev.End__c.getTime() - ev.Start__c.getTime()) / 60000);
        HttpRequest req = new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('https://api.zoom.us/v2/users/' + EncodingUtil.urlEncode(user, 'UTF-8') + '/meetings');
        req.setHeader('Authorization', 'Bearer ' + token(cfg));
        req.setHeader('Content-Type', 'application/json');
        req.setBody(JSON.serialize(new Map<String, Object>{
            'topic' => ev.Name, 'type' => 2, 'start_time' => AssemvoMeetingService.iso(ev.Start__c), 'duration' => Math.max(15, minutes),
            'timezone' => 'UTC', 'settings' => new Map<String, Object>{ 'join_before_host' => true, 'waiting_room' => false }
        }));
        Map<String, Object> body = AssemvoMeetingService.send(req);
        AssemvoMeetingService.Meeting m = new AssemvoMeetingService.Meeting();
        m.id = String.valueOf(body.get('id'));
        m.joinUrl = (String) body.get('join_url');
        return m;
    }
}
