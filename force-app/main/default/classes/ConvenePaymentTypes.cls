/** Value types shared by all payment gateway adapters. */
public class ConvenePaymentTypes {
    /** Result of creating a payment session on a gateway. */
    public class PaymentSession {
        public String gatewayReference;
        public String redirectUrl;
    }

    /** Result of a webhook or a refund. */
    public class Outcome {
        public Boolean success = false;
        public String gatewayReference;
        public String token;
        public String last4;
        public String message;
    }
}
