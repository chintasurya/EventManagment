/**
 * AI Studio: turns the org's own booking history into suggestions staff can act on in one click.
 *
 *  - Health calendar: upcoming awareness days (World Cancer Day, World Health Day...) with an
 *    event idea sized from past demand for the same topic, and whether one is already planned.
 *  - Demand radar: sold-out events and sessions with waitlists (open a repeat date or overflow
 *    room and invite the waitlist first), events on pace to sell out, low-fill events with a
 *    look-alike audience, and expected no-shows.
 *  - Topic interest: which topics fill fastest and build the longest waitlists.
 *
 * Scoring is transparent and rule based (every suggestion lists its reasons). Copywriting uses
 * Salesforce Prompt Builder (AssemvoPromptBuilder), then a Claude API key if one is saved
 * (AssemvoClaudeClient), then built-in templates.
 */
public with sharing class AssemvoAiService {
    public class AiException extends Exception {}

    public static final List<List<String>> TOPICS = new List<List<String>>{
        new List<String>{ 'Cancer care', 'cancer,oncology,survivor,tumor,chemo,mammogram,breast' },
        new List<String>{ 'Heart health', 'heart,cardiac,cardio,cpr,cholesterol,blood pressure,stroke' },
        new List<String>{ 'Diabetes', 'diabetes,glucose,insulin,prediabetes' },
        new List<String>{ 'Mental health', 'mental,mindfulness,anxiety,stress,resilience,depression,suicide' },
        new List<String>{ 'Maternity and newborn', 'prenatal,breastfeeding,baby,newborn,maternity,childbirth,lactation' },
        new List<String>{ 'Nutrition and cooking', 'cooking,nutrition,diet,healthy eating,chef' },
        new List<String>{ 'Nursing and workforce', 'nurse,nursing,leadership' },
        new List<String>{ 'AI and digital health', 'ai,artificial intelligence,machine learning,digital health,generative' },
        new List<String>{ 'Pediatrics', 'pediatric,child,kids,asthma,teen' },
        new List<String>{ 'Caregiving and dementia', 'caregiver,dementia,alzheimer,memory' },
        new List<String>{ 'Community wellness', 'wellness,health fair,screening,community,blood drive,donor' }
    };

    // ---------- data snapshot ----------

    private class Stats {
        public Integer events = 0;
        public Integer registered = 0;
        public Decimal capacity = 0;
        public Integer waitlist = 0;
        public Integer doneRegistered = 0;
        public Integer doneAttended = 0;
        public Decimal fill() { return capacity > 0 ? registered / capacity : null; }
        public Decimal attendance() { return doneRegistered > 0 ? Decimal.valueOf(doneAttended) / doneRegistered : null; }
        public Decimal waitlistPerEvent() { return events > 0 ? Decimal.valueOf(waitlist) / events : 0; }
        public Decimal avgRegistered() { return events > 0 ? Decimal.valueOf(registered) / events : 0; }
    }

    private Datetime now = System.now();
    private Date today = Date.today();
    private List<Assemvo_Event__c> events;
    private Map<Id, Integer> registered = new Map<Id, Integer>();
    private Map<Id, Integer> attended = new Map<Id, Integer>();
    private Map<Id, Integer> recent = new Map<Id, Integer>();
    private Map<Id, Integer> waiting = new Map<Id, Integer>();
    private Map<Id, String> phases = new Map<Id, String>();

    public AssemvoAiService() {
        events = [
            SELECT Id, Name, Type__c, Format__c, Status__c, Start__c, End__c, Capacity__c, Seats_Taken__c, Seats_Held__c,
                Summary__c, Waitlist_Enabled__c
            FROM Assemvo_Event__c WHERE Start__c != null AND Status__c != 'Cancelled' ORDER BY Start__c LIMIT 2000
        ];
        Set<Id> ids = new Map<Id, Assemvo_Event__c>(events).keySet();
        Datetime weekAgo = now.addDays(-7);
        for (AggregateResult ar : [SELECT Event__c e, COUNT(Id) c FROM Assemvo_Registration__c WHERE Event__c IN :ids AND Status__c = 'Confirmed' GROUP BY Event__c]) {
            registered.put((Id) ar.get('e'), (Integer) ar.get('c'));
        }
        for (AggregateResult ar : [SELECT Event__c e, COUNT(Id) c FROM Assemvo_Registration__c WHERE Event__c IN :ids AND Status__c = 'Confirmed' AND Attended__c = true GROUP BY Event__c]) {
            attended.put((Id) ar.get('e'), (Integer) ar.get('c'));
        }
        for (AggregateResult ar : [SELECT Event__c e, COUNT(Id) c FROM Assemvo_Registration__c WHERE Event__c IN :ids AND Status__c = 'Confirmed' AND Confirmed_At__c >= :weekAgo GROUP BY Event__c]) {
            recent.put((Id) ar.get('e'), (Integer) ar.get('c'));
        }
        for (AggregateResult ar : [SELECT Event__c e, COUNT(Id) c FROM Assemvo_Waitlist_Entry__c WHERE Event__c IN :ids AND Status__c = 'Waiting' GROUP BY Event__c]) {
            waiting.put((Id) ar.get('e'), (Integer) ar.get('c'));
        }
        for (Assemvo_Event__c e : events) {
            phases.put(e.Id, AssemvoLifecycleService.phase(e, now));
        }
    }

    private Integer n(Map<Id, Integer> m, Id k) {
        return m.containsKey(k) ? m.get(k) : 0;
    }

    private Stats statsFor(List<String> keywords, Id excludeId) {
        Stats s = new Stats();
        for (Assemvo_Event__c e : events) {
            String ph = phases.get(e.Id);
            if (e.Id == excludeId || ph == 'Draft' || !matches(e.Name + ' ' + (e.Summary__c == null ? '' : e.Summary__c), keywords)) {
                continue;
            }
            s.events++;
            s.registered += n(registered, e.Id);
            s.capacity += e.Capacity__c == null ? 0 : e.Capacity__c;
            s.waitlist += n(waiting, e.Id);
            if (ph == 'Completed') {
                s.doneRegistered += n(registered, e.Id);
                s.doneAttended += n(attended, e.Id);
            }
        }
        return s;
    }

    /** Whole-word match for short keywords ("ai"), prefix match for longer ones ("cancer" matches "cancers"). */
    public static Boolean matches(String text, List<String> keywords) {
        String norm = ' ' + (text == null ? '' : text.toLowerCase().replaceAll('[^a-z0-9]+', ' ')) + ' ';
        for (String kw : keywords) {
            String k = kw.toLowerCase().replaceAll('[^a-z0-9]+', ' ').trim();
            if (String.isBlank(k)) {
                continue;
            }
            if (k.length() >= 4 ? norm.contains(' ' + k) : norm.contains(' ' + k + ' ')) {
                return true;
            }
        }
        return false;
    }

    private static List<String> topicKeywords(String topic) {
        for (List<String> t : TOPICS) {
            if (t[0] == topic) {
                return t[1].split(',');
            }
        }
        return new List<String>();
    }

    private static String topicOf(Assemvo_Event__c e) {
        for (List<String> t : TOPICS) {
            if (matches(e.Name + ' ' + (e.Summary__c == null ? '' : e.Summary__c), t[1].split(','))) {
                return t[0];
            }
        }
        return null;
    }

    private static String plural(String type) {
        return type == 'Class' ? 'classes' : (type == 'Conference' ? 'conferences' : 'events');
    }

    private static Integer pct(Decimal d) {
        return d == null ? null : (d * 100).setScale(0, RoundingMode.HALF_UP).intValue();
    }

    private static String fmt(Date d) {
        return Datetime.newInstance(d, Time.newInstance(12, 0, 0, 0)).format('EEE d MMM yyyy');
    }

    // ---------- insights ----------

    public Map<String, Object> insights() {
        List<Map<String, Object>> calendar = calendar();
        List<Map<String, Object>> radar = radar();
        List<Map<String, Object>> topics = topics();
        return new Map<String, Object>{
            'generatedAt' => now,
            'briefing' => briefing(calendar, radar, topics),
            'calendar' => calendar,
            'radar' => radar,
            'topics' => topics,
            'claude' => AssemvoClaudeClient.activeConfig() != null,
            'model' => AssemvoClaudeClient.model(AssemvoClaudeClient.activeConfig()),
            'writer' => AssemvoPromptBuilder.SOURCE
        };
    }

    public List<Map<String, Object>> calendar() {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (AssemvoHealthCalendar.Observance x : AssemvoHealthCalendar.all()) {
            Date d = AssemvoHealthCalendar.nextDate(x, today);
            Integer days = today.daysBetween(d);
            if (days > 200) {
                continue;
            }
            out.add(suggestion(x, d, days));
        }
        out.sort(new ScoreSort());
        return out;
    }

    private Map<String, Object> suggestion(AssemvoHealthCalendar.Observance x, Date d, Integer days) {
        Stats s = statsFor(x.keywords, null);
        List<String> reasons = new List<String>();
        String timing;
        Decimal lead;
        if (days < 14) {
            timing = 'Short notice';
            lead = 0.25;
        } else if (days < 30) {
            timing = 'Plan this week';
            lead = 0.7;
        } else if (days <= 120) {
            timing = 'Ideal lead time';
            lead = 1;
        } else {
            timing = 'Early';
            lead = 0.75;
        }
        reasons.add(x.name + ' is on ' + fmt(d) + ' (' + days + ' day' + (days == 1 ? '' : 's') + ' away). '
            + (days < 14 ? 'Keep it simple: an online session is easiest to fill at short notice.'
                : (days <= 120 ? 'Enough time to book speakers and promote.' : 'Pencil it in now and open registration later.')));

        Decimal demand = 0.5;
        Integer capacity = x.capacity;
        if (s.events > 0) {
            Decimal fill = s.fill();
            Decimal wl = s.waitlistPerEvent();
            demand = 0.6 * (fill == null ? 0.5 : Math.min(fill, 1)) + 0.4 * Math.min(wl / 8, 1);
            String line = 'Similar past events: ' + s.events + ', ' + (fill == null ? '' : pct(fill) + '% full on average, ')
                + s.waitlist + ' people on waitlists';
            if (s.attendance() != null) {
                line += ', ' + pct(s.attendance()) + '% showed up';
            }
            reasons.add(line + '.');
            if (fill != null && fill >= 0.85) {
                Integer wanted = ((s.avgRegistered() + wl) * 1.1 / 10).round(System.RoundingMode.CEILING).intValue() * 10;
                if (wanted > capacity) {
                    capacity = wanted;
                    reasons.add('Demand ran ahead of capacity, so the suggested capacity is ' + capacity + '.');
                }
            }
        } else {
            reasons.add('No past events on this topic yet: a chance to reach a new audience.');
        }

        Map<String, Object> planned;
        for (Assemvo_Event__c e : events) {
            if (e.Start__c != null && Math.abs(d.daysBetween(e.Start__c.date())) <= 14
                    && matches(e.Name + ' ' + (e.Summary__c == null ? '' : e.Summary__c), x.keywords)) {
                planned = new Map<String, Object>{ 'id' => e.Id, 'name' => e.Name, 'status' => e.Status__c };
                reasons.add('Already planned: ' + e.Name + ' (' + e.Status__c + ').');
                break;
            }
        }
        Integer score = (100 * (0.55 * demand + 0.45 * lead)).round().intValue();
        if (planned != null) {
            score = Math.max(score - 45, 5);
        }
        Datetime start = Datetime.newInstance(d, Time.newInstance(x.startHour, 0, 0, 0));
        return new Map<String, Object>{
            'key' => x.key, 'observance' => x.name, 'date' => d, 'daysAway' => days, 'period' => x.period, 'timing' => timing,
            'title' => x.title, 'type' => x.type, 'format' => x.format, 'start' => start, 'end' => start.addHours(x.hours),
            'capacity' => capacity, 'price' => x.price, 'summary' => x.summary, 'sessions' => x.sessions, 'color' => x.color,
            'score' => score, 'reasons' => reasons, 'planned' => planned
        };
    }

    public List<Map<String, Object>> radar() {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        Map<String, Decimal> showRate = showRates();
        List<Assemvo_Event__c> upcoming = new List<Assemvo_Event__c>();
        for (Assemvo_Event__c e : events) {
            if (e.Status__c == 'Published' && phases.get(e.Id) == 'Upcoming') {
                upcoming.add(e);
            }
        }
        Map<Id, List<Assemvo_Session__c>> fullSessions = new Map<Id, List<Assemvo_Session__c>>();
        Map<Id, Integer> sessionWaiting = new Map<Id, Integer>();
        for (AggregateResult ar : [SELECT Session__c s, COUNT(Id) c FROM Assemvo_Waitlist_Entry__c WHERE Event__c IN :upcoming AND Session__c != null AND Status__c = 'Waiting' GROUP BY Session__c]) {
            sessionWaiting.put((Id) ar.get('s'), (Integer) ar.get('c'));
        }
        for (Assemvo_Session__c s : [
            SELECT Id, Name, Event__c, Capacity__c, Seats_Taken__c, Seats_Held__c FROM Assemvo_Session__c
            WHERE Event__c IN :upcoming AND Capacity__c > 0 ORDER BY Start__c
        ]) {
            if (AssemvoRegistrationService.available(s.Capacity__c, s.Seats_Taken__c, s.Seats_Held__c) <= 0) {
                if (!fullSessions.containsKey(s.Event__c)) {
                    fullSessions.put(s.Event__c, new List<Assemvo_Session__c>());
                }
                fullSessions.get(s.Event__c).add(s);
            }
        }

        for (Assemvo_Event__c e : upcoming) {
            // Seats taken also covers bookings made outside Assemvo (imported or entered by staff).
            Integer reg = Math.max(n(registered, e.Id), e.Seats_Taken__c == null ? 0 : e.Seats_Taken__c.intValue());
            Integer wl = n(waiting, e.Id);
            Integer days = today.daysBetween(e.Start__c.date());
            Decimal cap = e.Capacity__c;
            Decimal avail = cap == null ? null : AssemvoRegistrationService.available(cap, e.Seats_Taken__c, e.Seats_Held__c);
            Decimal fill = cap == null || cap == 0 ? null : reg / cap;
            Integer velocity = n(recent, e.Id);
            Map<String, Object> metrics = new Map<String, Object>{ 'registered' => reg, 'capacity' => cap, 'fill' => pct(fill),
                'waitlist' => wl, 'last7' => velocity, 'daysAway' => days };

            if (avail != null && avail <= 0) {
                Integer over = cap > 0 ? pct(wl / cap) : 0;
                out.add(signal(e, 'SOLD_OUT', wl > 0 ? 3 : 2, wl > 0 ? 'Sold out with ' + wl + ' waiting' : 'Sold out',
                    wl > 0 ? 'Demand is ' + over + '% above capacity. Open a repeat date: the agenda and tickets are copied and the ' + wl
                        + ' people on the waitlist are invited before anyone else.'
                        : (e.Waitlist_Enabled__c ? 'Nobody is waiting yet. Share the waitlist link to measure demand for another date.'
                            : 'The waitlist is off, so demand beyond capacity is invisible. Turn the waitlist on for this event.'),
                    wl > 0 ? 'REPEAT' : null, wl > 0 ? 'Open repeat date and invite waitlist' : null, metrics, null));
            } else if (avail != null && velocity > 0 && days > 0) {
                Decimal perDay = velocity / 7.0;
                Integer daysToSellOut = (avail / perDay).round(System.RoundingMode.CEILING).intValue();
                if (daysToSellOut < days) {
                    metrics.put('daysToSellOut', daysToSellOut);
                    out.add(signal(e, 'FAST', 2, 'On pace to sell out in about ' + daysToSellOut + ' day' + (daysToSellOut == 1 ? '' : 's'),
                        velocity + ' bookings in the last 7 days and ' + avail.intValue() + ' seats left, ' + days
                            + ' days before the event. Plan a second date now, or raise capacity if the room allows.',
                        'REPEAT', 'Plan a second date', metrics, null));
                }
            }
            for (Assemvo_Session__c s : fullSessions.containsKey(e.Id) ? fullSessions.get(e.Id) : new List<Assemvo_Session__c>()) {
                Integer sw = sessionWaiting.containsKey(s.Id) ? sessionWaiting.get(s.Id) : 0;
                out.add(signal(e, 'SESSION_FULL', sw > 0 ? 3 : 1, '"' + s.Name + '" is full' + (sw > 0 ? ' with ' + sw + ' waiting' : ''),
                    'Add an overflow room at the same time: the session is copied with its speakers' + (sw > 0 ? ' and the ' + sw + ' people waiting are invited' : '') + '.',
                    'OVERFLOW', 'Add overflow session', metrics, s.Id));
            }
            if (fill != null && fill < 0.5 && days <= 21 && days >= 0) {
                String topic = topicOf(e);
                Integer audience = topic == null ? 0 : lookalikeAudience(e, topicKeywords(topic));
                out.add(signal(e, 'LOW_FILL', 2, 'Only ' + pct(fill) + '% full with ' + days + ' day' + (days == 1 ? '' : 's') + ' to go',
                    (audience > 0 ? audience + ' people who booked similar ' + topic.toLowerCase() + ' events are not registered yet. ' : '')
                        + 'Draft a promotion with AI and send it to past attendees, or move to a smaller room.',
                    'PROMOTE', 'Write promotion', metrics, null));
            }
            if (days <= 14 && reg > 0) {
                Decimal rate = showRate.containsKey(e.Type__c) ? showRate.get(e.Type__c) : showRate.get('*');
                Boolean assumed = rate == null;
                rate = assumed ? 0.8 : rate;
                Integer expected = (reg * rate).round().intValue();
                if (reg - expected >= 2) {
                    metrics.put('expected', expected);
                    out.add(signal(e, 'NO_SHOW', 1, 'Expect about ' + expected + ' of ' + reg + ' to attend',
                        (assumed ? 'No attendance history yet, so 80% is assumed. ' : 'Past ' + plural(e.Type__c) + ' averaged ' + pct(rate) + '% attendance. ') + 'Send a reminder two days before'
                            + (wl > 0 ? ', and consider releasing ' + Math.min(reg - expected, wl) + ' extra seats to the waitlist.' : '.'),
                        null, null, metrics, null));
                }
            }
        }
        out.sort(new SeveritySort());
        return out;
    }

    private Map<String, Object> signal(Assemvo_Event__c e, String kind, Integer severity, String headline, String detail,
            String action, String actionLabel, Map<String, Object> metrics, Id sessionId) {
        return new Map<String, Object>{
            'id' => e.Id + ':' + kind + (sessionId == null ? '' : ':' + sessionId), 'eventId' => e.Id, 'eventName' => e.Name,
            'start' => e.Start__c, 'kind' => kind, 'severity' => severity, 'headline' => headline, 'detail' => detail,
            'action' => action, 'actionLabel' => actionLabel, 'metrics' => metrics, 'sessionId' => sessionId
        };
    }

    /** Attendance rate of completed events by type ('*' = all types). */
    private Map<String, Decimal> showRates() {
        Map<String, Integer[]> sums = new Map<String, Integer[]>();
        for (Assemvo_Event__c e : events) {
            if (phases.get(e.Id) != 'Completed' || n(registered, e.Id) == 0) {
                continue;
            }
            for (String k : new List<String>{ e.Type__c == null ? 'Event' : e.Type__c, '*' }) {
                if (!sums.containsKey(k)) {
                    sums.put(k, new Integer[]{ 0, 0 });
                }
                sums.get(k)[0] += n(registered, e.Id);
                sums.get(k)[1] += n(attended, e.Id);
            }
        }
        Map<String, Decimal> rates = new Map<String, Decimal>();
        for (String k : sums.keySet()) {
            rates.put(k, Decimal.valueOf(sums.get(k)[1]) / sums.get(k)[0]);
        }
        return rates;
    }

    /** People who booked other events on the same topic and are not booked on this one. */
    private Integer lookalikeAudience(Assemvo_Event__c target, List<String> keywords) {
        Set<Id> similar = new Set<Id>();
        for (Assemvo_Event__c e : events) {
            if (e.Id != target.Id && matches(e.Name + ' ' + (e.Summary__c == null ? '' : e.Summary__c), keywords)) {
                similar.add(e.Id);
            }
        }
        if (similar.isEmpty()) {
            return 0;
        }
        Set<String> emails = new Set<String>();
        for (Assemvo_Registration__c r : [SELECT Email__c FROM Assemvo_Registration__c WHERE Event__c IN :similar AND Status__c = 'Confirmed' LIMIT 5000]) {
            emails.add(r.Email__c);
        }
        for (Assemvo_Registration__c r : [SELECT Email__c FROM Assemvo_Registration__c WHERE Event__c = :target.Id AND Status__c = 'Confirmed' LIMIT 5000]) {
            emails.remove(r.Email__c);
        }
        return emails.size();
    }

    public List<Map<String, Object>> topics() {
        List<Map<String, Object>> out = new List<Map<String, Object>>();
        for (List<String> t : TOPICS) {
            Stats s = statsFor(t[1].split(','), null);
            if (s.events == 0) {
                continue;
            }
            Decimal fill = s.fill();
            Decimal att = s.attendance();
            Integer score = (60 * (fill == null ? 0.5 : Math.min(fill, 1)) + 25 * Math.min(s.waitlistPerEvent() / 8, 1)
                + 15 * (att == null ? 0.7 : att)).round().intValue();
            out.add(new Map<String, Object>{ 'topic' => t[0], 'events' => s.events, 'registered' => s.registered, 'fill' => pct(fill),
                'waitlist' => s.waitlist, 'attendance' => pct(att), 'score' => score });
        }
        out.sort(new ScoreSort());
        return out;
    }

    /**
     * Today's briefing written by Prompt Builder from the same facts the rules use. Falls back to
     * the rule-based lines (with the reason) when Prompt Builder is not available.
     */
    public Map<String, Object> aiBriefing() {
        List<Map<String, Object>> calendar = calendar();
        List<Map<String, Object>> radar = radar();
        List<Map<String, Object>> topics = topics();
        List<String> rules = briefing(calendar, radar, topics);
        List<Object> signals = new List<Object>();
        for (Map<String, Object> s : radar) {
            if (signals.size() == 8) {
                break;
            }
            Datetime st = (Datetime) s.get('start');
            signals.add(new Map<String, Object>{ 'kind' => s.get('kind'), 'event' => s.get('eventName'),
                'eventDate' => st == null ? null : st.format('EEE d MMM yyyy'), 'signal' => s.get('headline'), 'detail' => s.get('detail'),
                'suggestedAction' => s.get('actionLabel'), 'metrics' => s.get('metrics') });
        }
        List<Object> interest = new List<Object>();
        for (Map<String, Object> t : topics) {
            if (interest.size() == 3) {
                break;
            }
            interest.add(new Map<String, Object>{ 'topic' => t.get('topic'), 'averageFillPercent' => t.get('fill'),
                'onWaitlists' => t.get('waitlist'), 'attendancePercent' => t.get('attendance') });
        }
        List<Object> ideas = new List<Object>();
        for (Map<String, Object> c : calendar) {
            if (ideas.size() < 3 && c.get('planned') == null && (Integer) c.get('daysAway') <= 120) {
                ideas.add(new Map<String, Object>{ 'observance' => c.get('observance'), 'daysAway' => c.get('daysAway'), 'suggestedEvent' => c.get('title') });
            }
        }
        Map<String, Object> facts = new Map<String, Object>{ 'today' => today.format(), 'demandSignals' => signals,
            'topicInterest' => interest, 'upcomingObservancesWithNothingPlanned' => ideas, 'ruleSummary' => rules };
        try {
            return AssemvoPromptBuilder.generateBriefing(facts);
        } catch (AssemvoPromptBuilder.PromptBuilderException e) {
            return new Map<String, Object>{ 'source' => 'Rules', 'points' => rules, 'notice' => e.getMessage() };
        }
    }

    private List<String> briefing(List<Map<String, Object>> calendar, List<Map<String, Object>> radar, List<Map<String, Object>> topics) {
        List<String> lines = new List<String>();
        Integer soldOut = 0, waitingTotal = 0, fast = 0, low = 0, noShows = 0;
        for (Map<String, Object> s : radar) {
            String k = (String) s.get('kind');
            Map<String, Object> m = (Map<String, Object>) s.get('metrics');
            if (k == 'SOLD_OUT') {
                soldOut++;
                waitingTotal += (Integer) m.get('waitlist');
            } else if (k == 'FAST') {
                fast++;
            } else if (k == 'LOW_FILL') {
                low++;
            } else if (k == 'NO_SHOW') {
                noShows += (Integer) m.get('registered') - (Integer) m.get('expected');
            }
        }
        if (soldOut > 0) {
            lines.add(soldOut + ' event' + (soldOut == 1 ? ' is' : 's are') + ' sold out with ' + waitingTotal + ' people waiting. A repeat date could fill straight from the waitlist.');
        }
        if (fast > 0) {
            lines.add(fast + ' event' + (fast == 1 ? ' is' : 's are') + ' on pace to sell out before the day.');
        }
        if (low > 0) {
            lines.add(low + ' event' + (low == 1 ? ' needs' : 's need') + ' promotion: under half full within three weeks of the date.');
        }
        if (noShows > 0) {
            lines.add('About ' + noShows + ' no-shows are expected over the next two weeks. Reminders and waitlist releases can recover those seats.');
        }
        if (!topics.isEmpty()) {
            Map<String, Object> t = topics[0];
            lines.add('Highest interest: ' + t.get('topic') + ' (' + (t.get('fill') == null ? '' : t.get('fill') + '% average fill, ') + t.get('waitlist') + ' on waitlists).');
        }
        for (Map<String, Object> c : calendar) {
            if (c.get('planned') == null && (Integer) c.get('daysAway') >= 21) {
                lines.add('Next opportunity: ' + c.get('observance') + ' in ' + c.get('daysAway') + ' days, with nothing planned yet. Suggested: "' + c.get('title') + '".');
                break;
            }
        }
        if (lines.isEmpty()) {
            lines.add('All quiet: no sold-out, low-fill or no-show risks right now.');
        }
        return lines;
    }

    private class ScoreSort implements System.Comparator<Map<String, Object>> {
        public Integer compare(Map<String, Object> a, Map<String, Object> b) {
            return (Integer) b.get('score') - (Integer) a.get('score');
        }
    }

    private class SeveritySort implements System.Comparator<Map<String, Object>> {
        public Integer compare(Map<String, Object> a, Map<String, Object> b) {
            Integer d = (Integer) b.get('severity') - (Integer) a.get('severity');
            if (d != 0) {
                return d;
            }
            return ((Datetime) a.get('start')).getTime() < ((Datetime) b.get('start')).getTime() ? -1 : 1;
        }
    }

    // ---------- one-click actions ----------

    /** Creates a draft event (with tickets and sessions) from a health calendar suggestion. */
    public Id createFromSuggestion(String key) {
        AssemvoHealthCalendar.Observance x = AssemvoHealthCalendar.byKey(key);
        if (x == null) {
            throw new AiException('Suggestion not found.');
        }
        Date d = AssemvoHealthCalendar.nextDate(x, today);
        Map<String, Object> s = suggestion(x, d, today.daysBetween(d));
        Datetime start = (Datetime) s.get('start');
        Datetime ends = (Datetime) s.get('end');
        Assemvo_Event__c e = new Assemvo_Event__c(Name = x.title, Type__c = x.type, Format__c = x.format, Status__c = 'Draft',
            Start__c = start, End__c = ends, Capacity__c = (Integer) s.get('capacity'), Summary__c = x.summary,
            Description__c = x.summary + '\n\nPlanned for ' + x.name + '. Created by AI Studio: review the details, speakers and venue before publishing.',
            Waitlist_Enabled__c = true, Business_Unit__c = 'AI Studio', Registration_Closes__c = start);
        insert as user e;
        List<Assemvo_Ticket_Type__c> tickets = new List<Assemvo_Ticket_Type__c>{
            new Assemvo_Ticket_Type__c(Event__c = e.Id, Name = x.price > 0 ? 'General admission' : 'Free registration', Price__c = x.price,
                Audience__c = 'Everyone', Active__c = true, Sort_Order__c = 1)
        };
        if (x.type == 'Conference') {
            tickets.add(new Assemvo_Ticket_Type__c(Event__c = e.Id, Name = 'Staff and students', Price__c = 0, Audience__c = 'Nurse and Allied Health', Active__c = true, Sort_Order__c = 2));
        }
        insert as user tickets;
        if (!x.sessions.isEmpty()) {
            List<Assemvo_Session__c> sessions = new List<Assemvo_Session__c>();
            Integer minutes = Math.max(30, (Integer) (start.getTime() == ends.getTime() ? 60 : (ends.getTime() - start.getTime()) / 60000 / x.sessions.size()));
            Datetime cursor = start;
            for (String name : x.sessions) {
                sessions.add(new Assemvo_Session__c(Event__c = e.Id, Name = name, Start__c = cursor, End__c = cursor.addMinutes(minutes)));
                cursor = cursor.addMinutes(minutes);
            }
            insert as user sessions;
        }
        return e.Id;
    }

    /**
     * Opens a repeat date for a sold-out event: copies tracks, sessions (with speakers) and
     * tickets a week later (or the next free week), moves everyone waiting to the new date and,
     * when it can be published straight away, invites them first.
     */
    public Map<String, Object> createRepeat(Id eventId, Boolean inviteWaitlist) {
        Assemvo_Event__c src = [
            SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Summary__c, Description__c, Image_URL__c, Capacity__c,
                Registration_Closes__c, Online_Join_Link__c, Waitlist_Enabled__c, Business_Unit__c, Payment_Gateway__c, Meeting_Id__c
            FROM Assemvo_Event__c WHERE Id = :eventId
        ];
        Integer shift = 7;
        while (src.Start__c.addDays(shift) <= now) {
            shift += 7;
        }
        Assemvo_Event__c copy = src.clone(false, true);
        copy.Name = (src.Name + ' (added date)').left(80);
        copy.Start__c = src.Start__c.addDays(shift);
        copy.End__c = src.End__c == null ? null : src.End__c.addDays(shift);
        copy.Registration_Closes__c = src.Registration_Closes__c == null ? null : src.Registration_Closes__c.addDays(shift);
        copy.Seats_Taken__c = 0;
        copy.Seats_Held__c = 0;
        copy.Meeting_Id__c = null;
        copy.No_Shows_Processed__c = false;
        if (src.Meeting_Id__c != null) {
            copy.Online_Join_Link__c = null;
        }
        Boolean needsMeeting = AssemvoMeetingService.isVirtual(copy) && String.isBlank(copy.Online_Join_Link__c)
            && AssemvoMeetingService.config() != null && AssemvoMeetingService.config().Active__c;
        copy.Status__c = needsMeeting ? 'Draft' : 'Published';
        insert as user copy;

        Map<Id, Id> trackMap = new Map<Id, Id>();
        List<Assemvo_Track__c> tracks = [SELECT Id, Name, Color__c FROM Assemvo_Track__c WHERE Event__c = :src.Id];
        List<Assemvo_Track__c> newTracks = new List<Assemvo_Track__c>();
        for (Assemvo_Track__c t : tracks) {
            newTracks.add(new Assemvo_Track__c(Event__c = copy.Id, Name = t.Name, Color__c = t.Color__c));
        }
        insert as user newTracks;
        for (Integer i = 0; i < tracks.size(); i++) {
            trackMap.put(tracks[i].Id, newTracks[i].Id);
        }
        Map<Id, Id> sessionMap = copySessions(
            [SELECT Id, Name, Track__c, Room__c, Start__c, End__c, Abstract__c, Capacity__c, CME_Credits__c, Online_Join_Link__c FROM Assemvo_Session__c WHERE Event__c = :src.Id],
            copy.Id, trackMap, shift, null);

        List<Assemvo_Ticket_Type__c> tickets = new List<Assemvo_Ticket_Type__c>();
        for (Assemvo_Ticket_Type__c t : [SELECT Name, Price__c, Audience__c, Active__c, Sort_Order__c FROM Assemvo_Ticket_Type__c WHERE Event__c = :src.Id]) {
            tickets.add(new Assemvo_Ticket_Type__c(Event__c = copy.Id, Name = t.Name, Price__c = t.Price__c, Audience__c = t.Audience__c,
                Active__c = t.Active__c, Sort_Order__c = t.Sort_Order__c));
        }
        insert as user tickets;

        List<Assemvo_Waitlist_Entry__c> moved = moveWaitlist(
            [SELECT Id, Session__c, First_Name__c, Last_Name__c, Email__c, Preferences__c, Unique_Key__c FROM Assemvo_Waitlist_Entry__c
             WHERE Event__c = :src.Id AND Status__c = 'Waiting' ORDER BY CreatedDate LIMIT 200],
            copy.Id, sessionMap);
        Integer invited = 0;
        if (inviteWaitlist == true && copy.Status__c == 'Published' && !moved.isEmpty()) {
            invited = AssemvoWaitlistService.inviteEntries(moved, AssemvoConfig.siteUrl());
        }
        return new Map<String, Object>{ 'eventId' => copy.Id, 'name' => copy.Name, 'status' => copy.Status__c, 'start' => copy.Start__c,
            'moved' => moved.size(), 'invited' => invited,
            'note' => copy.Status__c == 'Draft' ? 'Saved as a draft because a meeting link is needed: publish it to create the link, then invite the waitlist.' : null };
    }

    /** Adds an overflow room for a full session: same time, same speakers; the session's waitlist is invited. */
    public Map<String, Object> createOverflow(Id sessionId, Boolean inviteWaitlist) {
        Assemvo_Session__c src = [
            SELECT Id, Name, Event__c, Track__c, Room__c, Start__c, End__c, Abstract__c, Capacity__c, CME_Credits__c, Online_Join_Link__c
            FROM Assemvo_Session__c WHERE Id = :sessionId
        ];
        Map<Id, Id> sessionMap = copySessions(new List<Assemvo_Session__c>{ src }, src.Event__c, null, 0, ' (overflow room)');
        Id newId = sessionMap.get(src.Id);
        Assemvo_Event__c ev = [SELECT Id, Capacity__c, Seats_Taken__c, Seats_Held__c FROM Assemvo_Event__c WHERE Id = :src.Event__c FOR UPDATE];
        Boolean raised = false;
        if (ev.Capacity__c != null && src.Capacity__c != null
                && AssemvoRegistrationService.available(ev.Capacity__c, ev.Seats_Taken__c, ev.Seats_Held__c) < src.Capacity__c) {
            ev.Capacity__c += src.Capacity__c;
            update as user ev;
            raised = true;
        }
        List<Assemvo_Waitlist_Entry__c> waitingList = [
            SELECT Id, Email__c FROM Assemvo_Waitlist_Entry__c WHERE Session__c = :src.Id AND Status__c = 'Waiting' ORDER BY CreatedDate LIMIT 200
        ];
        for (Assemvo_Waitlist_Entry__c w : waitingList) {
            w.Session__c = newId;
            w.Unique_Key__c = src.Event__c + ':' + newId + ':' + w.Email__c;
        }
        update as user waitingList;
        Integer invited = inviteWaitlist == true ? AssemvoWaitlistService.inviteEntries(waitingList, AssemvoConfig.siteUrl()) : 0;
        return new Map<String, Object>{ 'sessionId' => newId, 'eventId' => src.Event__c, 'moved' => waitingList.size(), 'invited' => invited, 'capacityRaised' => raised };
    }

    private Map<Id, Id> copySessions(List<Assemvo_Session__c> sources, Id eventId, Map<Id, Id> trackMap, Integer shiftDays, String suffix) {
        List<Assemvo_Session__c> copies = new List<Assemvo_Session__c>();
        for (Assemvo_Session__c s : sources) {
            copies.add(new Assemvo_Session__c(Event__c = eventId, Name = suffix == null ? s.Name : (s.Name + suffix).left(80),
                Track__c = trackMap == null ? s.Track__c : trackMap.get(s.Track__c), Room__c = suffix == null ? s.Room__c : 'Overflow room',
                Start__c = s.Start__c == null ? null : s.Start__c.addDays(shiftDays), End__c = s.End__c == null ? null : s.End__c.addDays(shiftDays),
                Abstract__c = s.Abstract__c, Capacity__c = s.Capacity__c, CME_Credits__c = s.CME_Credits__c,
                Online_Join_Link__c = s.Online_Join_Link__c, Seats_Taken__c = 0, Seats_Held__c = 0));
        }
        insert as user copies;
        Map<Id, Id> idMap = new Map<Id, Id>();
        for (Integer i = 0; i < sources.size(); i++) {
            idMap.put(sources[i].Id, copies[i].Id);
        }
        List<Assemvo_Session_Speaker__c> speakers = new List<Assemvo_Session_Speaker__c>();
        for (Assemvo_Session_Speaker__c ss : [SELECT Session__c, Speaker__c, Role__c FROM Assemvo_Session_Speaker__c WHERE Session__c IN :idMap.keySet()]) {
            speakers.add(new Assemvo_Session_Speaker__c(Session__c = idMap.get(ss.Session__c), Speaker__c = ss.Speaker__c, Role__c = ss.Role__c));
        }
        insert as user speakers;
        return idMap;
    }

    private List<Assemvo_Waitlist_Entry__c> moveWaitlist(List<Assemvo_Waitlist_Entry__c> entries, Id newEventId, Map<Id, Id> sessionMap) {
        List<Assemvo_Waitlist_Entry__c> created = new List<Assemvo_Waitlist_Entry__c>();
        for (Assemvo_Waitlist_Entry__c w : entries) {
            Id sid = w.Session__c == null ? null : sessionMap.get(w.Session__c);
            created.add(new Assemvo_Waitlist_Entry__c(Event__c = newEventId, Session__c = sid, First_Name__c = w.First_Name__c,
                Last_Name__c = w.Last_Name__c, Email__c = w.Email__c, Preferences__c = w.Preferences__c, Status__c = 'Waiting',
                Unique_Key__c = newEventId + ':' + (sid == null ? 'event' : String.valueOf(sid)) + ':' + w.Email__c));
            w.Status__c = 'Transferred';
        }
        update as user entries;
        insert as user created;
        return created;
    }

    // ---------- copywriting ----------

    /**
     * Event page copy and a promotional email. Tries, in order: Salesforce Prompt Builder (the
     * "Assemvo Event Copy" template, through the Einstein Trust Layer), the Claude API key when
     * one is switched on, then built-in templates. For an existing event pass eventId; for a
     * calendar suggestion pass its key. Only event details are sent, never attendee data.
     */
    public Map<String, Object> draftCopy(Id eventId, String suggestionKey, String tone) {
        Map<String, Object> brief = briefFor(eventId, suggestionKey);
        String toneText = String.isBlank(tone) ? 'friendly and professional' : tone.left(60);
        String notice;
        try {
            Map<String, Object> pb = brief.clone();
            pb.put('tone', toneText);
            return AssemvoPromptBuilder.generateCopy(pb);
        } catch (AssemvoPromptBuilder.PromptBuilderException e) {
            notice = e.getMessage();
        }
        Map<String, Object> out = AssemvoClaudeClient.activeConfig() != null ? claudeCopy(brief, toneText) : templateCopy(brief);
        out.put('notice', notice);
        return out;
    }

    private static Map<String, Object> claudeCopy(Map<String, Object> brief, String toneText) {
        Map<String, Object> schema = new Map<String, Object>{
            'type' => 'object',
            'properties' => new Map<String, Object>{
                'headline' => new Map<String, Object>{ 'type' => 'string' },
                'summary' => new Map<String, Object>{ 'type' => 'string' },
                'description' => new Map<String, Object>{ 'type' => 'string' },
                'emailSubject' => new Map<String, Object>{ 'type' => 'string' },
                'emailBody' => new Map<String, Object>{ 'type' => 'string' },
                'socialPost' => new Map<String, Object>{ 'type' => 'string' }
            },
            'required' => new List<String>{ 'headline', 'summary', 'description', 'emailSubject', 'emailBody', 'socialPost' },
            'additionalProperties' => false
        };
        String sys = 'You write clear, warm, accurate marketing copy for a healthcare organization\'s classes, events and conferences. '
            + 'Use plain language at about an 8th grade reading level. Never invent facts that are not in the brief: no speaker names, prices, '
            + 'statistics, locations or credentials unless given. Do not give medical advice. Do not use em dashes. '
            + 'summary: one sentence under 200 characters. description: 2 to 3 short paragraphs separated by blank lines. '
            + 'emailBody: plain text under 120 words that ends with a call to register. socialPost: under 240 characters.';
        String prompt = 'Tone: ' + toneText + '\n\nEvent brief (JSON):\n' + JSON.serializePretty(brief);
        Map<String, Object> out = AssemvoClaudeClient.generateJson(sys, prompt, schema, 4000);
        out.put('source', 'Claude');
        out.put('model', AssemvoClaudeClient.model(AssemvoClaudeClient.activeConfig()));
        return out;
    }

    private Map<String, Object> briefFor(Id eventId, String suggestionKey) {
        if (eventId != null) {
            Assemvo_Event__c e = [
                SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Summary__c, Description__c, Capacity__c,
                    (SELECT Name FROM Sessions__r ORDER BY Start__c LIMIT 10), (SELECT Name, Price__c FROM Ticket_Types__r WHERE Active__c = true)
                FROM Assemvo_Event__c WHERE Id = :eventId
            ];
            List<String> sessions = new List<String>();
            for (Assemvo_Session__c s : e.Sessions__r) {
                sessions.add(s.Name);
            }
            List<String> tickets = new List<String>();
            for (Assemvo_Ticket_Type__c t : e.Ticket_Types__r) {
                tickets.add(t.Name + (t.Price__c == null || t.Price__c == 0 ? ' (free)' : ' ($' + t.Price__c.setScale(2) + ')'));
            }
            Integer reg = n(registered, e.Id);
            return new Map<String, Object>{ 'title' => e.Name, 'type' => e.Type__c, 'format' => e.Format__c,
                'when' => e.Start__c == null ? null : e.Start__c.format('EEEE d MMMM yyyy, h:mm a'), 'venue' => e.Venue__c,
                'summary' => e.Summary__c, 'existingDescription' => e.Description__c == null ? null : e.Description__c.left(2000),
                'sessions' => sessions, 'tickets' => tickets,
                'seatsLeft' => e.Capacity__c == null ? null : Math.max(0, (e.Capacity__c - reg).intValue()) };
        }
        AssemvoHealthCalendar.Observance x = AssemvoHealthCalendar.byKey(suggestionKey);
        if (x == null) {
            throw new AiException('Choose an event or a suggestion.');
        }
        Date d = AssemvoHealthCalendar.nextDate(x, today);
        return new Map<String, Object>{ 'title' => x.title, 'type' => x.type, 'format' => x.format, 'observance' => x.name,
            'when' => Datetime.newInstance(d, Time.newInstance(x.startHour, 0, 0, 0)).format('EEEE d MMMM yyyy, h:mm a'),
            'summary' => x.summary, 'sessions' => x.sessions, 'tickets' => new List<String>{ x.price > 0 ? 'General admission ($' + x.price + ')' : 'Free' } };
    }

    private static Map<String, Object> templateCopy(Map<String, Object> b) {
        String title = (String) b.get('title');
        String summary = String.isBlank((String) b.get('summary')) ? 'Join us for ' + title + '.' : (String) b.get('summary');
        String whenText = (String) b.get('when');
        String format = (String) b.get('format');
        String place = format == 'Online' ? 'online' : (format == 'Hybrid' ? 'in person or online' : (b.get('venue') == null ? 'in person' : 'at ' + b.get('venue')));
        List<Object> sessions = b.get('sessions') == null ? new List<Object>() : (List<Object>) b.get('sessions');
        String agenda = sessions.isEmpty() ? '' : '\n\nOn the agenda: ' + String.join(sessions, ', ') + '.';
        String obs = b.get('observance') == null ? '' : ' to mark ' + b.get('observance');
        String description = summary + '\n\nJoin us ' + place + (whenText == null ? '' : ' on ' + whenText) + obs + '.' + agenda
            + '\n\nSeats are limited. Register online; if the event is full, join the waitlist and we will invite you first when a seat opens.';
        return new Map<String, Object>{
            'headline' => title,
            'summary' => summary.left(200),
            'description' => description,
            'emailSubject' => 'You are invited: ' + title,
            'emailBody' => 'Hello,\n\n' + summary + ' It takes place ' + place + (whenText == null ? '' : ' on ' + whenText) + '.' + agenda.replace('\n\n', '\n')
                + '\n\nSave your seat today. If it is full, join the waitlist and you will be first in line.\n\nSee you there!',
            'socialPost' => (title + ': ' + summary).left(200) + ' Register now.',
            'source' => 'Template'
        };
    }

    /** Saves AI copy to the event (summary and description only). */
    public static void applyCopy(Id eventId, String summary, String description) {
        Assemvo_Event__c e = new Assemvo_Event__c(Id = eventId);
        if (summary != null) {
            e.Summary__c = summary.left(255);
        }
        if (description != null) {
            e.Description__c = description.left(32000);
        }
        update as user e;
    }
}
