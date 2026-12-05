/**
 * Registrant emails sent with Salesforce email (one email per transaction, well under the
 * daily limit). Failures are logged and never block a booking.
 */
public without sharing class AssemvoNotificationService {
    @TestVisible private static Integer sentCount = 0;

    public static void sendConfirmation(Id regId, String token, String returnUrl) {
        Assemvo_Registration__c r = loadRegistration(regId);
        String base = baseUrl(returnUrl);
        String manage = base + '?view=manage&t=' + token;
        String body = header('You are registered') +
            '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>You are registered for <b>' + esc(r.Event__r.Name) + '</b>.</p>' +
            details(r) + sessionList(r) +
            (String.isNotBlank(r.Event__r.Online_Join_Link__c) ? '<p><a href="' + esc(r.Event__r.Online_Join_Link__c) + '">Join online</a> (open to attendees anywhere)</p>' : '') +
            '<p><a style="background:#3b2a6b;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none" href="' + esc(manage) + '">View, change or cancel your booking</a></p>' +
            qrBlock(r) +
            '<p style="color:#666;font-size:12px">A calendar invite is attached. Keep this email: the link above is personal to you.</p>' + footer();
        List<Messaging.EmailFileAttachment> files = new List<Messaging.EmailFileAttachment>{ calendar(r) };
        Messaging.EmailFileAttachment png = qrPng(r);
        if (png != null) {
            files.add(png);
        }
        send(r.Email__c, 'You are registered: ' + r.Event__r.Name + ' (' + r.Name + ')', body, files);
    }

    public static void sendCancellation(Id regId, String returnUrl) {
        sendCancellation(regId, returnUrl, null);
    }

    /** eventCancelledReason is set when staff cancelled the whole event. */
    public static void sendCancellation(Id regId, String returnUrl, String eventCancelledReason) {
        Assemvo_Registration__c r = loadRegistration(regId);
        Boolean refunded = r.Amount__c != null && r.Amount__c > 0;
        String body = eventCancelledReason != null
            ? header('This event has been cancelled') +
                '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>We\'re sorry: <b>' + esc(r.Event__r.Name) + '</b> has been cancelled.</p>' +
                '<p>' + esc(eventCancelledReason) + '</p><p>Your registration ' + esc(r.Name) + ' is cancelled' +
                (refunded ? ' and ' + money(r.Amount__c) + ' has been refunded to your original payment method.' : '.') +
                '</p><p>We\'ll let you know when a new date is announced.</p>' + footer()
            : header('Your registration is cancelled') +
                '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>Your registration ' + esc(r.Name) + ' for <b>' + esc(r.Event__r.Name) + '</b> has been cancelled.</p>' +
                (refunded ? '<p>A refund of ' + money(r.Amount__c) + ' has been issued to your original payment method.</p>' : '') + footer();
        send(r.Email__c, (eventCancelledReason != null ? 'Event cancelled: ' : 'Cancelled: ') + r.Event__r.Name + ' (' + r.Name + ')', body, new List<Messaging.EmailFileAttachment>());
    }

    /** New date and time for an event: an updated calendar invite for every confirmed registrant. */
    public static void sendRescheduled(Set<Id> regIds, Datetime oldStart) {
        batching = true;
        for (Id regId : regIds) {
            Assemvo_Registration__c r = loadRegistration(regId);
            String body = header('New date for your event') +
                '<p>Hi ' + esc(r.First_Name__c) + ',</p><p><b>' + esc(r.Event__r.Name) + '</b> has moved' +
                (oldStart != null ? ' from ' + esc(fmt(oldStart)) : '') + '.</p>' + details(r) + sessionList(r) +
                '<p>Your registration is still confirmed and your check-in QR code stays the same. An updated calendar invite is attached.</p>' +
                '<p>If the new time doesn\'t work for you, use the link in your confirmation email to cancel.</p>' + footer();
            send(r.Email__c, 'New date: ' + r.Event__r.Name, body, new List<Messaging.EmailFileAttachment>{ calendar(r) });
            if (queued.size() >= 90 || Limits.getQueries() > Limits.getLimitQueries() - 5) {
                break;
            }
        }
        flush();
    }

    public static void sendUpdate(Id regId, String returnUrl) {
        Assemvo_Registration__c r = loadRegistration(regId);
        String body = header('Your agenda was updated') +
            '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>Your sessions for <b>' + esc(r.Event__r.Name) + '</b> were updated.</p>' +
            sessionList(r) + footer();
        send(r.Email__c, 'Agenda updated: ' + r.Event__r.Name, body, new List<Messaging.EmailFileAttachment>{ calendar(r) });
    }

    public static void sendWaitlistJoined(Id entryId, String returnUrl) {
        Assemvo_Waitlist_Entry__c w = [SELECT Id, First_Name__c, Email__c, Event__r.Name, Session__r.Name FROM Assemvo_Waitlist_Entry__c WHERE Id = :entryId];
        String what = w.Session__c != null ? w.Session__r.Name + ' (' + w.Event__r.Name + ')' : w.Event__r.Name;
        send(w.Email__c, 'You are on the waitlist: ' + w.Event__r.Name,
            header('You are on the waitlist') + '<p>Hi ' + esc(w.First_Name__c) + ',</p><p>You are on the waitlist for <b>' + esc(what) +
            '</b>. You will be invited first when a seat opens or a new date is added.</p>' + footer(), new List<Messaging.EmailFileAttachment>());
    }

    public static void sendWaitlistInvites(Set<Id> entryIds, String returnUrl) {
        String base = baseUrl(returnUrl);
        batching = true;
        for (Assemvo_Waitlist_Entry__c w : [SELECT Id, First_Name__c, Email__c, Event__c, Event__r.Name, Session__r.Name FROM Assemvo_Waitlist_Entry__c WHERE Id IN :entryIds]) {
            String link = base + '?view=event&id=' + w.Event__c;
            String what = w.Session__c != null ? w.Session__r.Name + ' (' + w.Event__r.Name + ')' : w.Event__r.Name;
            send(w.Email__c, 'A seat is open: ' + w.Event__r.Name,
                header('Good news: a seat is open') + '<p>Hi ' + esc(w.First_Name__c) + ',</p><p>A seat is now available for <b>' + esc(what) +
                '</b>. You are hearing first because you joined the waitlist.</p><p><a style="background:#3b2a6b;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none" href="' +
                esc(link) + '">Book now</a></p>' + footer(), new List<Messaging.EmailFileAttachment>());
        }
        flush();
    }

    /** After the event: a kind note to registrants who did not attend. */
    public static void sendNoShow(Set<Id> regIds, String returnUrl) {
        String base = baseUrl(returnUrl);
        batching = true;
        for (Assemvo_Registration__c r : [SELECT Id, First_Name__c, Email__c, Event__r.Name, Event__r.Type__c FROM Assemvo_Registration__c WHERE Id IN :regIds]) {
            String kind = String.isBlank(r.Event__r.Type__c) ? 'event' : r.Event__r.Type__c.toLowerCase();
            String body = header('We missed you') +
                '<p>Hi ' + esc(r.First_Name__c) + ',</p><p>We noticed you weren\'t able to make it to <b>' + esc(r.Event__r.Name) +
                '</b>. We hope everything is fine.</p><p>We\'ll let you know when another ' + esc(kind) + ' like this is scheduled, so you can join next time.</p>' +
                (String.isNotBlank(base) ? '<p><a style="background:#3b2a6b;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none" href="' + esc(base) + '">See upcoming classes and events</a></p>' : '') +
                footer();
            send(r.Email__c, 'We missed you at ' + r.Event__r.Name, body, new List<Messaging.EmailFileAttachment>());
        }
        flush();
    }

    // ---------- helpers ----------

    private static String qrBlock(Assemvo_Registration__c r) {
        if (String.isBlank(r.Check_In_Code__c)) {
            return '';
        }
        try {
            List<String> qr = AssemvoQrCode.encode(AssemvoConfig.checkInUrl(r.Check_In_Code__c));
            return '<p style="margin-top:18px"><b>Your check-in QR code</b><br/><span style="color:#666;font-size:13px">Show this at the door. Staff scan it to check you in.</span></p>' +
                AssemvoQrCode.toHtmlTable(qr, 4) +
                '<p style="font-size:13px">Check-in code: <b style="letter-spacing:2px">' + esc(r.Check_In_Code__c) + '</b> (also attached as an image)</p>';
        } catch (Exception e) {
            return '<p>Check-in code: <b>' + esc(r.Check_In_Code__c) + '</b></p>';
        }
    }

    private static Messaging.EmailFileAttachment qrPng(Assemvo_Registration__c r) {
        if (String.isBlank(r.Check_In_Code__c)) {
            return null;
        }
        try {
            Messaging.EmailFileAttachment a = new Messaging.EmailFileAttachment();
            a.setFileName('check-in-qr-' + r.Check_In_Code__c + '.png');
            a.setContentType('image/png');
            a.setBody(AssemvoQrCode.toPng(AssemvoQrCode.encode(AssemvoConfig.checkInUrl(r.Check_In_Code__c)), 6));
            return a;
        } catch (Exception e) {
            return null;
        }
    }

    private static Assemvo_Registration__c loadRegistration(Id regId) {
        return [
            SELECT Id, Name, First_Name__c, Last_Name__c, Email__c, Amount__c, Status__c, Ticket_Type__r.Name, Check_In_Code__c,
                Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Online_Join_Link__c, Event__r.Format__c,
                (SELECT Session__r.Name, Session__r.Start__c, Session__r.End__c, Session__r.Room__c, Session__r.Online_Join_Link__c
                 FROM Session_Registrations__r WHERE Status__c = 'Confirmed' ORDER BY Session__r.Start__c)
            FROM Assemvo_Registration__c WHERE Id = :regId
        ];
    }

    private static String details(Assemvo_Registration__c r) {
        return '<table style="border-collapse:collapse;font-size:14px">' +
            row('Registration', r.Name) + row('Ticket', r.Ticket_Type__r.Name) +
            row('When', fmt(r.Event__r.Start__c) + (r.Event__r.End__c != null ? ' to ' + fmt(r.Event__r.End__c) : '')) +
            row('Where', String.isNotBlank(r.Event__r.Venue__c) ? r.Event__r.Venue__c : r.Event__r.Format__c) +
            row('Paid', r.Amount__c == null || r.Amount__c == 0 ? 'Free' : money(r.Amount__c)) + '</table>';
    }

    private static String sessionList(Assemvo_Registration__c r) {
        if (r.Session_Registrations__r.isEmpty()) {
            return '';
        }
        String s = '<p><b>Your sessions</b></p><ul>';
        for (Assemvo_Session_Registration__c sr : r.Session_Registrations__r) {
            s += '<li>' + esc(fmt(sr.Session__r.Start__c)) + ': ' + esc(sr.Session__r.Name) + (String.isNotBlank(sr.Session__r.Room__c) ? ' (' + esc(sr.Session__r.Room__c) + ')' : '') + '</li>';
        }
        return s + '</ul>';
    }

    private static Messaging.EmailFileAttachment calendar(Assemvo_Registration__c r) {
        String ics = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//Assemvo//Events//EN\r\nMETHOD:PUBLISH\r\n';
        if (!r.Session_Registrations__r.isEmpty()) {
            for (Assemvo_Session_Registration__c sr : r.Session_Registrations__r) {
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
        return 'BEGIN:VEVENT\r\nUID:' + uid + '@assemvo\r\nDTSTAMP:' + ical(System.now()) + '\r\nDTSTART:' + ical(startDt) +
            '\r\nDTEND:' + ical(e) + '\r\nSUMMARY:' + icsText(summary) + '\r\nLOCATION:' + icsText(location) +
            '\r\nDESCRIPTION:' + icsText(link != null ? 'Join online: ' + link : '') + '\r\nEND:VEVENT\r\n';
    }

    private static String ical(Datetime d) {
        return d.formatGmt('yyyyMMdd\'T\'HHmmss\'Z\'');
    }

    private static String icsText(String s) {
        return s == null ? '' : s.replace('\\', '\\\\').replace(',', '\\,').replace(';', '\\;').replace('\n', '\\n');
    }

    private static Boolean batching = false;
    private static List<Messaging.SingleEmailMessage> queued = new List<Messaging.SingleEmailMessage>();

    /** Sends queued emails in groups of 100 (one sendEmail call each). */
    private static void flush() {
        batching = false;
        while (!queued.isEmpty()) {
            List<Messaging.SingleEmailMessage> chunk = new List<Messaging.SingleEmailMessage>();
            while (!queued.isEmpty() && chunk.size() < 100) {
                chunk.add(queued.remove(0));
            }
            try {
                Messaging.sendEmail(chunk, false);
                sentCount += chunk.size();
            } catch (Exception e) {
                System.debug(LoggingLevel.WARN, 'Assemvo emails not sent: ' + e.getMessage());
            }
        }
    }

    private static void send(String toAddress, String subject, String html, List<Messaging.EmailFileAttachment> atts) {
        try {
            Messaging.SingleEmailMessage m = new Messaging.SingleEmailMessage();
            m.setToAddresses(new List<String>{ toAddress });
            m.setSubject(subject);
            m.setHtmlBody(html);
            m.setSenderDisplayName(AssemvoConfig.senderName());
            m.setSaveAsActivity(false);
            if (atts != null && !atts.isEmpty()) {
                m.setFileAttachments(atts);
            }
            if (batching) {
                queued.add(m);
                return;
            }
            Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ m });
            sentCount++;
        } catch (Exception e) {
            System.debug(LoggingLevel.WARN, 'Assemvo email not sent: ' + e.getMessage());
        }
    }

    private static String baseUrl(String returnUrl) {
        if (String.isNotBlank(returnUrl)) {
            return returnUrl;
        }
        return String.isNotBlank(AssemvoConfig.siteUrl()) ? AssemvoConfig.siteUrl() : '';
    }

    private static String header(String title) {
        return '<div style="font-family:Arial,sans-serif;max-width:600px;color:#1d2733"><div style="background:#3b2a6b;color:#fff;padding:16px 20px;font-size:20px;font-weight:bold">' +
            esc(title) + '</div><div style="padding:16px 20px">';
    }

    private static String footer() {
        return '<p style="color:#888;font-size:12px;margin-top:24px">' + esc(AssemvoConfig.senderName()) + '</p></div></div>';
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
