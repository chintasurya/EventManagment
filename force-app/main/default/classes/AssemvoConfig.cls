/** Reads Assemvo settings from custom metadata, with safe defaults. */
public without sharing class AssemvoConfig {
    private static Assemvo_Setting__mdt setting {
        get {
            if (setting == null) {
                setting = Assemvo_Setting__mdt.getInstance('Default');
            }
            return setting;
        }
        set;
    }

    public static Integer holdMinutes() {
        return setting != null && setting.Hold_Minutes__c != null ? setting.Hold_Minutes__c.intValue() : 10;
    }

    public static String siteUrl() {
        return setting != null ? setting.Site_URL__c : null;
    }

    /**
     * Public base for Apex REST and static resources. On an LWR site the pages live at
     * /<prefix>/ but Apex REST and /resource/ are served by the site's Visualforce companion at
     * /<prefix>vforcesite/.
     */
    public static String publicApiBase() {
        String site = siteUrl();
        if (String.isBlank(site)) {
            return null;
        }
        String base = site.trim().removeEnd('/');
        Url u = new Url(base);
        if (String.isNotBlank(u.getPath()) && !base.endsWith('vforcesite')) {
            base += 'vforcesite';
        }
        return base;
    }

    /** Public address of the payment webhook. */
    public static String webhookUrl(String gateway) {
        String base = publicApiBase();
        return base == null ? null : base + '/services/apexrest/assemvo/webhook/' + gateway;
    }

    /** Time zone for dates in emails (setting, else the running user's). */
    public static String timeZone() {
        return setting != null && String.isNotBlank(setting.Time_Zone__c) ? setting.Time_Zone__c : UserInfo.getTimeZone().getID();
    }

    /** Staff check-in link encoded in each attendee's QR code: opens Event 360 and checks them in. */
    public static String checkInUrl(String code) {
        return URL.getOrgDomainUrl().toExternalForm() + '/lightning/n/Assemvo_360?c__checkin=' + code;
    }

    public static String senderName() {
        return setting != null && String.isNotBlank(setting.Sender_Name__c) ? setting.Sender_Name__c : 'Assemvo Events';
    }
}
