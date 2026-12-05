/**
 * Google Meet through Google Calendar, using a service account with domain-wide delegation
 * (service account email, private key, and the Workspace user who organizes the meetings).
 */
public without sharing class AssemvoGoogleMeetProvider implements AssemvoMeetingProvider {
    private static final String SCOPE = 'https://www.googleapis.com/auth/calendar';

    private String token(Assemvo_Meeting_Config__c cfg) {
        Long now = Datetime.now().getTime() / 1000;
        String header = b64url(Blob.valueOf('{"alg":"RS256","typ":"JWT"}'));
        String claims = b64url(Blob.valueOf(JSON.serialize(new Map<String, Object>{
            'iss' => AssemvoMeetingService.required(cfg.Service_Account_Email__c, 'Service account email'),
            'sub' => AssemvoMeetingService.required(cfg.Organizer__c, 'Organizer user'),
            'scope' => SCOPE, 'aud' => 'https://oauth2.googleapis.com/token', 'iat' => now, 'exp' => now + 3600
        })));
        String key = AssemvoMeetingService.required(cfg.Private_Key__c, 'Private key')
            .replace('-----BEGIN PRIVATE KEY-----', '').replace('-----END PRIVATE KEY-----', '').replace('\\n', '').replaceAll('\\s', '');
        Blob signature = Crypto.sign('RSA-SHA256', Blob.valueOf(header + '.' + claims), EncodingUtil.base64Decode(key));
        HttpRequest req = new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('https://oauth2.googleapis.com/token');
        req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
        req.setBody('grant_type=' + EncodingUtil.urlEncode('urn:ietf:params:oauth:grant-type:jwt-bearer', 'UTF-8')
            + '&assertion=' + header + '.' + claims + '.' + b64url(signature));
        return (String) AssemvoMeetingService.send(req).get('access_token');
    }

    private static String b64url(Blob b) {
        return EncodingUtil.base64Encode(b).replace('+', '-').replace('/', '_').replace('=', '');
    }

    public String testConnection(Assemvo_Meeting_Config__c cfg) {
        token(cfg);
        return 'Connected to Google.';
    }

    public AssemvoMeetingService.Meeting createMeeting(Assemvo_Meeting_Config__c cfg, Assemvo_Event__c ev) {
        HttpRequest req = new HttpRequest();
        req.setMethod('POST');
        req.setEndpoint('https://www.googleapis.com/calendar/v3/calendars/primary/events?conferenceDataVersion=1');
        req.setHeader('Authorization', 'Bearer ' + token(cfg));
        req.setHeader('Content-Type', 'application/json');
        Datetime endDt = ev.End__c == null ? ev.Start__c.addHours(1) : ev.End__c;
        req.setBody(JSON.serialize(new Map<String, Object>{
            'summary' => ev.Name,
            'start' => new Map<String, Object>{ 'dateTime' => AssemvoMeetingService.iso(ev.Start__c) },
            'end' => new Map<String, Object>{ 'dateTime' => AssemvoMeetingService.iso(endDt) },
            'conferenceData' => new Map<String, Object>{ 'createRequest' => new Map<String, Object>{
                'requestId' => EncodingUtil.convertToHex(Crypto.generateAesKey(128)), 'conferenceSolutionKey' => new Map<String, Object>{ 'type' => 'hangoutsMeet' } } }
        }));
        Map<String, Object> body = AssemvoMeetingService.send(req);
        AssemvoMeetingService.Meeting m = new AssemvoMeetingService.Meeting();
        m.id = (String) body.get('id');
        m.joinUrl = (String) body.get('hangoutLink');
        return m;
    }
}
