/** Event 360 > AI Studio and AI settings (staff only). */
public with sharing class AssemvoAiController {
    @AuraEnabled
    public static Map<String, Object> getInsights() {
        try {
            return new AssemvoAiService().insights();
        } catch (Exception e) {
            throw fail(e);
        }
    }

    /** Briefing written by Prompt Builder (rule-based lines when it is not available). */
    @AuraEnabled
    public static Map<String, Object> getAiBriefing() {
        try {
            return new AssemvoAiService().aiBriefing();
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Id createFromSuggestion(String key) {
        try {
            return new AssemvoAiService().createFromSuggestion(key);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> createRepeat(Id eventId, Boolean inviteWaitlist) {
        try {
            return new AssemvoAiService().createRepeat(eventId, inviteWaitlist);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> createOverflow(Id sessionId, Boolean inviteWaitlist) {
        try {
            return new AssemvoAiService().createOverflow(sessionId, inviteWaitlist);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static Map<String, Object> draftCopy(Id eventId, String suggestionKey, String tone) {
        try {
            return new AssemvoAiService().draftCopy(eventId, suggestionKey, tone);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void applyCopy(Id eventId, String summary, String description) {
        try {
            AssemvoAiService.applyCopy(eventId, summary, description);
        } catch (Exception e) {
            throw fail(e);
        }
    }

    // ---------- AI provider settings ----------

    /** Runs the Prompt Builder template once with a sample brief, so admins can see it working. */
    @AuraEnabled
    public static String testPromptBuilder() {
        try {
            Map<String, Object> out = AssemvoPromptBuilder.generateCopy(new Map<String, Object>{
                'title' => 'Heart Healthy Cooking Demo', 'type' => 'Class', 'format' => 'In person',
                'observance' => 'American Heart Month', 'tone' => 'friendly' });
            return 'Prompt Builder is working. Sample headline: ' + out.get('headline');
        } catch (AssemvoPromptBuilder.PromptBuilderException e) {
            return 'Failed: ' + e.getMessage();
        }
    }

    @AuraEnabled
    public static Map<String, Object> getAiSettings() {
        try {
            Assemvo_Integration_Config__c c = AssemvoIntegrations.config(AssemvoIntegrations.AI);
            return new Map<String, Object>{
                'active' => c != null && c.Active__c,
                'model' => AssemvoClaudeClient.model(c),
                'keyHint' => c == null ? null : AssemvoIntegrations.keyHint(c.Secret_Key__c),
                'lastTestResult' => c == null ? null : c.Last_Test_Result__c,
                'lastTested' => c == null ? null : c.Last_Tested__c
            };
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static void saveAiSettings(String settingsJson) {
        try {
            Map<String, Object> m = (Map<String, Object>) JSON.deserializeUntyped(settingsJson);
            Assemvo_Integration_Config__c c = AssemvoIntegrations.config(AssemvoIntegrations.AI);
            if (c == null) {
                c = new Assemvo_Integration_Config__c(Name = 'AI', Kind__c = AssemvoIntegrations.AI);
            }
            c.Provider__c = AssemvoIntegrations.CLAUDE;
            String key = (String) m.get('apiKey');
            if (String.isNotBlank(key)) {
                key = key.trim();
                if (!key.startsWith('sk-ant-') || key.length() > 175) {
                    throw new AssemvoAiService.AiException('That does not look like a Claude API key (it starts with sk-ant-).');
                }
                c.Secret_Key__c = key;
            }
            String model = (String) m.get('model');
            c.Model__c = String.isBlank(model) ? AssemvoClaudeClient.DEFAULT_MODEL : model.trim().left(80);
            if (m.get('active') == true && String.isBlank(c.Secret_Key__c)) {
                throw new AssemvoAiService.AiException('Add the API key before switching Claude on.');
            }
            c.Active__c = m.get('active') == true;
            Database.upsert(c, AccessLevel.USER_MODE);
            AssemvoIntegrations.clearCache();
        } catch (Exception e) {
            throw fail(e);
        }
    }

    @AuraEnabled
    public static String testAiSettings() {
        Assemvo_Integration_Config__c c = AssemvoIntegrations.config(AssemvoIntegrations.AI);
        String result;
        try {
            if (c == null || String.isBlank(c.Secret_Key__c)) {
                throw new AssemvoAiService.AiException('Save an API key first.');
            }
            result = AssemvoClaudeClient.testConnection(c);
        } catch (Exception e) {
            result = 'Failed: ' + e.getMessage();
        }
        if (c != null) {
            c.Last_Test_Result__c = result.left(255);
            c.Last_Tested__c = System.now();
            update c;
        }
        return result;
    }

    private static AuraHandledException fail(Exception e) {
        String msg = e instanceof AuraHandledException || e instanceof AssemvoAiService.AiException || e instanceof AssemvoClaudeClient.ClaudeException
            ? e.getMessage() : e.getTypeName() + ': ' + e.getMessage();
        AuraHandledException ex = new AuraHandledException(msg);
        ex.setMessage(msg);
        return ex;
    }
}
