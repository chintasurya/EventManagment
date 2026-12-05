/**
 * Picks the payment gateway adapter for an event (bring your own gateway). The event's
 * Payment_Gateway__c names a Assemvo_Payment_Gateway__mdt record; blank uses Stripe when it is
 * switched on in Event 360 > Settings > Payments, otherwise the default gateway.
 */
public without sharing class AssemvoPaymentRouter {
    public static Assemvo_Payment_Gateway__mdt configFor(String gatewayName) {
        if (String.isNotBlank(gatewayName)) {
            Assemvo_Payment_Gateway__mdt named = Assemvo_Payment_Gateway__mdt.getInstance(gatewayName);
            if (named != null) {
                return named;
            }
        }
        if (AssemvoIntegrations.active(AssemvoIntegrations.PAYMENT, AssemvoIntegrations.STRIPE) != null) {
            Assemvo_Payment_Gateway__mdt stripe = Assemvo_Payment_Gateway__mdt.getInstance(AssemvoStripeGateway.NAME);
            if (stripe != null) {
                return stripe;
            }
        }
        for (Assemvo_Payment_Gateway__mdt g : Assemvo_Payment_Gateway__mdt.getAll().values()) {
            if (g.Is_Default__c) {
                return g;
            }
        }
        throw new AssemvoRegistrationService.AssemvoException('No payment gateway is configured.');
    }

    public static AssemvoPaymentGateway adapterFor(String gatewayName) {
        Assemvo_Payment_Gateway__mdt cfg = configFor(gatewayName);
        Type t = Type.forName(cfg.Adapter_Class__c);
        if (t == null) {
            throw new AssemvoRegistrationService.AssemvoException('Payment adapter not found: ' + cfg.Adapter_Class__c);
        }
        return (AssemvoPaymentGateway) t.newInstance();
    }
}
