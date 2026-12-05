/**
 * Health awareness calendar used by AI Studio: international and US observances (World Cancer
 * Day, World Health Day, Nurses Week...) with a ready-made event idea for each. Dates are
 * computed for any year (fixed days, "second Thursday of March" and similar rules).
 */
public with sharing class AssemvoHealthCalendar {
    public class Observance {
        public String key;
        public String name;
        public Integer month;
        public Integer day;           // fixed day, or null when a rule is used
        public Integer nth;           // nth weekday of the month (1-4), -1 for last day of month
        public Integer weekday;       // 0 = Sunday ... 6 = Saturday (for nth rules)
        public String period;         // "day", "week" or "month"
        public List<String> keywords;
        public String title;
        public String type;           // Conference, Class or Event
        public String format;         // In Person, Online or Hybrid
        public Integer startHour;
        public Integer hours;
        public Integer capacity;
        public Decimal price;
        public String summary;
        public List<String> sessions;
        public String color;
    }

    private static Observance o(String key, String name, Integer month, Integer day, String period, String keywords, String title,
            String type, String format, Integer startHour, Integer hours, Integer capacity, Decimal price, String summary, String sessions, String color) {
        Observance x = new Observance();
        x.key = key;
        x.name = name;
        x.month = month;
        x.day = day;
        x.period = period;
        x.keywords = keywords.split(',');
        x.title = title;
        x.type = type;
        x.format = format;
        x.startHour = startHour;
        x.hours = hours;
        x.capacity = capacity;
        x.price = price;
        x.summary = summary;
        x.sessions = String.isBlank(sessions) ? new List<String>() : sessions.split('\\|');
        x.color = color;
        return x;
    }

    private static Observance rule(Observance x, Integer nth, Integer weekday) {
        x.day = null;
        x.nth = nth;
        x.weekday = weekday;
        return x;
    }

    public static List<Observance> all() {
        return new List<Observance>{
            o('uhc-day', 'Universal Health Coverage Day', 12, 12, 'day', 'coverage,insurance,enroll,benefit',
                'Understanding Your Health Coverage: Community Info Session', 'Event', 'Hybrid', 17, 2, 60, 0,
                'Plain-language help with plans, costs and enrollment, with benefits navigators on hand.',
                'How your plan works|Lowering out-of-pocket costs|Ask a benefits navigator', '#0b7fa3'),
            o('cervical-month', 'Cervical Health Awareness Month', 1, 22, 'month', 'cervical,hpv,women,screening,pap',
                'HPV and Cervical Screening: Ask the Experts', 'Class', 'Online', 18, 1, 100, 0,
                'What screening is right for you, the HPV vaccine, and what results mean.', 'Screening guidelines|HPV vaccine facts|Live Q&A', '#c8005a'),
            rule(o('wear-red', 'American Heart Month: National Wear Red Day', 2, null, 'day', 'heart,cardiac,cardio,cpr,blood pressure,cholesterol',
                'Go Red: Heart Health Screening and Hands-Only CPR', 'Class', 'In Person', 9, 3, 40, 0,
                'Free blood pressure and cholesterol checks, a cardiologist talk and hands-only CPR practice.',
                'Know your numbers|Cardiologist talk|Hands-only CPR practice', '#ba0517'), 1, 5),
            o('world-cancer-day', 'World Cancer Day', 2, 4, 'day', 'cancer,oncology,survivor,tumor,chemo',
                'World Cancer Day: Prevention and Early Detection Forum', 'Event', 'Hybrid', 10, 3, 150, 0,
                'Oncologists, survivors and dietitians on screening, early detection and living well after diagnosis.',
                'Screening that saves lives|Survivor stories panel|Eating well during and after treatment', '#7a3fb0'),
            rule(o('rare-disease-day', 'Rare Disease Day', 2, null, 'day', 'rare disease,genetic,family support',
                'Rare Disease Day: Family Support Meetup', 'Event', 'Hybrid', 17, 2, 50, 0,
                'Families living with rare conditions meet specialists, social workers and each other.', 'Specialist panel|Resources and support', '#45289f'), -1, null),
            rule(o('world-kidney-day', 'World Kidney Day', 3, null, 'day', 'kidney,renal,dialysis',
                'Kidney Health Check and Talk', 'Class', 'In Person', 10, 2, 40, 0,
                'Free kidney function screening and a nephrologist talk on protecting your kidneys.', 'Screening|Nephrologist talk', '#0b7fa3'), 2, 4),
            o('world-health-day', 'World Health Day', 4, 7, 'day', 'wellness,community,health fair,screening',
                'World Health Day Community Wellness Fair', 'Event', 'In Person', 10, 5, 300, 0,
                'A free family day: health screenings, cooking demos, kids fitness zone and ask-a-doctor booths.',
                'Free health screenings|Healthy cooking demo|Kids fitness zone|Ask a doctor', '#2e844a'),
            o('hand-hygiene', 'World Hand Hygiene Day', 5, 5, 'day', 'infection,hygiene,hand',
                'Clean Hands Save Lives: Infection Prevention Refresher', 'Class', 'Online', 12, 1, 200, 0,
                'A one-hour refresher for clinical and support staff, with the latest infection prevention data.', '', '#0176d3'),
            o('nurses-week', 'National Nurses Week', 5, 6, 'week', 'nurse,nursing',
                'Nurses Week Leadership and Recognition Summit', 'Conference', 'Hybrid', 8, 7, 250, 49,
                'A day for nurses: leadership, AI tools for documentation, wellbeing, and recognition awards.',
                'Leading through change|AI tools for nursing documentation|Wellbeing and resilience|Recognition awards', '#c8005a'),
            o('mental-health-month', 'Mental Health Awareness Month', 5, 14, 'month', 'mental,mindfulness,anxiety,stress,resilience,depression',
                'Mindfulness and Resilience Workshop', 'Class', 'Online', 18, 2, 120, 0,
                'Practical tools for stress and anxiety, led by behavioral health clinicians.', 'Understanding stress|Guided mindfulness|Where to get help', '#2e844a'),
            o('no-tobacco', 'World No Tobacco Day', 5, 31, 'day', 'tobacco,smoking,vaping,quit',
                'Quit for Good: Tobacco and Vaping Cessation Class', 'Class', 'Hybrid', 18, 2, 40, 0,
                'A proven plan to quit, medication options and ongoing support.', '', '#dd7a01'),
            o('blood-donor', 'World Blood Donor Day', 6, 14, 'day', 'blood,donor,donation',
                'World Blood Donor Day Community Blood Drive', 'Event', 'In Person', 8, 6, 120, 0,
                'Book a donation slot, meet the blood bank team and learn how one donation helps three patients.', '', '#ba0517'),
            o('mens-health-week', 'Men\'s Health Week', 6, 15, 'week', 'prostate,men\'s health,mens health',
                'Men\'s Health Night: Screenings and Straight Talk', 'Event', 'In Person', 17, 3, 80, 0,
                'Quick screenings and an open talk on heart health, prostate health and mental health.', 'Screenings|Panel: what men put off', '#0176d3'),
            o('hepatitis-day', 'World Hepatitis Day', 7, 28, 'day', 'hepatitis,liver',
                'Liver Health and Hepatitis Testing Day', 'Event', 'In Person', 10, 4, 80, 0,
                'Free hepatitis C testing and a liver specialist talk.', '', '#dd7a01'),
            o('breastfeeding-week', 'World Breastfeeding Week', 8, 1, 'week', 'breastfeeding,prenatal,baby,newborn,maternity,lactation',
                'Breastfeeding Basics for New Families', 'Class', 'In Person', 18, 2, 20, 0,
                'Lactation consultants cover positioning, supply and returning to work. Partners welcome.', '', '#c8005a'),
            o('suicide-prevention', 'World Suicide Prevention Day', 9, 10, 'day', 'suicide,crisis,mental',
                'QPR Suicide Prevention Training', 'Class', 'Online', 12, 2, 150, 0,
                'Question, Persuade, Refer: learn to recognise warning signs and help someone get care.', '', '#45289f'),
            o('alzheimers-day', 'World Alzheimer\'s Day', 9, 21, 'day', 'alzheimer,dementia,memory,caregiver',
                'Caring for Someone with Dementia: Caregiver Workshop', 'Class', 'Hybrid', 10, 3, 60, 0,
                'Communication tips, safety at home, and support for caregivers.', 'Understanding dementia|Communication and behavior|Caring for the caregiver', '#7a3fb0'),
            o('world-heart-day', 'World Heart Day', 9, 29, 'day', 'heart,cardiac,cooking,nutrition',
                'World Heart Day: Heart-Healthy Cooking Demo', 'Class', 'In Person', 17, 2, 30, 15,
                'A chef and a dietitian cook three heart-healthy dishes. Tasting included.', '', '#ba0517'),
            o('mental-health-day', 'World Mental Health Day', 10, 10, 'day', 'mental,mindfulness,anxiety,stress,depression',
                'World Mental Health Day: Community Conversation', 'Event', 'Hybrid', 18, 2, 120, 0,
                'A panel of clinicians and people with lived experience, with resources for every age.', '', '#2e844a'),
            o('breast-cancer-month', 'Breast Cancer Awareness Month', 10, 15, 'month', 'breast,mammogram,cancer,oncology',
                'Pink October: Breast Health and Mammogram Day', 'Event', 'In Person', 9, 6, 100, 0,
                'Same-day screening mammograms, a breast surgeon talk and survivor stories.', '', '#c8005a'),
            o('world-stroke-day', 'World Stroke Day', 10, 29, 'day', 'stroke,neuro,be fast',
                'Know the Signs: Stroke Awareness Talk (BE FAST)', 'Class', 'Online', 12, 1, 200, 0,
                'Recognise a stroke in seconds and act fast. Led by the stroke team.', '', '#0176d3'),
            o('world-diabetes-day', 'World Diabetes Day', 11, 14, 'day', 'diabetes,glucose,insulin,prediabetes',
                'World Diabetes Day: Diabetes Prevention Workshop', 'Class', 'Hybrid', 10, 3, 60, 0,
                'Know your risk, eat well, move more: a practical workshop with a diabetes educator.', 'Know your risk|Plate method cooking|Move more', '#0b7fa3'),
            o('world-aids-day', 'World AIDS Day', 12, 1, 'day', 'hiv,aids,sexual health',
                'World AIDS Day: Free Testing and Education', 'Event', 'In Person', 11, 5, 100, 0,
                'Free, confidential HIV testing and a talk on prevention including PrEP.', '', '#ba0517')
        };
    }

    /** The next date the observance falls on, on or after the given day. */
    public static Date nextDate(Observance x, Date fromDay) {
        Date d = dateIn(x, fromDay.year());
        return d < fromDay ? dateIn(x, fromDay.year() + 1) : d;
    }

    public static Date dateIn(Observance x, Integer year) {
        if (x.day != null) {
            return Date.newInstance(year, x.month, x.day);
        }
        if (x.nth == -1) {
            return Date.newInstance(year, x.month, Date.daysInMonth(year, x.month));
        }
        Date first = Date.newInstance(year, x.month, 1);
        Integer firstWeekday = weekday(first);
        Integer offset = Math.mod(x.weekday - firstWeekday + 7, 7);
        return first.addDays(offset + (x.nth - 1) * 7);
    }

    /** 0 = Sunday ... 6 = Saturday. */
    public static Integer weekday(Date d) {
        // 7 January 1900 was a Sunday.
        return Math.mod(Date.newInstance(1900, 1, 7).daysBetween(d), 7);
    }

    public static Observance byKey(String key) {
        for (Observance x : all()) {
            if (x.key == key) {
                return x;
            }
        }
        return null;
    }
}
