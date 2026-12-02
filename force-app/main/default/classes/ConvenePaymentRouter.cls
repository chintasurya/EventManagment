/**
 * Picks the payment gateway adapter for an event (bring your own gateway). The event's
 * Payment_Gateway__c names a Convene_Payment_Gateway__mdt record; blank uses the default.
 */
public without sharing class ConvenePaymentRouter {
    public static Convene_Payment_Gateway__mdt configFor(String gatewayName) {
        if (String.isNotBlank(gatewayName)) {
            Convene_Payment_Gateway__mdt named = Convene_Payment_Gateway__mdt.getInstance(gatewayName);
            if (named != null) {
                return named;
            }
        }
        for (Convene_Payment_Gateway__mdt g : Convene_Payment_Gateway__mdt.getAll().values()) {
            if (g.Is_Default__c) {
                return g;
            }
        }
        throw new ConveneRegistrationService.ConveneException('No payment gateway is configured.');
    }

    public static ConvenePaymentGateway adapterFor(String gatewayName) {
        Convene_Payment_Gateway__mdt cfg = configFor(gatewayName);
        Type t = Type.forName(cfg.Adapter_Class__c);
        if (t == null) {
            throw new ConveneRegistrationService.ConveneException('Payment adapter not found: ' + cfg.Adapter_Class__c);
        }
        return (ConvenePaymentGateway) t.newInstance();
    }
}
