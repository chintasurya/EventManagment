import { LightningElement, api } from 'lwc';
import joinWaitlist from '@salesforce/apex/ConveneSiteController.joinWaitlist';
import { errorMessage, siteBaseUrl } from 'c/conveneUtils';

export default class ConveneWaitlistForm extends LightningElement {
    @api eventId;
    @api sessionId;
    @api sessionName;
    form = { firstName: '', lastName: '', email: '', preferences: '' };
    busy = false;
    done;
    error;

    get title() { return this.sessionName ? `Waitlist: ${this.sessionName}` : 'Join the waitlist'; }

    handleInput(event) { this.form = { ...this.form, [event.target.name]: event.target.value }; }

    close() { this.dispatchEvent(new CustomEvent('close')); }

    async submit() {
        this.error = undefined;
        this.busy = true;
        try {
            this.done = await joinWaitlist({
                requestJson: JSON.stringify({ ...this.form, eventId: this.eventId, sessionId: this.sessionId, returnUrl: siteBaseUrl() })
            });
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.busy = false;
    }
}
