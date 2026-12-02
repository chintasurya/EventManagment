import { LightningElement, api } from 'lwc';
import getTestPayment from '@salesforce/apex/AssemvoSiteController.getTestPayment';
import completeTestPayment from '@salesforce/apex/AssemvoSiteController.completeTestPayment';
import { money, errorMessage, siteBaseUrl, navigate } from 'c/assemvoUtils';

// Stands in for a gateway's hosted payment page (Chase, Stripe...). Nothing typed here is
// stored or sent anywhere: only the signed result goes back, like a real gateway webhook.
export default class AssemvoTestPay extends LightningElement {
    @api gatewayRef;
    @api signature;
    info;
    error;
    result;
    busy = false;
    card = '4242 4242 4242 4242';
    remaining = '';

    connectedCallback() { this.load(); }
    disconnectedCallback() { clearInterval(this._timer); }

    async load() {
        try {
            this.info = await getTestPayment({ ref: this.gatewayRef, sig: this.signature });
            this.tick();
            this._timer = setInterval(() => this.tick(), 1000);
        } catch (e) {
            this.error = errorMessage(e);
        }
    }

    tick() {
        if (!this.info || !this.info.holdExpires) { this.remaining = ''; return; }
        const ms = new Date(this.info.holdExpires) - new Date();
        if (ms <= 0) { this.remaining = 'Your seat hold has expired. You can still pay; if the seat was taken you will be refunded.'; return; }
        const m = Math.floor(ms / 60000);
        const s = String(Math.floor((ms % 60000) / 1000)).padStart(2, '0');
        this.remaining = `Your seat is held for ${m}:${s}`;
    }

    get amount() { return this.info ? money(this.info.amount) : ''; }
    get payLabel() { return this.busy ? 'Processing…' : `Pay ${this.amount}`; }
    get pending() { return this.info && this.info.status === 'Initiated'; }
    get alreadyPaid() { return this.info && this.info.status !== 'Initiated'; }

    handleCard(event) { this.card = event.target.value; }

    approve() { this.send('approved'); }
    decline() { this.send('declined'); }

    async send(result) {
        this.busy = true;
        this.error = undefined;
        const digits = (this.card || '').replace(/\D/g, '');
        try {
            const res = await completeTestPayment({
                ref: this.gatewayRef, sig: this.signature, result, last4: digits.slice(-4), returnUrl: siteBaseUrl()
            });
            clearInterval(this._timer);
            if (res.status === 'CONFIRMED' && res.manageToken) {
                navigate(this, { view: 'manage', t: res.manageToken, new: '1' });
            } else {
                this.result = res.message;
            }
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.busy = false;
    }

    home() { navigate(this, {}); }
}
