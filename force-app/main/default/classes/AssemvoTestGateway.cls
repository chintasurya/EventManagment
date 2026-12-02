/**
 * Test gateway that behaves like a real hosted-page gateway, so the full paid flow can be
 * demonstrated without a merchant account. The "hosted page" is the Assemvo site's pay view;
 * results come back signed (HMAC-SHA256) exactly like a real gateway webhook.
 */
public without sharing class AssemvoTestGateway implements AssemvoPaymentGateway {
    public static final String NAME = 'Test_Gateway';

    private static String secret() {
        Assemvo_Payment_Gateway__mdt cfg = AssemvoPaymentRouter.configFor(NAME);
        return String.isNotBlank(cfg.Signing_Secret__c) ? cfg.Signing_Secret__c : 'assemvo-test-secret';
    }

    public static String sign(String value) {
        Blob mac = Crypto.generateMac('HmacSHA256', Blob.valueOf(value), Blob.valueOf(secret()));
        return EncodingUtil.convertToHex(mac);
    }

    public AssemvoPaymentTypes.PaymentSession createPayment(Assemvo_Payment__c payment, Assemvo_Registration__c registration, String returnUrl) {
        AssemvoPaymentTypes.PaymentSession s = new AssemvoPaymentTypes.PaymentSession();
        s.gatewayReference = 'TG-' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 20).toUpperCase();
        String base = String.isNotBlank(returnUrl) ? returnUrl : '';
        s.redirectUrl = base + '?view=pay&ref=' + s.gatewayReference + '&sig=' + sign(s.gatewayReference);
        return s;
    }

    public AssemvoPaymentTypes.Outcome parseWebhook(Map<String, String> params, String body) {
        AssemvoPaymentTypes.Outcome o = new AssemvoPaymentTypes.Outcome();
        String ref = params.get('ref');
        String result = params.get('result');
        String sig = params.get('sig');
        if (String.isBlank(ref) || String.isBlank(sig) || sign(ref) != sig) {
            o.message = 'Invalid signature';
            return o;
        }
        o.gatewayReference = ref;
        String last4 = params.get('last4');
        o.last4 = (last4 != null && Pattern.matches('[0-9]{4}', last4)) ? last4 : '4242';
        o.token = 'tok_' + ref.toLowerCase();
        o.success = result == 'approved';
        o.message = o.success ? 'Approved' : 'Declined';
        return o;
    }

    public AssemvoPaymentTypes.Outcome refund(Assemvo_Payment__c payment, Decimal amount, String reason) {
        AssemvoPaymentTypes.Outcome o = new AssemvoPaymentTypes.Outcome();
        o.success = true;
        o.gatewayReference = 'TG-RF-' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 16).toUpperCase();
        o.message = 'Refunded';
        return o;
    }
}
