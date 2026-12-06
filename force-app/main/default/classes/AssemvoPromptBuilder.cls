/**
 * AI Studio copywriter through Salesforce Prompt Builder: runs the "Assemvo Event Copy" flex
 * prompt template (genAiPromptTemplates/Assemvo_Event_Copy) through the Einstein Trust Layer.
 * Admins change the wording or the model in Setup > Prompt Builder, and switch it off by
 * deactivating the template; AI Studio then falls back to the Claude key or built-in templates.
 */
public with sharing class AssemvoPromptBuilder {
    public static final String TEMPLATE = 'Assemvo_Event_Copy';
    public static final String SOURCE = 'Prompt Builder';
    private static final List<String> FIELDS = new List<String>{ 'headline', 'summary', 'description', 'emailSubject', 'emailBody', 'socialPost' };

    public class PromptBuilderException extends Exception {}

    /** Test seams: ConnectApi generation calls cannot run in Apex tests. */
    @TestVisible private static String mockText;
    @TestVisible private static String lastBrief;
    @TestVisible private static Boolean liveInTest = false;

    /** Event copy for a brief (title, type, format, when, sessions, tone ...). Throws when unavailable. */
    public static Map<String, Object> generateCopy(Map<String, Object> brief) {
        Map<String, Object> out = parse(generate(JSON.serializePretty(brief)));
        out.put('source', SOURCE);
        out.put('model', 'Einstein Trust Layer');
        return out;
    }

    private static String generate(String brief) {
        lastBrief = brief;
        if (Test.isRunningTest() && !liveInTest) {
            if (mockText == null) {
                throw new PromptBuilderException('Prompt Builder is not called in Apex tests.');
            }
            return mockText;
        }
        ConnectApi.WrappedValue v = new ConnectApi.WrappedValue();
        v.value = brief;
        ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
        input.inputParams = new Map<String, ConnectApi.WrappedValue>{ 'Input:Brief' => v };
        input.isPreview = false;
        input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        input.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';
        try {
            return ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(TEMPLATE, input).generations[0].text;
        } catch (Exception e) {
            throw new PromptBuilderException(friendly(e.getMessage()));
        }
    }

    /** The model is asked for bare JSON but may wrap it in a code fence; take the outermost object. */
    @TestVisible
    private static Map<String, Object> parse(String text) {
        Integer a = text == null ? -1 : text.indexOf('{');
        Integer b = text == null ? -1 : text.lastIndexOf('}');
        Map<String, Object> raw;
        try {
            raw = (Map<String, Object>) JSON.deserializeUntyped(text.substring(a, b + 1));
        } catch (Exception e) {
            throw new PromptBuilderException('Prompt Builder replied in an unexpected format.');
        }
        Map<String, Object> out = new Map<String, Object>();
        for (String f : FIELDS) {
            Object v = raw.get(f);
            if (v == null || String.isBlank(String.valueOf(v))) {
                throw new PromptBuilderException('Prompt Builder left out "' + f + '".');
            }
            out.put(f, String.valueOf(v).trim());
        }
        return out;
    }

    @TestVisible
    private static String friendly(String msg) {
        String m = msg == null ? '' : msg;
        if (m.containsIgnoreCase('active template version') || m.containsIgnoreCase('not found')) {
            return 'The "Assemvo Event Copy" prompt template is missing or not active (Setup > Prompt Builder).';
        }
        if (m.containsIgnoreCase('permission') || m.containsIgnoreCase('access')) {
            return 'You need the Prompt Template User permission set to use Prompt Builder.';
        }
        return 'Prompt Builder is not available: ' + m.left(160);
    }
}
