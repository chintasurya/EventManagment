/**
 * Public webhook endpoint for real payment gateways: POST /services/apexrest/convene/webhook/{GatewayName}.
 * The gateway's adapter verifies the signature; processing is idempotent, so retries are safe.
 */
@RestResource(urlMapping='/convene/webhook/*')
global without sharing class ConvenePaymentWebhook {
    @HttpPost
    global static void receive() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        try {
            String gateway = req.requestURI.substringAfterLast('/');
            Convene_Payment_Gateway__mdt cfg = Convene_Payment_Gateway__mdt.getInstance(gateway);
            if (cfg == null) {
                res.statusCode = 404;
                res.responseBody = Blob.valueOf('{"error":"unknown gateway"}');
                return;
            }
            Map<String, String> params = new Map<String, String>(req.params);
            String body = req.requestBody == null ? '' : req.requestBody.toString();
            ConvenePaymentTypes.Outcome o = ConvenePaymentRouter.adapterFor(gateway).parseWebhook(params, body);
            if (o.gatewayReference == null) {
                res.statusCode = 401;
                res.responseBody = Blob.valueOf('{"error":"invalid signature"}');
                return;
            }
            ConveneRegistrationService.PaymentResult pr = ConveneRegistrationService.applyPaymentOutcome(o, null);
            res.statusCode = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{ 'status' => pr.status }));
        } catch (Exception e) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf('{"error":"processing failed"}');
        }
    }
}
