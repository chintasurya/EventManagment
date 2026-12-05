/**
 * Stripe adapter (test or live mode, decided by the key saved in Event 360 > Settings > Payments).
 * Uses Stripe Checkout, Stripe's hosted payment page, so card data never reaches Salesforce.
 *
 * Flow: register() creates a Checkout Session and sends the attendee to Stripe. Stripe sends them
 * back to the site's stripe-return view, which asks Salesforce to retrieve the session from Stripe
 * (server to server) before confirming. A signed webhook (checkout.session.completed) is also
 * accepted at /services/apexrest/assemvo/webhook/Stripe, so a closed browser still confirms.
 */
public without sharing class AssemvoStripeGateway implements AssemvoPaymentGateway {
    public static final String NAME = 'Stripe';
    private static final String API = 'https://api.stripe.com/v1';
    private static final Integer SIGNATURE_TOLERANCE_SECONDS = 300;

    public class StripeException extends Exception {}

    // ---------- AssemvoPaymentGateway ----------

    public AssemvoPaymentTypes.PaymentSession createPayment(Assemvo_Payment__c payment, Assemvo_Registration__c registration, String returnUrl) {
        Assemvo_Integration_Config__c cfg = requireConfig();
        String eventName = 'Event registration';
        if (registration.Event__c != null) {
            eventName = [SELECT Name FROM Assemvo_Event__c WHERE Id = :registration.Event__c].Name;
        }
        String base = String.isNotBlank(returnUrl) ? returnUrl : AssemvoConfig.siteUrl();
        List<String> form = new List<String>();
        add(form, 'mode', 'payment');
        add(form, 'line_items[0][quantity]', '1');
        add(form, 'line_items[0][price_data][currency]', currency(cfg));
        add(form, 'line_items[0][price_data][unit_amount]', String.valueOf(cents(payment.Amount__c)));
        add(form, 'line_items[0][price_data][product_data][name]', eventName.left(250));
        add(form, 'line_items[0][price_data][product_data][description]',
            ('Registration for ' + registration.First_Name__c + ' ' + registration.Last_Name__c).left(250));
        add(form, 'customer_email', registration.Email__c);
        add(form, 'client_reference_id', payment.Idempotency_Key__c);
        add(form, 'metadata[assemvo_key]', payment.Idempotency_Key__c);
        add(form, 'payment_intent_data[metadata][assemvo_key]', payment.Idempotency_Key__c);
        add(form, 'payment_intent_data[description]', eventName.left(250));
        // Stripe needs at least 30 minutes; the seat hold may be shorter (a late payment takes a free seat or is refunded).
        add(form, 'expires_at', String.valueOf(System.now().addMinutes(31).getTime() / 1000));
        add(form, 'success_url', base + '?view=stripe-return&session_id={CHECKOUT_SESSION_ID}');
        add(form, 'cancel_url', base + '?view=stripe-return&cancelled=1&k=' + payment.Idempotency_Key__c);

        Map<String, Object> s = call('POST', '/checkout/sessions', form, cfg, payment.Idempotency_Key__c);
        AssemvoPaymentTypes.PaymentSession ps = new AssemvoPaymentTypes.PaymentSession();
        ps.gatewayReference = (String) s.get('id');
        ps.redirectUrl = (String) s.get('url');
        return ps;
    }

    public AssemvoPaymentTypes.Outcome parseWebhook(Map<String, String> params, String body) {
        AssemvoPaymentTypes.Outcome o = new AssemvoPaymentTypes.Outcome();
        Assemvo_Integration_Config__c cfg = AssemvoIntegrations.config(AssemvoIntegrations.PAYMENT);
        String secret = cfg == null ? null : cfg.Webhook_Secret__c;
        String header = params.get('header:stripe-signature');
        if (String.isBlank(secret) || !validSignature(header, body, secret, System.now().getTime() / 1000)) {
            o.message = 'Invalid signature';
            return o;
        }
        Map<String, Object> evt = (Map<String, Object>) JSON.deserializeUntyped(body);
        String type = (String) evt.get('type');
        Map<String, Object> obj = (Map<String, Object>) ((Map<String, Object>) evt.get('data')).get('object');
        o.gatewayReference = (String) obj.get('id');
        o.token = obj.get('payment_intent') instanceof String ? (String) obj.get('payment_intent') : null;
        if ((type == 'checkout.session.completed' && obj.get('payment_status') == 'paid') || type == 'checkout.session.async_payment_succeeded') {
            o.success = true;
            o.message = 'Paid';
        } else if (type == 'checkout.session.expired' || type == 'checkout.session.async_payment_failed') {
            o.success = false;
            o.message = type == 'checkout.session.expired' ? 'Checkout expired' : 'Payment failed';
        } else {
            o.ignored = true;
            o.message = 'Ignored event ' + type;
        }
        return o;
    }

    public AssemvoPaymentTypes.Outcome refund(Assemvo_Payment__c payment, Decimal amount, String reason) {
        AssemvoPaymentTypes.Outcome o = new AssemvoPaymentTypes.Outcome();
        try {
            Assemvo_Integration_Config__c cfg = requireConfig();
            String pi = payment.Token__c;
            if (String.isBlank(pi)) {
                throw new StripeException('No Stripe payment intent is stored for this payment.');
            }
            List<String> form = new List<String>();
            add(form, 'payment_intent', pi);
            add(form, 'amount', String.valueOf(cents(amount)));
            add(form, 'reason', 'requested_by_customer');
            add(form, 'metadata[assemvo_reason]', reason == null ? '' : reason.left(200));
            Map<String, Object> r = call('POST', '/refunds', form, cfg, 'refund-' + payment.Id + '-' + cents(amount));
            String status = (String) r.get('status');
            o.success = status == 'succeeded' || status == 'pending';
            o.gatewayReference = (String) r.get('id');
            o.message = 'Refund ' + status;
        } catch (Exception e) {
            o.success = false;
            o.message = e.getMessage();
        }
        return o;
    }

    // ---------- Return page and settings ----------

    /** Retrieves a Checkout Session from Stripe (never trusts the browser) and turns it into an outcome. */
    public AssemvoPaymentTypes.Outcome verifySession(String sessionId) {
        if (String.isBlank(sessionId) || !Pattern.matches('cs_(test|live)_[A-Za-z0-9]{10,200}', sessionId)) {
            throw new StripeException('This payment link is not valid.');
        }
        Map<String, Object> s = call('GET', '/checkout/sessions/' + sessionId + '?expand%5B%5D=payment_intent.latest_charge', null, requireConfig(), null);
        return outcomeFromSession(s);
    }

    public static AssemvoPaymentTypes.Outcome outcomeFromSession(Map<String, Object> s) {
        AssemvoPaymentTypes.Outcome o = new AssemvoPaymentTypes.Outcome();
        o.gatewayReference = (String) s.get('id');
        String paymentStatus = (String) s.get('payment_status');
        String status = (String) s.get('status');
        Object pi = s.get('payment_intent');
        if (pi instanceof Map<String, Object>) {
            Map<String, Object> intent = (Map<String, Object>) pi;
            o.token = (String) intent.get('id');
            Object charge = intent.get('latest_charge');
            if (charge instanceof Map<String, Object>) {
                Map<String, Object> details = (Map<String, Object>) ((Map<String, Object>) charge).get('payment_method_details');
                Map<String, Object> card = details == null ? null : (Map<String, Object>) details.get('card');
                o.last4 = card == null ? null : (String) card.get('last4');
            }
        } else if (pi instanceof String) {
            o.token = (String) pi;
        }
        if (paymentStatus == 'paid' || paymentStatus == 'no_payment_required') {
            o.success = true;
            o.message = 'Paid';
        } else if (status == 'expired') {
            o.message = 'Checkout expired';
        } else {
            o.pending = true;
            o.message = 'Payment not completed yet';
        }
        return o;
    }

    /** Ends an open Checkout Session when the attendee clicks Back on Stripe's page (best effort). */
    public void expireSession(String sessionId) {
        try {
            call('POST', '/checkout/sessions/' + sessionId + '/expire', new List<String>(), requireConfig(), null);
        } catch (Exception e) {
            // Already completed or expired: nothing to do.
        }
    }

    /** Checks a key by reading the account balance. Returns a message for the settings screen. */
    public static String testConnection(Assemvo_Integration_Config__c cfg) {
        Map<String, Object> b = call('GET', '/balance', null, cfg, null);
        Boolean live = b.get('livemode') == true;
        String available = '';
        for (Object o : (List<Object>) b.get('available')) {
            Map<String, Object> m = (Map<String, Object>) o;
            available += (available == '' ? '' : ', ') + (((Decimal) m.get('amount')) / 100).setScale(2) + ' ' + ((String) m.get('currency')).toUpperCase();
        }
        return 'Connected to Stripe in ' + (live ? 'LIVE' : 'test') + ' mode. Available balance: ' + (available == '' ? '0' : available) + '.';
    }

    // ---------- Helpers ----------

    public static Boolean validSignature(String header, String body, String secret, Long nowSeconds) {
        if (String.isBlank(header) || body == null) {
            return false;
        }
        String t;
        List<String> sigs = new List<String>();
        for (String part : header.split(',')) {
            String k = part.substringBefore('=').trim();
            String v = part.substringAfter('=').trim();
            if (k == 't') {
                t = v;
            } else if (k == 'v1') {
                sigs.add(v);
            }
        }
        if (t == null || sigs.isEmpty() || !t.isNumeric() || Math.abs(nowSeconds - Long.valueOf(t)) > SIGNATURE_TOLERANCE_SECONDS) {
            return false;
        }
        String expected = EncodingUtil.convertToHex(Crypto.generateMac('HmacSHA256', Blob.valueOf(t + '.' + body), Blob.valueOf(secret)));
        for (String s : sigs) {
            if (s == expected) {
                return true;
            }
        }
        return false;
    }

    private static Assemvo_Integration_Config__c requireConfig() {
        Assemvo_Integration_Config__c cfg = AssemvoIntegrations.config(AssemvoIntegrations.PAYMENT);
        if (cfg == null || cfg.Provider__c != NAME || String.isBlank(cfg.Secret_Key__c)) {
            throw new StripeException('Stripe is not set up. Add the secret key in Event 360 > Settings > Payments.');
        }
        return cfg;
    }

    private static String currency(Assemvo_Integration_Config__c cfg) {
        return String.isBlank(cfg.Currency__c) ? 'usd' : cfg.Currency__c.toLowerCase();
    }

    public static Long cents(Decimal amount) {
        return (amount == null ? 0 : amount * 100).setScale(0, RoundingMode.HALF_UP).longValue();
    }

    private static void add(List<String> form, String key, String value) {
        if (value != null) {
            form.add(EncodingUtil.urlEncode(key, 'UTF-8') + '=' + EncodingUtil.urlEncode(value, 'UTF-8'));
        }
    }

    private static Map<String, Object> call(String method, String path, List<String> form, Assemvo_Integration_Config__c cfg, String idempotencyKey) {
        HttpRequest req = new HttpRequest();
        req.setEndpoint(API + path);
        req.setMethod(method);
        req.setTimeout(30000);
        req.setHeader('Authorization', 'Bearer ' + cfg.Secret_Key__c);
        if (form != null) {
            req.setHeader('Content-Type', 'application/x-www-form-urlencoded');
            req.setBody(String.join(form, '&'));
        }
        if (String.isNotBlank(idempotencyKey)) {
            req.setHeader('Idempotency-Key', idempotencyKey);
        }
        HttpResponse res = new Http().send(req);
        Map<String, Object> body;
        try {
            body = (Map<String, Object>) JSON.deserializeUntyped(res.getBody());
        } catch (Exception e) {
            throw new StripeException('Stripe returned an unexpected response (HTTP ' + res.getStatusCode() + ').');
        }
        if (res.getStatusCode() >= 300) {
            Map<String, Object> err = body.get('error') instanceof Map<String, Object> ? (Map<String, Object>) body.get('error') : new Map<String, Object>();
            throw new StripeException('Stripe: ' + (err.get('message') != null ? (String) err.get('message') : 'HTTP ' + res.getStatusCode()));
        }
        return body;
    }
}
