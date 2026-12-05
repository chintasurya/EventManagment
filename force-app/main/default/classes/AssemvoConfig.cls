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

    /** Staff check-in link encoded in each attendee's QR code: opens Event 360 and checks them in. */
    public static String checkInUrl(String code) {
        return URL.getOrgDomainUrl().toExternalForm() + '/lightning/n/Assemvo_360?c__checkin=' + code;
    }

    public static String senderName() {
        return setting != null && String.isNotBlank(setting.Sender_Name__c) ? setting.Sender_Name__c : 'Assemvo Events';
    }
}
