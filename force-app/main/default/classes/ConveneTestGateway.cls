/**
 * Test gateway that behaves like a real hosted-page gateway, so the full paid flow can be
 * demonstrated without a merchant account. The "hosted page" is the Convene site's pay view;
 * results come back signed (HMAC-SHA256) exactly like a real gateway webhook.
 */
public without sharing class ConveneTestGateway implements ConvenePaymentGateway {
    public static final String NAME = 'Test_Gateway';

    private static String secret() {
        Convene_Payment_Gateway__mdt cfg = ConvenePaymentRouter.configFor(NAME);
        return String.isNotBlank(cfg.Signing_Secret__c) ? cfg.Signing_Secret__c : 'convene-test-secret';
    }

    public static String sign(String value) {
        Blob mac = Crypto.generateMac('HmacSHA256', Blob.valueOf(value), Blob.valueOf(secret()));
        return EncodingUtil.convertToHex(mac);
    }

    public ConvenePaymentTypes.PaymentSession createPayment(Convene_Payment__c payment, Convene_Registration__c registration, String returnUrl) {
        ConvenePaymentTypes.PaymentSession s = new ConvenePaymentTypes.PaymentSession();
        s.gatewayReference = 'TG-' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 20).toUpperCase();
        String base = String.isNotBlank(returnUrl) ? returnUrl : '';
        s.redirectUrl = base + '?view=pay&ref=' + s.gatewayReference + '&sig=' + sign(s.gatewayReference);
        return s;
    }

    public ConvenePaymentTypes.Outcome parseWebhook(Map<String, String> params, String body) {
        ConvenePaymentTypes.Outcome o = new ConvenePaymentTypes.Outcome();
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

    public ConvenePaymentTypes.Outcome refund(Convene_Payment__c payment, Decimal amount, String reason) {
        ConvenePaymentTypes.Outcome o = new ConvenePaymentTypes.Outcome();
        o.success = true;
        o.gatewayReference = 'TG-RF-' + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).substring(0, 16).toUpperCase();
        o.message = 'Refunded';
        return o;
    }
}
