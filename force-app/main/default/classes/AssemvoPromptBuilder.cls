/**
 * AI Studio's generative AI through Salesforce Prompt Builder. Runs flex prompt templates through
 * the Einstein Trust Layer:
 *  - Assemvo_Event_Copy: event page copy, promotional email and social post.
 *  - Assemvo_Studio_Briefing: today's briefing, written from the demand radar facts.
 * Admins change the wording or the model in Setup > Prompt Builder, and switch either off by
 * deactivating its template; AI Studio then falls back to the Claude key, built-in templates or
 * the rule-based briefing.
 */
public with sharing class AssemvoPromptBuilder {
    public static final String TEMPLATE = 'Assemvo_Event_Copy';
    public static final String BRIEFING_TEMPLATE = 'Assemvo_Studio_Briefing';
    public static final String SOURCE = 'Prompt Builder';
    private static final List<String> FIELDS = new List<String>{ 'headline', 'summary', 'description', 'emailSubject', 'emailBody', 'socialPost' };
    private static final Map<String, String> LABELS = new Map<String, String>{
        TEMPLATE => 'Assemvo Event Copy', BRIEFING_TEMPLATE => 'Assemvo Studio Briefing' };

    public class PromptBuilderException extends Exception {}

    /** Test seams: ConnectApi generation calls cannot run in Apex tests. */
    @TestVisible private static String mockText;
    @TestVisible private static String lastBrief;
    @TestVisible private static Boolean liveInTest = false;

    /** Event copy for a brief (title, type, format, when, sessions, tone ...). Throws when unavailable. */
    public static Map<String, Object> generateCopy(Map<String, Object> brief) {
        Map<String, Object> raw = parseObject(generate(TEMPLATE, 'Input:Brief', JSON.serializePretty(brief)));
        Map<String, Object> out = new Map<String, Object>();
        for (String f : FIELDS) {
            out.put(f, requireText(raw, f));
        }
        out.put('source', SOURCE);
        out.put('model', 'Einstein Trust Layer');
        return out;
    }

    /** Briefing headline and 3 to 5 points from a fact sheet. Throws when unavailable. */
    public static Map<String, Object> generateBriefing(Map<String, Object> facts) {
        Map<String, Object> raw = parseObject(generate(BRIEFING_TEMPLATE, 'Input:Facts', JSON.serialize(facts)));
        List<String> points = new List<String>();
        if (raw.get('points') instanceof List<Object>) {
            for (Object p : (List<Object>) raw.get('points')) {
                if (p != null && String.isNotBlank(String.valueOf(p)) && points.size() < 6) {
                    points.add(String.valueOf(p).trim());
                }
            }
        }
        if (points.isEmpty()) {
            throw new PromptBuilderException('Prompt Builder left out "points".');
        }
        return new Map<String, Object>{ 'headline' => requireText(raw, 'headline'), 'points' => points, 'source' => SOURCE };
    }

    private static String generate(String template, String inputName, String value) {
        lastBrief = value;
        if (Test.isRunningTest() && !liveInTest) {
            if (mockText == null) {
                throw new PromptBuilderException('Prompt Builder is not called in Apex tests.');
            }
            return mockText;
        }
        ConnectApi.WrappedValue v = new ConnectApi.WrappedValue();
        v.value = value;
        ConnectApi.EinsteinPromptTemplateGenerationsInput input = new ConnectApi.EinsteinPromptTemplateGenerationsInput();
        input.inputParams = new Map<String, ConnectApi.WrappedValue>{ inputName => v };
        input.isPreview = false;
        input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
        input.additionalConfig.applicationName = 'PromptTemplateGenerationsInvocable';
        try {
            return ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(template, input).generations[0].text;
        } catch (Exception e) {
            throw new PromptBuilderException(friendly(e.getMessage(), template));
        }
    }

    /** The model is asked for bare JSON but may wrap it in a code fence; take the outermost object. */
    private static Map<String, Object> parseObject(String text) {
        Integer a = text == null ? -1 : text.indexOf('{');
        Integer b = text == null ? -1 : text.lastIndexOf('}');
        try {
            return (Map<String, Object>) JSON.deserializeUntyped(text.substring(a, b + 1));
        } catch (Exception e) {
            throw new PromptBuilderException('Prompt Builder replied in an unexpected format.');
        }
    }

    private static String requireText(Map<String, Object> raw, String f) {
        Object v = raw.get(f);
        if (v == null || String.isBlank(String.valueOf(v))) {
            throw new PromptBuilderException('Prompt Builder left out "' + f + '".');
        }
        return String.valueOf(v).trim();
    }

    @TestVisible
    private static String friendly(String msg, String template) {
        String m = msg == null ? '' : msg;
        if (m.containsIgnoreCase('active template version') || m.containsIgnoreCase('not found')) {
            return 'The "' + LABELS.get(template) + '" prompt template is missing or not active (Setup > Prompt Builder).';
        }
        if (m.containsIgnoreCase('permission') || m.containsIgnoreCase('access')) {
            return 'You need the Prompt Template User permission set to use Prompt Builder.';
        }
        return 'Prompt Builder is not available: ' + m.left(160);
    }
}
