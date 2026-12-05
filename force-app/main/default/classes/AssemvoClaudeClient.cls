/**
 * Optional generative AI for AI Studio, through the Claude Messages API. The API key is saved
 * in Event 360 > Settings > AI (encrypted, never sent to the browser). Without a key, AI Studio
 * uses its built-in rules and templates instead.
 */
public with sharing class AssemvoClaudeClient {
    public static final String DEFAULT_MODEL = 'claude-opus-5-5';
    private static final String API = 'https://api.anthropic.com/v1';
    private static final String API_VERSION = '2026-10-21';

    public class ClaudeException extends Exception {}

    public static Assemvo_Integration_Config__c activeConfig() {
        return AssemvoIntegrations.active(AssemvoIntegrations.AI, AssemvoIntegrations.CLAUDE);
    }

    public static String model(Assemvo_Integration_Config__c cfg) {
        return cfg == null || String.isBlank(cfg.Model__c) ? DEFAULT_MODEL : cfg.Model__c.trim();
    }

    /**
     * One request that must come back as JSON matching the schema (structured outputs).
     * Returns the parsed object.
     */
    public static Map<String, Object> generateJson(String sys, String prompt, Map<String, Object> schema, Integer maxTokens) {
        Assemvo_Integration_Config__c cfg = activeConfig();
        if (cfg == null) {
            throw new ClaudeException('Claude is not switched on. Add an API key in Event 360 > Settings > AI.');
        }
        String m = model(cfg);
        Map<String, Object> body = new Map<String, Object>{
            'model' => m,
            'max_tokens' => maxTokens,
            'system' => sys,
            'messages' => new List<Object>{ new Map<String, Object>{ 'role' => 'user', 'content' => prompt } },
            'output_config' => new Map<String, Object>{
                'effort' => 'low',
                'format' => new Map<String, Object>{ 'type' => 'json_schema', 'schema' => schema }
            }
        };
        Boolean fallbacks = supportsDefaultFallbacks(m);
        if (fallbacks) {
            // If a safety classifier declines, the API retries on a suitable model in the same call.
            body.put('fallbacks', 'default');
        }
        HttpRequest req = request('POST', '/messages', cfg);
        if (fallbacks) {
            req.setHeader('anthropic-beta', 'server-side-fallback-2026-07-01');
        }
        req.setBody(JSON.serialize(body));
        Map<String, Object> res = send(req);

        String stop = (String) res.get('stop_reason');
        if (stop == 'refusal') {
            throw new ClaudeException('Claude declined this request. Try different wording.');
        }
        if (stop == 'max_tokens') {
            throw new ClaudeException('Claude ran out of room before finishing. Try again.');
        }
        for (Object blk : (List<Object>) res.get('content')) {
            Map<String, Object> b = (Map<String, Object>) blk;
            if (b.get('type') == 'text') {
                return (Map<String, Object>) JSON.deserializeUntyped((String) b.get('text'));
            }
        }
        throw new ClaudeException('Claude returned no text.');
    }

    /** Checks the key and model without generating anything (reads the model's details). */
    public static String testConnection(Assemvo_Integration_Config__c cfg) {
        Map<String, Object> res = send(request('GET', '/models/' + EncodingUtil.urlEncode(model(cfg), 'UTF-8'), cfg));
        String name = (String) res.get('display_name');
        return 'Connected to Claude. Model: ' + (String.isBlank(name) ? model(cfg) : name) + '.';
    }

    private static Boolean supportsDefaultFallbacks(String m) {
        return m.startsWith('claude-opus-5') || m.startsWith('claude-fable-5') || m == 'claude-sonnet-5-5';
    }

    private static HttpRequest request(String method, String path, Assemvo_Integration_Config__c cfg) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(API + path);
        req.setMethod(method);
        req.setTimeout(120000);
        req.setHeader('x-api-key', cfg.Secret_Key__c);
        req.setHeader('anthropic-version', API_VERSION);
        req.setHeader('content-type', 'application/json');
        return req;
    }

    private static Map<String, Object> send(HttpRequest req) {
        HttpResponse res = new Http().send(req);
        Map<String, Object> body;
        try {
            body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        } catch (Exception e) {
            throw new ClaudeException('Claude returned an unexpected response (HTTP ' + res.getStatusCode() + ').');
        }
        if (res.getStatusCode() >= 300) {
            Map<String, Object> err = body.get('error') instanceof Map<String, Object> ? (Map<String, Object>) body.get('error') : new Map<String, Object>();
            throw new ClaudeException('Claude API: ' + (err.get('message') != null ? (String) err.get('message') : 'HTTP ' + res.getStatusCode()));
        }
        return body;
    }
}
