/**
 * Speakers, instructors and faculty of an event. A speaker joins an event in two ways:
 *  - Event Speaker: the whole event (a class instructor, a keynote, a host).
 *  - Session Speaker: one session of a conference.
 * forEvent() merges both into one entry per person, for Event 360, the public site and emails.
 * Public callers get no email address and no staff hints.
 */
public inherited sharing class AssemvoSpeakers {
    public class SpeakerException extends Exception {}

    public static final List<String> EVENT_ROLES = new List<String>{ 'Speaker', 'Instructor', 'Keynote', 'Moderator', 'Panelist', 'Host' };
    public static final List<String> SESSION_ROLES = new List<String>{ 'Speaker', 'Keynote', 'Moderator', 'Panelist', 'Instructor' };

    /** "Dr. Anita Patel, MD, FACC": the name followed by credentials, unless the name already ends with them. */
    public static String displayName(String name, String credentials) {
        if (String.isBlank(credentials) || String.isBlank(name)) {
            return name;
        }
        return name.trim().endsWithIgnoreCase(credentials.trim()) ? name.trim() : name.trim() + ', ' + credentials.trim();
    }

    public static List<Map<String, Object>> forEvent(Id eventId, Boolean forStaff) {
        Map<Id, Map<String, Object>> byId = new Map<Id, Map<String, Object>>();
        List<Id> order = new List<Id>();
        Set<Id> speakerIds = new Set<Id>();
        List<Assemvo_Event_Speaker__c> eventLinks = [
            SELECT Id, Speaker__c, Role__c FROM Assemvo_Event_Speaker__c
            WHERE Event__c = :eventId AND Speaker__c != null ORDER BY Sort_Order__c NULLS LAST, CreatedDate
        ];
        List<Assemvo_Session_Speaker__c> sessionLinks = [
            SELECT Id, Speaker__c, Role__c, Session__c, Session__r.Name, Session__r.Start__c, Session__r.CME_Credits__c
            FROM Assemvo_Session_Speaker__c WHERE Session__r.Event__c = :eventId AND Speaker__c != null
            ORDER BY Session__r.Start__c, Session__r.Name
        ];
        for (Assemvo_Event_Speaker__c l : eventLinks) {
            speakerIds.add(l.Speaker__c);
        }
        for (Assemvo_Session_Speaker__c l : sessionLinks) {
            speakerIds.add(l.Speaker__c);
        }
        Map<Id, Assemvo_Speaker__c> people = new Map<Id, Assemvo_Speaker__c>([
            SELECT Id, Name, Credentials__c, Title__c, Organization__c, Specialty__c, Bio__c, Qualifications__c, Disclosure__c, Photo_URL__c, Email__c
            FROM Assemvo_Speaker__c WHERE Id IN :speakerIds
        ]);

        for (Assemvo_Event_Speaker__c l : eventLinks) {
            Map<String, Object> m = entry(byId, order, people.get(l.Speaker__c), forStaff);
            m.put('eventRole', l.Role__c);
            m.put('eventLinkId', l.Id);
            addRole(m, l.Role__c);
        }
        for (Assemvo_Session_Speaker__c l : sessionLinks) {
            Map<String, Object> m = entry(byId, order, people.get(l.Speaker__c), forStaff);
            ((List<Map<String, Object>>) m.get('sessions')).add(new Map<String, Object>{
                'linkId' => l.Id, 'sessionId' => l.Session__c, 'name' => l.Session__r.Name, 'start' => l.Session__r.Start__c, 'role' => l.Role__c
            });
            addRole(m, l.Role__c);
            if (l.Session__r.CME_Credits__c != null && l.Session__r.CME_Credits__c > 0) {
                m.put('cme', true);
            }
        }

        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (Id sid : order) {
            Map<String, Object> m = byId.get(sid);
            m.put('roleLabel', String.join((List<String>) m.get('roles'), ', '));
            if (forStaff) {
                m.put('needsDisclosure', m.get('cme') == true && String.isBlank((String) m.get('disclosure')));
            } else {
                m.remove('cme');
            }
            out.add(m);
        }
        return out;
    }

    /** "Led by" text for emails: up to max names, then "and N more". Null when the event has no speakers. */
    public static String leadLine(Id eventId, Integer max) {
        List<String> names = new List<String>();
        List<Map<String, Object>> all = forEvent(eventId, false);
        for (Map<String, Object> m : all) {
            if (names.size() < max) {
                names.add((String) m.get('displayName'));
            }
        }
        if (names.isEmpty()) {
            return null;
        }
        return String.join(names, '; ') + (all.size() > max ? ' and ' + (all.size() - max) + ' more' : '');
    }

    /** Session Id to "Name, Credentials; Name, Credentials" for session lists. */
    public static Map<Id, String> namesBySession(Id eventId) {
        Map<Id, List<String>> lists = new Map<Id, List<String>>();
        for (Assemvo_Session_Speaker__c ss : [
            SELECT Session__c, Speaker__r.Name, Speaker__r.Credentials__c FROM Assemvo_Session_Speaker__c
            WHERE Session__r.Event__c = :eventId AND Speaker__c != null ORDER BY CreatedDate
        ]) {
            if (!lists.containsKey(ss.Session__c)) {
                lists.put(ss.Session__c, new List<String>());
            }
            lists.get(ss.Session__c).add(displayName(ss.Speaker__r.Name, ss.Speaker__r.Credentials__c));
        }
        Map<Id, String> out = new Map<Id, String>();
        for (Id k : lists.keySet()) {
            out.put(k, String.join(lists.get(k), '; '));
        }
        return out;
    }

    /** Adds a speaker to the whole event (sessionId null) or to one of its sessions. Returns the link Id. */
    public static Id link(Id eventId, Id speakerId, Id sessionId, String role) {
        if (eventId == null || speakerId == null) {
            throw new SpeakerException('Choose a speaker.');
        }
        if (sessionId == null) {
            String r = EVENT_ROLES.contains(role) ? role : 'Speaker';
            if (![SELECT Id FROM Assemvo_Event_Speaker__c WHERE Event__c = :eventId AND Speaker__c = :speakerId LIMIT 1].isEmpty()) {
                throw new SpeakerException('This speaker is already on the event.');
            }
            Integer n = [SELECT COUNT() FROM Assemvo_Event_Speaker__c WHERE Event__c = :eventId];
            Assemvo_Event_Speaker__c es = new Assemvo_Event_Speaker__c(Event__c = eventId, Speaker__c = speakerId, Role__c = r, Sort_Order__c = n + 1);
            insert es;
            return es.Id;
        }
        List<Assemvo_Session__c> s = [SELECT Id FROM Assemvo_Session__c WHERE Id = :sessionId AND Event__c = :eventId];
        if (s.isEmpty()) {
            throw new SpeakerException('That session is not part of this event.');
        }
        if (![SELECT Id FROM Assemvo_Session_Speaker__c WHERE Session__c = :sessionId AND Speaker__c = :speakerId LIMIT 1].isEmpty()) {
            throw new SpeakerException('This speaker is already on that session.');
        }
        Assemvo_Session_Speaker__c ss = new Assemvo_Session_Speaker__c(Session__c = sessionId, Speaker__c = speakerId,
            Role__c = SESSION_ROLES.contains(role) ? role : 'Speaker');
        insert ss;
        return ss.Id;
    }

    /** Removes an event or session link (never the speaker record). */
    public static void unlink(Id linkId) {
        if (linkId == null) {
            return;
        }
        SObjectType t = linkId.getSobjectType();
        if (t == Assemvo_Event_Speaker__c.SObjectType) {
            delete [SELECT Id FROM Assemvo_Event_Speaker__c WHERE Id = :linkId];
        } else if (t == Assemvo_Session_Speaker__c.SObjectType) {
            delete [SELECT Id FROM Assemvo_Session_Speaker__c WHERE Id = :linkId];
        } else {
            throw new SpeakerException('Not a speaker link.');
        }
    }

    private static Map<String, Object> entry(Map<Id, Map<String, Object>> byId, List<Id> order, Assemvo_Speaker__c p, Boolean forStaff) {
        if (byId.containsKey(p.Id)) {
            return byId.get(p.Id);
        }
        List<String> quals = new List<String>();
        if (String.isNotBlank(p.Qualifications__c)) {
            for (String line : p.Qualifications__c.split('\\r?\\n')) {
                if (String.isNotBlank(line)) {
                    quals.add(line.trim().removeStart('- ').removeStart('* '));
                }
            }
        }
        Map<String, Object> m = new Map<String, Object>{
            'id' => p.Id, 'name' => p.Name, 'credentials' => p.Credentials__c, 'displayName' => displayName(p.Name, p.Credentials__c),
            'title' => p.Title__c, 'organization' => p.Organization__c, 'specialty' => p.Specialty__c, 'bio' => p.Bio__c,
            'qualifications' => quals, 'disclosure' => p.Disclosure__c, 'photoUrl' => p.Photo_URL__c, 'initials' => initials(p.Name),
            'roles' => new List<String>(), 'sessions' => new List<Map<String, Object>>()
        };
        if (forStaff) {
            m.put('email', p.Email__c);
        }
        byId.put(p.Id, m);
        order.add(p.Id);
        return m;
    }

    private static void addRole(Map<String, Object> m, String role) {
        List<String> roles = (List<String>) m.get('roles');
        if (String.isNotBlank(role) && !roles.contains(role)) {
            roles.add(role);
        }
    }

    @TestVisible
    private static String initials(String name) {
        List<String> parts = new List<String>();
        for (String w : (name == null ? '' : name.replaceAll('(?i)^dr\\.?\\s+', '')).split('[\\s,]+')) {
            if (String.isNotBlank(w) && Pattern.matches('[A-Za-z].*', w)) {
                parts.add(w.substring(0, 1).toUpperCase());
            }
        }
        if (parts.isEmpty()) {
            return '?';
        }
        return parts.size() == 1 ? parts[0] : parts[0] + parts[1];
    }
}
