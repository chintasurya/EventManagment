/**
 * Bring-your-own payment gateway contract. Each gateway (Chase, Stripe, Authorize.net, a test
 * gateway, or a customer's own) implements this interface and is registered in
 * Convene_Payment_Gateway__mdt. Card data never reaches Salesforce: gateways use hosted pages.
 */
public interface ConvenePaymentGateway {
    /** Starts a payment on the gateway and returns where to send the attendee. */
    ConvenePaymentTypes.PaymentSession createPayment(Convene_Payment__c payment, Convene_Registration__c registration, String returnUrl);

    /** Verifies and parses a gateway webhook (the signature check happens here). */
    ConvenePaymentTypes.Outcome parseWebhook(Map<String, String> params, String body);

    /** Refunds all or part of a successful payment. */
    ConvenePaymentTypes.Outcome refund(Convene_Payment__c payment, Decimal amount, String reason);
}
