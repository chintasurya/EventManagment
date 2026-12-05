/**
 * Plug-and-play integration settings (payment gateway keys, AI provider keys). Keys are stored
 * in encrypted fields on a private object and are never sent to the browser.
 * Runs without sharing because the public site's guest user needs the payment key at checkout.
 */
public without sharing class AssemvoIntegrations {
    public static final String PAYMENT = 'Payment';
    public static final String AI = 'AI';
    public static final String STRIPE = 'Stripe';
    public static final String CLAUDE = 'Anthropic Claude';

    private static Map<String, Assemvo_Integration_Config__c> cache = new Map<String, Assemvo_Integration_Config__c>();

    /** The setting for a kind (Payment or AI), or null when none was saved. */
    public static Assemvo_Integration_Config__c config(String kind) {
        if (!cache.containsKey(kind)) {
            List<Assemvo_Integration_Config__c> rows = [
                SELECT Id, Name, Kind__c, Provider__c, Active__c, Secret_Key__c, Webhook_Secret__c, Public_Key__c,
                    Currency__c, Model__c, Last_Test_Result__c, Last_Tested__c
                FROM Assemvo_Integration_Config__c WHERE Kind__c = :kind ORDER BY LastModifiedDate DESC LIMIT 1
            ];
            cache.put(kind, rows.isEmpty() ? null : rows[0]);
        }
        return cache.get(kind);
    }

    /** The active setting for a kind and provider, or null. */
    public static Assemvo_Integration_Config__c active(String kind, String provider) {
        Assemvo_Integration_Config__c c = config(kind);
        return c != null && c.Active__c && c.Provider__c == provider && String.isNotBlank(c.Secret_Key__c) ? c : null;
    }

    public static void clearCache() {
        cache.clear();
    }

    /** "sk_test_...abcd" style hint so staff can tell which key is saved without seeing it. */
    public static String keyHint(String key) {
        if (String.isBlank(key)) {
            return null;
        }
        String prefix = key.contains('_test_') ? key.substringBefore('_test_') + '_test_' : (key.contains('_live_') ? key.substringBefore('_live_') + '_live_' : key.left(3));
        return prefix + '...' + key.right(4);
    }
}
