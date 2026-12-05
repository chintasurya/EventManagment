/** Value types shared by all payment gateway adapters. */
public class AssemvoPaymentTypes {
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
        /** The attendee has not finished paying yet (nothing to apply). */
        public Boolean pending = false;
        /** A webhook event this adapter does not act on (acknowledge it, change nothing). */
        public Boolean ignored = false;
    }
}
