import { LightningElement, api } from 'lwc';
import getBooking from '@salesforce/apex/AssemvoSiteController.getBooking';
import cancelBooking from '@salesforce/apex/AssemvoSiteController.cancelBooking';
import updateSessions from '@salesforce/apex/AssemvoSiteController.updateSessions';
import { fmtDate, fmtTime, fmtRange, money, errorMessage, siteBaseUrl, googleCalendarLink, navigate, artFor } from 'c/assemvoUtils';

// Opened from the secure link in the confirmation email (no login): view, change sessions, cancel.
export default class AssemvoManageBooking extends LightningElement {
    @api token;
    @api justBooked;
    b;
    picks = new Set();
    error;
    info;
    busy = false;
    confirmCancel = false;
    editing = false;

    connectedCallback() { this.load(); }

    async load() {
        try {
            this.b = await getBooking({ token: this.token });
            this.picks = new Set(this.b.sessions.filter((s) => s.selected).map((s) => s.id));
        } catch (e) {
            this.error = errorMessage(e);
        }
    }

    get heroStyle() {
        const t = (this.b && this.b.theme) || { color: '#3b2a6b' };
        return `background-image:url('${artFor(this.b)}');--c:${t.color}`;
    }
    get isNew() { return this.justBooked === '1' && this.b && this.b.status === 'Confirmed'; }
    get when() { return this.b ? fmtRange(this.b.start, this.b.end) : ''; }
    get paid() { return this.b ? money(this.b.amount) : ''; }
    get statusCls() { return 'status s-' + (this.b ? this.b.status.toLowerCase().replace(/\s/g, '-') : ''); }
    get mySessions() {
        return this.b ? this.b.sessions.filter((s) => s.selected).map((s) => ({ ...s, label: `${fmtDate(s.start, { weekday: 'short', month: 'short', day: 'numeric' })}, ${fmtTime(s.start)}` })) : [];
    }
    get hasMySessions() { return this.mySessions.length > 0; }
    get hasAnySessions() { return this.b && this.b.sessions.length > 0; }
    get allSessions() {
        return (this.b ? this.b.sessions : []).map((s) => {
            const sel = this.picks.has(s.id);
            return { ...s, sel, cls: 'sess' + (sel ? ' sel' : '') + (s.full && !sel ? ' dis' : ''),
                label: `${fmtDate(s.start, { weekday: 'short', month: 'short', day: 'numeric' })}, ${fmtTime(s.start)} to ${fmtTime(s.end)}`,
                note: s.full && !sel ? 'Full' : '' };
        });
    }
    get calendarLink() { return this.b ? googleCalendarLink(this.b.eventName, this.b.start, this.b.end, this.b.joinLink ? 'Join online: ' + this.b.joinLink : '', this.b.venue) : null; }
    get canChange() { return this.b && this.b.canChange; }
    get hasQr() { return this.b && this.b.qr && this.b.qr.length > 0; }
    get qrView() { return this.hasQr ? `0 0 ${this.b.qr.length + 8} ${this.b.qr.length + 8}` : null; }
    get qrPath() {
        if (!this.hasQr) return null;
        let d = '';
        this.b.qr.forEach((row, y) => {
            for (let x = 0; x < row.length; x++) {
                if (row[x] === '1') d += `M${x + 4} ${y + 4}h1v1h-1z`;
            }
        });
        return d;
    }
    get showEdit() { return this.canChange && this.hasAnySessions; }

    startEdit() { this.editing = true; this.info = undefined; }
    stopEdit() { this.editing = false; this.picks = new Set(this.b.sessions.filter((s) => s.selected).map((s) => s.id)); }

    toggle(event) {
        const id = event.currentTarget.dataset.id;
        const s = this.b.sessions.find((x) => x.id === id);
        const next = new Set(this.picks);
        if (next.has(id)) next.delete(id);
        else if (!s.full) next.add(id);
        this.picks = next;
    }

    async save() {
        this.busy = true;
        this.error = undefined;
        try {
            await updateSessions({ token: this.token, sessionIds: Array.from(this.picks), returnUrl: siteBaseUrl() });
            this.editing = false;
            this.info = 'Your sessions were updated. We emailed you the new agenda.';
            await this.load();
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.busy = false;
    }

    askCancel() { this.confirmCancel = true; }
    keep() { this.confirmCancel = false; }

    async doCancel() {
        this.busy = true;
        this.error = undefined;
        try {
            await cancelBooking({ token: this.token, returnUrl: siteBaseUrl() });
            this.confirmCancel = false;
            this.info = Number(this.b.amount) > 0
                ? 'Your registration is cancelled and a refund has been issued. We emailed you a confirmation.'
                : 'Your registration is cancelled. We emailed you a confirmation.';
            await this.load();
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.busy = false;
    }

    home() { navigate(this, {}); }
}
