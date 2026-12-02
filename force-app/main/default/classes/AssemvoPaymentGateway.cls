/**
 * Bring-your-own payment gateway contract. Each gateway (Chase, Stripe, Authorize.net, a test
 * gateway, or a customer's own) implements this interface and is registered in
 * Assemvo_Payment_Gateway__mdt. Card data never reaches Salesforce: gateways use hosted pages.
 */
public interface AssemvoPaymentGateway {
    /** Starts a payment on the gateway and returns where to send the attendee. */
    AssemvoPaymentTypes.PaymentSession createPayment(Assemvo_Payment__c payment, Assemvo_Registration__c registration, String returnUrl);

    /** Verifies and parses a gateway webhook (the signature check happens here). */
    AssemvoPaymentTypes.Outcome parseWebhook(Map<String, String> params, String body);

    /** Refunds all or part of a successful payment. */
    AssemvoPaymentTypes.Outcome refund(Assemvo_Payment__c payment, Decimal amount, String reason);
}
