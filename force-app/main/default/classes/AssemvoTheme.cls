/**
 * Topic themes: artwork and colors for the public site and registrant emails. An event's theme is
 * its Theme__c picklist, or (Automatic / blank) the first topic whose keywords appear in the
 * title, then the summary, then a default by event type. Image_URL__c, when set, replaces the
 * artwork. Artwork lives in the AssemvoArt static resource (site/ and email/ banners, 1200x500).
 */
public without sharing class AssemvoTheme {
    public static final String RESOURCE = 'AssemvoArt';

    public class Theme {
        @AuraEnabled public String key;
        @AuraEnabled public String label;
        @AuraEnabled public String tagline;
        @AuraEnabled public String color;   // dark, for buttons and headings
        @AuraEnabled public String accent;  // light, for tints
        Theme(String key, String label, String tagline, String color, String accent) {
            this.key = key;
            this.label = label;
            this.tagline = tagline;
            this.color = color;
            this.accent = accent;
        }
    }

    private static final List<Theme> ALL = new List<Theme>{
        new Theme('cpr', 'CPR and First Aid', 'Skills that save lives', '#b3122d', '#fdecee'),
        new Theme('blood', 'Blood Donation', 'One donation, many lives', '#a50e1e', '#fdeced'),
        new Theme('cancer', 'Cancer Care', 'Support, screening and survivorship', '#8a2b78', '#f8eaf4'),
        new Theme('diabetes', 'Diabetes Care', 'Live well with diabetes', '#0b5ea8', '#e8f3fc'),
        new Theme('nutrition', 'Nutrition', 'Good food, good health', '#2d7d46', '#ecf7ea'),
        new Theme('heart', 'Heart Health', 'Care for the heart that cares for you', '#a3123f', '#fcebf0'),
        new Theme('maternity', 'Maternity and Family', 'Ready for your new arrival', '#b5543b', '#fdf0e8'),
        new Theme('kids', 'Child Health', 'Healthy kids, happy families', '#1e6fc8', '#e8f4fb'),
        new Theme('mind', 'Mind and Wellbeing', 'Small practices, big difference', '#3f3a99', '#ecebfa'),
        new Theme('ai', 'AI in Healthcare', 'Learn what is next in care', '#3a2fc0', '#ecebff'),
        new Theme('nursing', 'Nursing and Leadership', 'Grow your practice', '#0e5a6e', '#e6f4f5'),
        new Theme('conference', 'Conference', 'Learn from leading experts', '#6a1b6e', '#f5eaf6'),
        new Theme('class', 'Class', 'Learn something new', '#2d3a8c', '#ebeefc'),
        new Theme('community', 'Community', 'Better health together', '#c4521f', '#fdf1e8')
    };

    // Checked in this order, so "Oncology Nursing" is cancer and "Heart Healthy Cooking" is nutrition.
    // Keywords of 3 letters or fewer match whole words only; longer ones match word starts.
    private static final List<List<String>> KEYWORDS = new List<List<String>>{
        new List<String>{ 'cpr', 'cpr', 'aed', 'bls', 'first aid', 'resuscitation', 'life support', 'stop the bleed' },
        new List<String>{ 'blood', 'blood drive', 'blood donation', 'donor' },
        new List<String>{ 'cancer', 'cancer', 'oncology', 'survivorship', 'mammogra', 'tumor', 'hpv', 'cervical', 'pink october' },
        new List<String>{ 'diabetes', 'diabet', 'glucose', 'insulin', 'prediabet' },
        new List<String>{ 'nutrition', 'nutrition', 'cooking', 'kitchen', 'healthy eating', 'diet', 'weight' },
        new List<String>{ 'heart', 'heart', 'cardio', 'cardiac', 'vascular', 'stroke', 'blood pressure', 'hypertension' },
        new List<String>{ 'maternity', 'childbirth', 'birth', 'breastfeed', 'maternity', 'prenatal', 'pregnan', 'newborn', 'baby', 'postpartum', 'lactation' },
        new List<String>{ 'kids', 'pediatric', 'paediatric', 'child', 'kids', 'asthma', 'teen' },
        new List<String>{ 'mind', 'mental', 'mindful', 'stress', 'anxiety', 'caregiver', 'wellbeing', 'well-being', 'suicide', 'depression', 'meditation' },
        new List<String>{ 'ai', 'ai', 'artificial intelligence', 'generative', 'machine learning', 'digital health' },
        new List<String>{ 'nursing', 'nurs', 'leadership' }
    };

    private static Map<String, Theme> byKey {
        get {
            if (byKey == null) {
                byKey = new Map<String, Theme>();
                for (Theme t : ALL) {
                    byKey.put(t.key, t);
                }
            }
            return byKey;
        }
        set;
    }

    public static Theme forEvent(Assemvo_Event__c e) {
        return forEvent(e.Theme__c, e.Name, e.Summary__c, e.Type__c);
    }

    public static Theme forEvent(String chosen, String name, String summary, String type) {
        if (String.isNotBlank(chosen) && chosen != 'Automatic') {
            for (Theme t : ALL) {
                if (t.label == chosen) {
                    return t;
                }
            }
        }
        String k = detect(name);
        if (k == null) {
            k = detect(summary);
        }
        if (k == null) {
            k = type == 'Conference' ? 'conference' : (type == 'Class' ? 'class' : 'community');
        }
        return byKey.get(k);
    }

    @TestVisible
    private static String detect(String text) {
        if (String.isBlank(text)) {
            return null;
        }
        String t = ' ' + text.toLowerCase().replaceAll('[^a-z0-9]+', ' ') + ' ';
        for (List<String> words : KEYWORDS) {
            for (Integer i = 1; i < words.size(); i++) {
                String kw = words[i].replaceAll('[^a-z0-9]+', ' ');
                if (kw.length() <= 3 ? t.contains(' ' + kw + ' ') : t.contains(' ' + kw)) {
                    return words[0];
                }
            }
        }
        return null;
    }

    /** Banner for emails: the event's own image, or the topic artwork with its name. */
    public static String emailBanner(Assemvo_Event__c e, Theme t) {
        if (String.isNotBlank(e.Image_URL__c)) {
            return e.Image_URL__c;
        }
        String base = AssemvoConfig.publicApiBase();
        return base == null ? null : base + '/resource/' + RESOURCE + '/email/' + t.key + '.jpg';
    }

    /** Google Maps link for an in-person or hybrid event, or null for online events. */
    public static String mapsUrl(Assemvo_Event__c e) {
        if (e.Format__c == 'Online') {
            return null;
        }
        String place = mapsPlace(e);
        if (place == null) {
            return null;
        }
        return 'https://maps.google.com/?q=' + EncodingUtil.urlEncode(place, 'UTF-8');
    }

    /** Street address to map: Address__c, or a Venue that looks like an address (has a street number). */
    public static String mapsPlace(Assemvo_Event__c e) {
        if (e.Format__c == 'Online') {
            return null;
        }
        if (String.isNotBlank(e.Address__c)) {
            return e.Address__c.trim();
        }
        return String.isNotBlank(e.Venue__c) && Pattern.matches('.*\\d.*', e.Venue__c) ? e.Venue__c.trim() : null;
    }
}
