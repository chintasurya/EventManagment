/** Reads Convene settings from custom metadata, with safe defaults. */
public without sharing class ConveneConfig {
    private static Convene_Setting__mdt setting {
        get {
            if (setting == null) {
                setting = Convene_Setting__mdt.getInstance('Default');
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

    public static String senderName() {
        return setting != null && String.isNotBlank(setting.Sender_Name__c) ? setting.Sender_Name__c : 'Convene Events';
    }
}
