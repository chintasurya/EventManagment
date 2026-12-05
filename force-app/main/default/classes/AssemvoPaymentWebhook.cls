/**
 * Public webhook endpoint for real payment gateways: POST /services/apexrest/assemvo/webhook/{GatewayName}.
 * The gateway's adapter verifies the signature; processing is idempotent, so retries are safe.
 */
@RestResource(urlMapping='/assemvo/webhook/*')
global without sharing class AssemvoPaymentWebhook {
    @HttpPost
    global static void receive() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');
        try {
            String gateway = req.requestURI.substringAfterLast('/');
            Assemvo_Payment_Gateway__mdt cfg = Assemvo_Payment_Gateway__mdt.getInstance(gateway);
            if (cfg == null) {
                res.statusCode = 404;
                res.responseBody = Blob.valueOf('{"error":"unknown gateway"}');
                return;
            }
            Map<String, String> params = new Map<String, String>(req.params);
            for (String h : req.headers.keySet()) {
                params.put('header:' + h.toLowerCase(), req.headers.get(h));
            }
            String body = req.requestBody == null ? '' : req.requestBody.toString();
            AssemvoPaymentTypes.Outcome o = AssemvoPaymentRouter.adapterFor(gateway).parseWebhook(params, body);
            if (o.ignored) {
                res.statusCode = 200;
                res.responseBody = Blob.valueOf('{"status":"ignored"}');
                return;
            }
            if (o.gatewayReference == null) {
                res.statusCode = 401;
                res.responseBody = Blob.valueOf('{"error":"invalid signature"}');
                return;
            }
            AssemvoRegistrationService.PaymentResult pr = AssemvoRegistrationService.applyPaymentOutcome(o, null);
            res.statusCode = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(new Map<String, String>{ 'status' => pr.status }));
        } catch (Exception e) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf('{"error":"processing failed"}');
        }
    }
}
