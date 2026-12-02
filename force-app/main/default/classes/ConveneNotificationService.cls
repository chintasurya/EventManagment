/**
 * Registrant emails sent with Salesforce email (one email per transaction, well under the
 * daily limit). Failures are logged and never block a booking.
 */
public without sharing class ConveneNotificationService {
    @TestVisible private static Integer sentCount = 0;

    public static void sendConfirmation(Id regId, String token, String returnUrl) {
        Convene_Registration__c r = loadRegistration(regId);
        String base = baseUrl(returnUrl);
        String manage = base + '?view=manage&t=' + token;
        String body = header('You are registered') +
            '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>You are registered for <b>' + esc(r.Event__r.Name) + '</b>.</p>' +
            details(r) + sessionList(r) +
            (String.isNotBlank(r.Event__r.Online_Join_Link__c) ? '<p><a href="' + esc(r.Event__r.Online_Join_Link__c) + '">Join online</a> (open to attendees anywhere)</p>' : '') +
            '<p><a style="background:#3b2a6b;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none" href="' + esc(manage) + '">View, change or cancel your booking</a></p>' +
            '<p style="color:#666;font-size:12px">A calendar invite is attached. Keep this email: the link above is personal to you.</p>' + footer();
        send(r.Email__c, 'You are registered: ' + r.Event__r.Name + ' (' + r.Name + ')', body, calendar(r));
    }

    public static void sendCancellation(Id regId, String returnUrl) {
        Convene_Registration__c r = loadRegistration(regId);
        Boolean refunded = r.Amount__c != null && r.Amount__c > 0;
        String body = header('Your registration is cancelled') +
            '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>Your registration ' + esc(r.Name) + ' for <b>' + esc(r.Event__r.Name) + '</b> has been cancelled.</p>' +
            (refunded ? '<p>A refund of ' + money(r.Amount__c) + ' has been issued to your original payment method.</p>' : '') + footer();
        send(r.Email__c, 'Cancelled: ' + r.Event__r.Name + ' (' + r.Name + ')', body, null);
    }

    public static void sendUpdate(Id regId, String returnUrl) {
        Convene_Registration__c r = loadRegistration(regId);
        String body = header('Your agenda was updated') +
            '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>Your sessions for <b>' + esc(r.Event__r.Name) + '</b> were updated.</p>' +
            sessionList(r) + footer();
        send(r.Email__c, 'Agenda updated: ' + r.Event__r.Name, body, calendar(r));
    }

    public static void sendWaitlistJoined(Id entryId, String returnUrl) {
        Convene_Waitlist_Entry__c w = [SELECT Id, First_Name__c, Email__c, Event__r.Name, Session__r.Name FROM Convene_Waitlist_Entry__c WHERE Id = :entryId];
        String what = w.Session__c != null ? w.Session__r.Name + ' (' + w.Event__r.Name + ')' : w.Event__r.Name;
        send(w.Email__c, 'You are on the waitlist: ' + w.Event__r.Name,
            header('You are on the waitlist') + '<p>Hi ' + esc(w.First_Name__c) + ',</p><p>You are on the waitlist for <b>' + esc(what) +
            '</b>. You will be invited first when a seat opens or a new date is added.</p>' + footer(), null);
    }

    public static void sendWaitlistInvites(Set<Id> entryIds, String returnUrl) {
        String base = baseUrl(returnUrl);
        for (Convene_Waitlist_Entry__c w : [SELECT Id, First_Name__c, Email__c, Event__c, Event__r.Name, Session__r.Name FROM Convene_Waitlist_Entry__c WHERE Id IN :entryIds]) {
            String link = base + '?view=event&id=' + w.Event__c;
            String what = w.Session__c != null ? w.Session__r.Name + ' (' + w.Event__r.Name + ')' : w.Event__r.Name;
            send(w.Email__c, 'A seat is open: ' + w.Event__r.Name,
                header('Good news: a seat is open') + '<p>Hi ' + esc(w.First_Name__c) + ',</p><p>A seat is now available for <b>' + esc(what) +
                '</b>. You are hearing first because you joined the waitlist.</p><p><a style="background:#3b2a6b;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none" href="' +
                esc(link) + '">Book now</a></p>' + footer(), null);
        }
    }

    // ---------- helpers ----------

    private static Convene_Registration__c loadRegistration(Id regId) {
        return [
            SELECT Id, Name, First_Name__c, Last_Name__c, Email__c, Amount__c, Status__c, Ticket_Type__r.Name,
                Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Online_Join_Link__c, Event__r.Format__c,
                (SELECT Session__r.Name, Session__r.Start__c, Session__r.End__c, Session__r.Room__c, Session__r.Online_Join_Link__c
                 FROM Session_Registrations__r WHERE Status__c = 'Confirmed' ORDER BY Session__r.Start__c)
            FROM Convene_Registration__c WHERE Id = :regId
        ];
    }

    private static String details(Convene_Registration__c r) {
        return '<table style="border-collapse:collapse;font-size:14px">' +
            row('Registration', r.Name) + row('Ticket', r.Ticket_Type__r.Name) +
            row('When', fmt(r.Event__r.Start__c) + (r.Event__r.End__c != null ? ' to ' + fmt(r.Event__r.End__c) : '')) +
            row('Where', String.isNotBlank(r.Event__r.Venue__c) ? r.Event__r.Venue__c : r.Event__r.Format__c) +
            row('Paid', r.Amount__c == null || r.Amount__c == 0 ? 'Free' : money(r.Amount__c)) + '</table>';
    }

    private static String sessionList(Convene_Registration__c r) {
        if (r.Session_Registrations__r.isEmpty()) {
            return '';
        }
        String s = '<p><b>Your sessions</b></p><ul>';
        for (Convene_Session_Registration__c sr : r.Session_Registrations__r) {
            s += '<li>' + esc(fmt(sr.Session__r.Start__c)) + ': ' + esc(sr.Session__r.Name) + (String.isNotBlank(sr.Session__r.Room__c) ? ' (' + esc(sr.Session__r.Room__c) + ')' : '') + '</li>';
        }
        return s + '</ul>';
    }

    private static Messaging.EmailFileAttachment calendar(Convene_Registration__c r) {
        String ics = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Convene//Events//EN\r\nMETHOD:PUBLISH\r\n';
        if (!r.Session_Registrations__r.isEmpty()) {
            for (Convene_Session_Registration__c sr : r.Session_Registrations__r) {
                ics += vevent(r.Id + '-' + sr.Session__r.Name.hashCode(), sr.Session__r.Name + ' (' + r.Event__r.Name + ')',
                    sr.Session__r.Start__c, sr.Session__r.End__c, sr.Session__r.Room__c, sr.Session__r.Online_Join_Link__c != null ? sr.Session__r.Online_Join_Link__c : r.Event__r.Online_Join_Link__c);
            }
        } else {
            ics += vevent(r.Id, r.Event__r.Name, r.Event__r.Start__c, r.Event__r.End__c, r.Event__r.Venue__c, r.Event__r.Online_Join_Link__c);
        }
        ics += 'END:VCALENDAR\r\n';
        Messaging.EmailFileAttachment a = new Messaging.EmailFileAttachment();
        a.setFileName('invite.ics');
        a.setContentType('text/calendar');
        a.setBody(Blob.valueOf(ics));
        return a;
    }

    private static String vevent(String uid, String summary, Datetime startDt, Datetime endDt, String location, String link) {
        if (startDt == null) {
            return '';
        }
        Datetime e = endDt != null ? endDt : startDt.addHours(1);
        return 'BEGIN:VEVENT\r\nUID:' + uid + '@convene\r\nDTSTAMP:' + ical(System.now()) + '\r\nDTSTART:' + ical(startDt) +
            '\r\nDTEND:' + ical(e) + '\r\nSUMMARY:' + icsText(summary) + '\r\nLOCATION:' + icsText(location) +
            '\r\nDESCRIPTION:' + icsText(link != null ? 'Join online: ' + link : '') + '\r\nEND:VEVENT\r\n';
    }

    private static String ical(Datetime d) {
        return d.formatGmt('yyyyMMdd\'T\'HHmmss\'Z\'');
    }

    private static String icsText(String s) {
        return s == null ? '' : s.replace('\\', '\\\\').replace(',', '\\,').replace(';', '\\;').replace('\n', '\\n');
    }

    private static void send(String toAddress, String subject, String html, Messaging.EmailFileAttachment att) {
        try {
            Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
            m.setToAddresses(new List<String>{ toAddress });
            m.setSubject(subject);
            m.setHtmlBody(html);
            m.setSenderDisplayName(ConveneConfig.senderName());
            m.setSaveAsActivity(false);
            if (att != null) {
                m.setFileAttachments(new List<Messaging.EmailFileAttachment>{ att });
            }
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ m });
            sentCount++;
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Convene email not sent: ' + e.getMessage());
        }
    }

    private static String baseUrl(String returnUrl) {
        if (String.isNotBlank(returnUrl)) {
            return returnUrl;
        }
        return String.isNotBlank(ConveneConfig.siteUrl()) ? ConveneConfig.siteUrl() : '';
    }

    private static String header(String title) {
        return '<div style="font-family:Arial,sans-serif;max-width:600px;color:#1d2733"><div style="background:#3b2a6b;color:#fff;padding:16px 20px;font-size:20px;font-weight:bold">' +
            esc(title) + '</div><div style="padding:16px 20px">';
    }

    private static String footer() {
        return '<p style="color:#888;font-size:12px;margin-top:24px">' + esc(ConveneConfig.senderName()) + '</p></div></div>';
    }

    private static String row(String k, String v) {
        return '<tr><td style="padding:4px 14px 4px 0;color:#666">' + esc(k) + '</td><td style="padding:4px 0">' + esc(v) + '</td></tr>';
    }

    private static String fmt(Datetime d) {
        return d == null ? '' : d.format('EEE d MMM yyyy, h:mm a z');
    }

    private static String money(Decimal d) {
        return '$' + d.setScale(2).format();
    }

    private static String esc(String s) {
        return s == null ? '' : s.escapeHtml4();
    }
}
