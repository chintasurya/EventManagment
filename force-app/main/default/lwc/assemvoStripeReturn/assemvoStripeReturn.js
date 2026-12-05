import { LightningElement, api } from 'lwc';
import completeStripePayment from '@salesforce/apex/AssemvoSiteController.completeStripePayment';
import cancelStripePayment from '@salesforce/apex/AssemvoSiteController.cancelStripePayment';
import { errorMessage, siteBaseUrl, navigate } from 'c/assemvoUtils';

// Landing view after Stripe Checkout. Salesforce re-reads the session from Stripe before
// confirming, so nothing in this URL is trusted on its own.
export default class AssemvoStripeReturn extends LightningElement {
    @api sessionId;
    @api cancelled;
    @api paymentKey;
    busy = true;
    message;
    error;
    tries = 0;

    connectedCallback() { this.run(); }
    disconnectedCallback() { clearTimeout(this._t); }

    async run() {
        this.busy = true;
        try {
            const res = this.cancelled
                ? await cancelStripePayment({ key: this.paymentKey, returnUrl: siteBaseUrl() })
                : await completeStripePayment({ sessionId: this.sessionId, returnUrl: siteBaseUrl() });
            if (res.status === 'CONFIRMED' && res.manageToken) {
                navigate(this, { view: 'manage', t: res.manageToken, new: '1' });
                return;
            }
            if (res.status === 'PENDING' && this.tries < 5) {
                this.tries += 1;
                this.message = 'Waiting for Stripe to confirm your payment…';
                this._t = setTimeout(() => this.run(), 2000);
                return;
            }
            this.message = res.status === 'CONFIRMED'
                ? 'Your payment is confirmed. Your confirmation email has the QR code and a link to manage your booking.'
                : res.message;
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.busy = false;
    }

    get waitingText() { return this.message || (this.cancelled ? 'Releasing your seat…' : 'Checking your payment with Stripe…'); }
    get title() { return this.cancelled ? 'Payment cancelled' : 'Payment'; }
    home() { navigate(this, {}); }
}
