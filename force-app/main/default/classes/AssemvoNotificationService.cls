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
        List<Messaging.EmailFileAttachment> files = new List<Messaging.EmailFileAttachment>{ calendar(r) };
        Messaging.EmailFileAttachment png = qrPng(r);
        if (png != null) {
            files.add(png);
        }
        send(r.Email__c, 'You are registered: ' + r.Event__r.Name + ' (' + r.Name + ')', confirmationHtml(r, manage), files);
    }

    /**
     * Thank-you email after registering, themed by topic: banner, booking details, the meeting
     * link for online attendance, and for in-person attendance the address with a Google Maps
     * QR code and the attendee's check-in QR code.
     */
    public static String confirmationHtml(Assemvo_Registration__c r, String manageUrl) {
        Assemvo_Event__c e = r.Event__r;
        AssemvoTheme.Theme t = AssemvoTheme.forEvent(e);
        Boolean online = e.Format__c == 'Online' || e.Format__c == 'Hybrid';
        Boolean inPerson = e.Format__c != 'Online';
        String maps = AssemvoTheme.mapsUrl(e);
        String content = eyebrow(t, 'Registration confirmed') +
            h1('Thank you, ' + r.First_Name__c + '!') +
            para('Your place at <b>' + esc(e.Name) + '</b> is confirmed. We look forward to seeing you.') +
            card(t, new List<String>{
                infoRow('Registration', esc(r.Name)),
                infoRow('Ticket', esc(r.Ticket_Type__r.Name)),
                infoRow('Date', esc(dateText(e.Start__c, e.End__c))),
                infoRow('Time', esc(timeText(e.Start__c, e.End__c))),
                infoRow('Where', esc(whereText(e))),
                ledByRow(e.Id),
                infoRow('Paid', r.Amount__c == null || r.Amount__c == 0 ? 'Free' : esc(money(r.Amount__c)))
            });
        if (online && String.isNotBlank(e.Online_Join_Link__c)) {
            content += h2(t, e.Format__c == 'Hybrid' ? 'Joining online instead?' : 'Join online') +
                para('Use this link at the start time. It works from anywhere, including outside the US.') +
                button(t, 'Join the meeting', e.Online_Join_Link__c) +
                small('Or paste this link into your browser: <a href="' + esc(e.Online_Join_Link__c) + '" style="color:' + t.color + '">' + esc(e.Online_Join_Link__c) + '</a>');
        }
        if (inPerson) {
            content += h2(t, 'Getting there') +
                para('<b>' + esc(e.Venue__c) + '</b>' + (String.isNotBlank(e.Address__c) && e.Address__c != e.Venue__c ? '<br/>' + esc(e.Address__c) : '')) +
                (maps != null ? button(t, 'Get directions', maps) : '') +
                qrPair(t, e, r);
        }
        content += sessionList(r) +
            '<p style="margin:22px 0 0;font-size:14px;line-height:22px">' +
            '<a href="' + esc(manageUrl) + '" style="color:' + t.color + ';font-weight:bold">View, change or cancel your booking</a>' +
            (e.Start__c != null ? ' &nbsp;&middot;&nbsp; <a href="' + esc(googleCalendar(e)) + '" style="color:' + t.color + ';font-weight:bold">Add to Google Calendar</a>' : '') +
            '</p>' + small('A calendar invite is attached. Keep this email: the booking link is personal to you.');
        return shell(t, AssemvoTheme.emailBanner(e, t), 'Your place at ' + e.Name + ' is confirmed.', content,
            'You are receiving this because you registered for ' + e.Name + '.');
    }

    /**
     * Directions QR (Google Maps) next to the attendee's check-in QR. Both are small PNG images
     * from AssemvoQrImage, so the email stays well under Gmail's clipping size.
     */
    private static String qrPair(AssemvoTheme.Theme t, Assemvo_Event__c e, Assemvo_Registration__c r) {
        List<String> cells = new List<String>();
        String place = AssemvoTheme.mapsPlace(e);
        if (place != null && place.length() <= 100) {
            String img = AssemvoQrImage.url('m', place.trim());
            if (img != null) {
                cells.add(qrCell(img, 'Scan for directions', 'Opens Google Maps'));
            }
        }
        if (String.isNotBlank(r.Check_In_Code__c)) {
            String img = AssemvoQrImage.url('c', r.Check_In_Code__c);
            String note = 'Show at the door. Code <b style="letter-spacing:2px">' + esc(r.Check_In_Code__c) + '</b>';
            cells.add(img != null ? qrCell(img, 'Your check-in pass', note) : '<td style="padding:16px;font-size:14px">' + note + '</td>');
        }
        if (cells.isEmpty()) {
            return '';
        }
        return '<table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="margin:18px 0 4px;background:' + t.accent +
            ';border-radius:12px"><tr>' + String.join(cells, '') + '</tr></table>';
    }

    private static String qrCell(String img, String title, String note) {
        return '<td align="center" valign="top" style="padding:16px 8px;width:50%">' +
            '<div style="font-size:14px;font-weight:bold;color:#1d2733;margin-bottom:8px">' + esc(title) + '</div>' +
            '<img src="' + esc(img) + '" width="150" height="150" alt="' + esc(title) + ' QR code" style="display:block;margin:0 auto;width:150px;height:150px;border:0;border-radius:8px;background:#ffffff"/>' +
            '<div style="font-size:12px;color:#5b6670;margin-top:8px;line-height:17px">' + note + '</div></td>';
    }

    /**
     * Invitation to register, themed by topic: banner, summary, key details, highlights and a
     * Register button that opens the event on the public site.
     */
    public static Integer sendInvitation(Id eventId, List<String> emails, String note) {
        Assemvo_Event__c e = loadEvent(eventId);
        String html = invitationHtml(e, note);
        batching = true;
        Integer n = 0;
        for (String addr : emails) {
            if (String.isNotBlank(addr)) {
                send(addr.trim(), 'You are invited: ' + e.Name, html, new List<Messaging.EmailFileAttachment>());
                n++;
            }
        }
        flush();
        return n;
    }

    public static String invitationHtml(Assemvo_Event__c e, String note) {
        AssemvoTheme.Theme t = AssemvoTheme.forEvent(e);
        String link = baseUrl(null) + '?view=event&id=' + e.Id;
        Boolean hasFree = false;
        Set<Decimal> paid = new Set<Decimal>();
        Decimal minPaid;
        for (Assemvo_Ticket_Type__c tt : e.Ticket_Types__r) {
            if (tt.Price__c == null || tt.Price__c == 0) {
                hasFree = true;
            } else {
                paid.add(tt.Price__c);
                minPaid = minPaid == null || tt.Price__c < minPaid ? tt.Price__c : minPaid;
            }
        }
        String paidText = minPaid == null ? null : (paid.size() > 1 ? 'from ' : '') + money(minPaid);
        String priceText = paidText == null ? 'Free' : (hasFree ? 'Free, or ' + paidText : paidText.capitalize());
        List<String> rows = new List<String>{
            infoRow('Date', esc(dateText(e.Start__c, e.End__c))),
            infoRow('Time', esc(timeText(e.Start__c, e.End__c))),
            infoRow('Where', esc(whereText(e))),
            ledByRow(e.Id),
            infoRow('Price', esc(priceText))
        };
        if (e.Capacity__c != null && e.Seats_Available__c != null && e.Seats_Available__c > 0 && e.Seats_Available__c <= 25) {
            rows.add(infoRow('Seats', '<b style="color:' + t.color + '">Only ' + e.Seats_Available__c.intValue() + ' left</b>'));
        }
        String content = eyebrow(t, 'You\'re invited') + h1(e.Name) +
            (String.isNotBlank(note) ? para(esc(note).replace('\n', '<br/>')) : '') +
            (String.isNotBlank(e.Summary__c) ? para(esc(e.Summary__c)) : '') +
            card(t, rows);
        if (!e.Sessions__r.isEmpty()) {
            String items = '';
            Integer i = 0;
            for (Assemvo_Session__c ss : e.Sessions__r) {
                if (i++ == 4) {
                    break;
                }
                items += '<tr><td valign="top" style="padding:4px 10px 4px 0;color:' + t.color + ';font-size:16px">&#9679;</td><td style="padding:4px 0;font-size:15px;line-height:21px">' + esc(ss.Name) + '</td></tr>';
            }
            content += h2(t, 'Highlights') + '<table role="presentation" cellpadding="0" cellspacing="0">' + items + '</table>' +
                (e.Sessions__r.size() > 4 ? small('And ' + (e.Sessions__r.size() - 4) + ' more sessions.') : '');
        }
        content += '<div style="height:10px"></div>' + button(t, 'Register now', link) +
            small('Seats are limited. If it is full, join the waitlist and you will be invited first when a seat opens.');
        return shell(t, AssemvoTheme.emailBanner(e, t), (String.isNotBlank(e.Summary__c) ? e.Summary__c : 'Join us for ' + e.Name).left(140), content,
            'You received this invitation from ' + AssemvoConfig.senderName() + '.');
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
        Map<Id, Assemvo_Event__c> events = new Map<Id, Assemvo_Event__c>();
        for (Assemvo_Waitlist_Entry__c w : [SELECT Id, First_Name__c, Email__c, Event__c, Event__r.Name, Session__r.Name FROM Assemvo_Waitlist_Entry__c WHERE Id IN :entryIds]) {
            if (!events.containsKey(w.Event__c)) {
                events.put(w.Event__c, loadEvent(w.Event__c));
            }
            Assemvo_Event__c e = events.get(w.Event__c);
            AssemvoTheme.Theme t = AssemvoTheme.forEvent(e);
            String link = base + '?view=event&id=' + w.Event__c;
            String what = w.Session__c != null ? w.Session__r.Name + ' (' + w.Event__r.Name + ')' : w.Event__r.Name;
            String content = eyebrow(t, 'Good news: a seat is open') + h1(what) +
                para('Hi ' + esc(w.First_Name__c) + ', a seat is now available. You are hearing first because you joined the waitlist.') +
                card(t, new List<String>{ infoRow('Date', esc(dateText(e.Start__c, e.End__c))), infoRow('Time', esc(timeText(e.Start__c, e.End__c))), infoRow('Where', esc(whereText(e))) }) +
                button(t, 'Book now', link) + small('Seats go to whoever books first, so do not wait too long.');
            send(w.Email__c, 'A seat is open: ' + w.Event__r.Name,
                shell(t, AssemvoTheme.emailBanner(e, t), 'A seat just opened for ' + what + '.', content, 'You are receiving this because you joined the waitlist.'),
                new List<Messaging.EmailFileAttachment>());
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

    /** "Led by" row naming the instructor or speakers (with credentials), or nothing when none are set. */
    private static String ledByRow(Id eventId) {
        String line = AssemvoSpeakers.leadLine(eventId, 3);
        return line == null ? '' : infoRow('Led by', esc(line));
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
                Event__c, Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Online_Join_Link__c, Event__r.Format__c,
                Event__r.Type__c, Event__r.Summary__c, Event__r.Theme__c, Event__r.Address__c, Event__r.Image_URL__c,
                (SELECT Session__r.Name, Session__r.Start__c, Session__r.End__c, Session__r.Room__c, Session__r.Online_Join_Link__c
                 FROM Session_Registrations__r WHERE Status__c = 'Confirmed' ORDER BY Session__r.Start__c)
            FROM Assemvo_Registration__c WHERE Id = :regId
        ];
    }

    private static Assemvo_Event__c loadEvent(Id eventId) {
        return [
            SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Summary__c, Theme__c, Image_URL__c, Online_Join_Link__c,
                Capacity__c, Seats_Available__c,
                (SELECT Name FROM Sessions__r ORDER BY Start__c, Name), (SELECT Price__c FROM Ticket_Types__r WHERE Active__c = true)
            FROM Assemvo_Event__c WHERE Id = :eventId
        ];
    }

    // ---------- themed layout (table based, inline styles: works in Gmail, Outlook and Apple Mail) ----------

    private static String shell(AssemvoTheme.Theme t, String banner, String preheader, String content, String why) {
        return '<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width, initial-scale=1"></head>' +
            '<body style="margin:0;padding:0;background:#f2f3f7">' +
            '<div style="display:none;max-height:0;overflow:hidden;opacity:0;color:#f2f3f7">' + esc(preheader) + '</div>' +
            '<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f2f3f7"><tr><td align="center" style="padding:24px 10px">' +
            '<table role="presentation" width="600" cellpadding="0" cellspacing="0" style="width:100%;max-width:600px;background:#ffffff;border-radius:14px;overflow:hidden;font-family:Arial,Helvetica,sans-serif;color:#1d2733">' +
            (banner != null ? '<tr><td style="line-height:0;font-size:0"><img src="' + esc(banner) + '" width="600" alt="' + esc(t.label) + '" style="display:block;width:100%;max-width:600px;height:auto;border:0"/></td></tr>' : '') +
            '<tr><td style="height:6px;line-height:6px;font-size:0;background:' + t.color + '">&nbsp;</td></tr>' +
            '<tr><td style="padding:28px 30px 6px">' + content + '</td></tr>' +
            '<tr><td style="padding:18px 30px 26px;color:#8a94a0;font-size:12px;line-height:18px;border-top:1px solid #eceef2">' +
            '<b style="color:#5b6670">' + esc(AssemvoConfig.senderName()) + '</b><br/>' + esc(why) + '</td></tr>' +
            '</table></td></tr></table></body></html>';
    }

    private static String eyebrow(AssemvoTheme.Theme t, String text) {
        return '<div style="font-size:12px;font-weight:bold;letter-spacing:2px;text-transform:uppercase;color:' + t.color + '">' + esc(text) + '</div>';
    }

    private static String h1(String text) {
        return '<h1 style="margin:8px 0 12px;font-size:26px;line-height:32px;color:#1d2733">' + esc(text) + '</h1>';
    }

    private static String h2(AssemvoTheme.Theme t, String text) {
        return '<h2 style="margin:26px 0 8px;font-size:18px;line-height:24px;color:' + t.color + '">' + esc(text) + '</h2>';
    }

    private static String para(String html) {
        return '<p style="margin:0 0 14px;font-size:15px;line-height:23px;color:#3b4652">' + html + '</p>';
    }

    private static String small(String html) {
        return '<p style="margin:10px 0 0;font-size:12px;line-height:18px;color:#5b6670;word-break:break-word">' + html + '</p>';
    }

    private static String button(AssemvoTheme.Theme t, String label, String url) {
        return '<table role="presentation" cellpadding="0" cellspacing="0" style="margin:6px 0 4px"><tr><td style="background:' + t.color +
            ';border-radius:8px"><a href="' + esc(url) + '" style="display:inline-block;padding:14px 30px;color:#ffffff;font-size:16px;font-weight:bold;text-decoration:none;border-radius:8px">' +
            esc(label) + '</a></td></tr></table>';
    }

    private static String card(AssemvoTheme.Theme t, List<String> rows) {
        return '<table role="presentation" cellpadding="0" cellspacing="0" width="100%" style="background:' + t.accent +
            ';border-radius:12px;margin:6px 0 4px"><tr><td style="padding:14px 18px"><table role="presentation" cellpadding="0" cellspacing="0" width="100%">' +
            String.join(rows, '') + '</table></td></tr></table>';
    }

    private static String infoRow(String k, String vHtml) {
        return '<tr><td valign="top" style="padding:5px 14px 5px 0;width:96px;font-size:12px;font-weight:bold;letter-spacing:1px;text-transform:uppercase;color:#5b6670">' +
            esc(k) + '</td><td style="padding:5px 0;font-size:15px;line-height:21px;color:#1d2733">' + vHtml + '</td></tr>';
    }

    private static String dateText(Datetime s, Datetime e) {
        if (s == null) {
            return 'To be announced';
        }
        String tz = AssemvoConfig.timeZone();
        String d = s.format('EEEE, MMMM d, yyyy', tz);
        return e != null && e.format('yyyyMMdd', tz) != s.format('yyyyMMdd', tz) ? d + ' to ' + e.format('EEEE, MMMM d, yyyy', tz) : d;
    }

    private static String timeText(Datetime s, Datetime e) {
        if (s == null) {
            return 'To be announced';
        }
        String tz = AssemvoConfig.timeZone();
        return s.format('h:mm a', tz) + (e != null ? ' to ' + e.format('h:mm a', tz) : '') + ' ' + s.format('z', tz);
    }

    private static String whereText(Assemvo_Event__c e) {
        if (e.Format__c == 'Online') {
            return 'Online (join from anywhere)';
        }
        String v = String.isNotBlank(e.Venue__c) ? e.Venue__c : 'Venue to be announced';
        return e.Format__c == 'Hybrid' ? v + ', or join online' : v;
    }

    private static String googleCalendar(Assemvo_Event__c e) {
        Datetime en = e.End__c != null ? e.End__c : e.Start__c.addHours(1);
        String loc = e.Format__c == 'Online' ? 'Online' : (String.isNotBlank(e.Address__c) ? e.Address__c : e.Venue__c);
        return 'https://calendar.google.com/calendar/render?action=TEMPLATE&text=' + EncodingUtil.urlEncode(e.Name, 'UTF-8') +
            '&dates=' + ical(e.Start__c) + '/' + ical(en) + '&location=' + EncodingUtil.urlEncode(loc == null ? '' : loc, 'UTF-8') +
            '&details=' + EncodingUtil.urlEncode(e.Online_Join_Link__c != null ? 'Join online: ' + e.Online_Join_Link__c : '', 'UTF-8');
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
        String s = '<p style="margin:22px 0 6px;font-size:15px;font-weight:bold">Your sessions</p><table role="presentation" cellpadding="0" cellspacing="0">';
        for (Assemvo_Session_Registration__c sr : r.Session_Registrations__r) {
            s += '<tr><td valign="top" style="padding:4px 12px 4px 0;font-size:13px;color:#5b6670;white-space:nowrap">' + esc(fmt(sr.Session__r.Start__c)) +
                '</td><td style="padding:4px 0;font-size:14px;line-height:20px">' + esc(sr.Session__r.Name) + (String.isNotBlank(sr.Session__r.Room__c) ? ' <span style="color:#5b6670">(' + esc(sr.Session__r.Room__c) + ')</span>' : '') + '</td></tr>';
        }
        return s + '</table>';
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
        return d == null ? '' : d.format('EEE d MMM yyyy, h:mm a z', AssemvoConfig.timeZone());
    }

    private static String money(Decimal d) {
        String s = d.setScale(2).format();
        if (!s.contains('.')) {
            s += '.00';
        } else if (s.substringAfterLast('.').length() == 1) {
            s += '0';
        }
        return '$' + s;
    }

    private static String esc(String s) {
        return s == null ? '' : s.escapeHtml4();
    }
}
