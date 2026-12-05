import { LightningElement, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { deleteRecord } from 'lightning/uiRecordApi';
import { getBarcodeScanner } from 'lightning/mobileCapabilities';
import FORM_FACTOR from '@salesforce/client/formFactor';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import listEvents from '@salesforce/apex/AssemvoStaffController.listEvents';
import getEvent360 from '@salesforce/apex/AssemvoStaffController.getEvent360';
import checkIn from '@salesforce/apex/AssemvoStaffController.checkIn';
import setAttendance from '@salesforce/apex/AssemvoStaffController.setAttendance';
import cancelRegistration from '@salesforce/apex/AssemvoStaffController.cancelRegistration';
import sendNoShowEmails from '@salesforce/apex/AssemvoStaffController.sendNoShowEmails';
import inviteWaitlist from '@salesforce/apex/AssemvoStaffController.inviteWaitlist';
import setStatus from '@salesforce/apex/AssemvoStaffController.setStatus';
import getQr from '@salesforce/apex/AssemvoStaffController.getQr';

const FILTERS = ['Upcoming', 'Past', 'Draft', 'All'];
const ATTENDEE_FILTERS = ['All', 'Checked in', 'Not checked in', 'Pending payment', 'Cancelled'];
const EVENT_FIELDS = ['Name', 'Type__c', 'Format__c', 'Status__c', 'Start__c', 'End__c', 'Venue__c', 'Capacity__c', 'Summary__c', 'Description__c',
    'Registration_Opens__c', 'Registration_Closes__c', 'Online_Join_Link__c', 'Waitlist_Enabled__c', 'Image_URL__c', 'Payment_Gateway__c', 'Business_Unit__c'];
const SESSION_FIELDS = ['Name', 'Start__c', 'End__c', 'Room__c', 'Track__c', 'Capacity__c', 'CME_Credits__c', 'Online_Join_Link__c', 'Abstract__c'];
const TICKET_FIELDS = ['Name', 'Price__c', 'Audience__c', 'Active__c', 'Sort_Order__c'];

/**
 * Event 360: one place for staff to see and run every event. Records live in Assemvo objects but
 * staff never need the standard record pages: create, edit, check in and follow up from here.
 * Scanning an attendee's QR code with a phone camera opens this page with ?c__checkin=CODE.
 */
export default class AssemvoEvent360 extends LightningElement {
    events = [];
    filter = 'Upcoming';
    search = '';
    selectedId;
    data;
    loadingList = true;
    loadingDetail = false;
    activeTab = 'attendees';
    attendeeFilter = 'All';
    attendeeSearch = '';
    eventFormMode; // 'new' | 'edit'
    sessionEditId; // record id, or 'new'
    ticketEditId;
    checkInInput = '';
    checkInResult;
    checkingIn = false;
    qrFor;
    qrRows;
    lastScanned;
    eventFields = EVENT_FIELDS;
    sessionFields = SESSION_FIELDS;
    ticketFields = TICKET_FIELDS;
    isPhone = FORM_FACTOR === 'Small';
    scanner;

    connectedCallback() {
        this.loadEvents();
        try {
            this.scanner = getBarcodeScanner();
        } catch (e) {
            this.scanner = null;
        }
    }

    @wire(CurrentPageReference)
    handlePageRef(ref) {
        const state = (ref && ref.state) || {};
        if (state.c__eventId && state.c__eventId !== this.selectedId) {
            this.selectEvent(state.c__eventId);
        }
        if (state.c__checkin && state.c__checkin !== this.lastScanned) {
            this.lastScanned = state.c__checkin;
            this.activeTab = 'checkin';
            this.doCheckIn(state.c__checkin);
        }
    }

    // ---------- data ----------

    async loadEvents() {
        this.loadingList = true;
        try {
            this.events = await listEvents({ search: this.search, filter: this.filter });
            if (!this.selectedId && this.events.length && !this.isPhone) {
                this.selectEvent(this.events[0].id);
            }
        } catch (e) {
            this.toast('Could not load events', this.msg(e), 'error');
        }
        this.loadingList = false;
    }

    async selectEvent(id) {
        this.selectedId = id;
        this.sessionEditId = undefined;
        this.ticketEditId = undefined;
        await this.loadDetail();
    }

    async loadDetail() {
        if (!this.selectedId) return;
        this.loadingDetail = true;
        try {
            this.data = await getEvent360({ eventId: this.selectedId });
        } catch (e) {
            this.toast('Could not load event', this.msg(e), 'error');
        }
        this.loadingDetail = false;
    }

    async refreshAll() {
        await Promise.all([this.loadDetail(), this.loadEvents()]);
    }

    // ---------- formatting ----------

    fmt(value, withTime = true) {
        if (!value) return '';
        const opts = withTime
            ? { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: TIME_ZONE }
            : { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', timeZone: TIME_ZONE };
        return new Intl.DateTimeFormat(undefined, opts).format(new Date(value));
    }

    time(value) {
        return value ? new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit', timeZone: TIME_ZONE }).format(new Date(value)) : '';
    }

    money(v) {
        return new Intl.NumberFormat(undefined, { style: 'currency', currency: 'USD' }).format(v || 0);
    }

    // ---------- list ----------

    get filterButtons() {
        return FILTERS.map((f) => ({ label: f, variant: f === this.filter ? 'brand' : 'neutral' }));
    }

    get eventCards() {
        return this.events.map((e) => {
            const pct = e.capacity ? Math.min(100, Math.round((e.registered / e.capacity) * 100)) : 0;
            return {
                ...e,
                when: this.fmt(e.start, false),
                cls: 'ev' + (e.id === this.selectedId ? ' on' : ''),
                statusCls: 'pill s-' + (e.status || '').toLowerCase(),
                fill: `width:${pct}%`,
                seats: e.capacity ? `${e.registered} / ${e.capacity} registered` : `${e.registered} registered`,
                extra: e.ended ? `${e.attended} attended` : (e.waitlist ? `${e.waitlist} waiting` : '')
            };
        });
    }

    get hasEvents() { return this.events.length > 0; }
    get showList() { return !this.isPhone || !this.selectedId; }
    get showDetail() { return !!this.data && (!this.isPhone || !!this.selectedId); }
    get noSelection() { return !this.isPhone && !this.data && !this.loadingDetail; }
    get listCls() { return 'list' + (this.isPhone ? ' phone' : ''); }

    handleSearch(e) {
        this.search = e.target.value;
        clearTimeout(this._t);
        this._t = setTimeout(() => this.loadEvents(), 300);
    }

    handleFilter(e) {
        this.filter = e.target.label;
        this.loadEvents();
    }

    handlePick(e) {
        this.selectEvent(e.currentTarget.dataset.id);
    }

    backToList() {
        this.selectedId = undefined;
        this.data = undefined;
    }

    // ---------- header and KPIs ----------

    get ev() { return this.data ? this.data.event : {}; }
    get k() { return this.data ? this.data.kpis : {}; }
    get when() { return this.ev.start ? `${this.fmt(this.ev.start)} to ${this.fmt(this.ev.end)}` : 'Date to be announced'; }
    get statusCls() { return 'pill s-' + (this.ev.status || '').toLowerCase(); }
    get isPublished() { return this.ev.status === 'Published'; }
    get publishLabel() { return this.isPublished ? 'Unpublish' : 'Publish'; }
    get tiles() {
        const k = this.k;
        const t = [
            { key: 'reg', label: 'Registered', value: k.capacity ? `${k.registered} / ${k.capacity}` : `${k.registered}`, cls: 'tile' },
            { key: 'att', label: 'Attended', value: `${k.attended}`, cls: 'tile good' },
            this.ev.ended
                ? { key: 'ns', label: 'No-shows', value: `${k.noShows}`, sub: k.noShowEmailsSent ? `${k.noShowEmailsSent} follow-ups sent` : 'Follow-ups not sent', cls: 'tile warn' }
                : { key: 'ns', label: 'Not checked in yet', value: `${k.notYetCheckedIn}`, cls: 'tile' },
            { key: 'wl', label: 'Waitlist', value: `${k.waitlist}`, cls: 'tile' },
            { key: 'rev', label: 'Revenue (net)', value: this.money(k.revenue), sub: k.refunded ? `${this.money(k.refunded)} refunded` : '', cls: 'tile' },
            { key: 'can', label: 'Cancelled', value: `${k.cancelled}`, sub: k.pending ? `${k.pending} paying now` : '', cls: 'tile' }
        ];
        return t;
    }
    get attendPct() { return this.k.registered ? Math.round((this.k.attended / this.k.registered) * 100) : 0; }
    get attendStyle() { return `width:${this.attendPct}%`; }
    get attendLabel() { return `${this.k.attended} of ${this.k.registered} registered have checked in (${this.attendPct}%)`; }

    // ---------- attendees ----------

    get attendeeFilterOptions() { return ATTENDEE_FILTERS.map((f) => ({ label: f, value: f })); }

    get attendees() {
        if (!this.data) return [];
        const term = this.attendeeSearch.toLowerCase();
        return this.data.attendees
            .filter((a) => !term || `${a.name} ${a.email} ${a.number} ${a.code || ''}`.toLowerCase().includes(term))
            .filter((a) => {
                switch (this.attendeeFilter) {
                    case 'Checked in': return a.attended;
                    case 'Not checked in': return a.status === 'Confirmed' && !a.attended;
                    case 'Pending payment': return a.status === 'Pending Payment';
                    case 'Cancelled': return a.status === 'Cancelled';
                    default: return true;
                }
            })
            .map((a) => ({
                ...a,
                statusCls: 'pill s-' + a.status.toLowerCase().replace(/\s/g, '-'),
                confirmed: a.status === 'Confirmed',
                checkLabel: a.attended ? `Checked in ${this.time(a.attendedAt)}` : 'Check in',
                checkVariant: a.attended ? 'success' : 'brand-outline',
                noShow: this.ev.ended && a.status === 'Confirmed' && !a.attended,
                amountLabel: a.amount ? this.money(a.amount) : 'Free'
            }));
    }
    get hasAttendees() { return this.attendees.length > 0; }
    get attendeeCount() { return this.attendees.length; }

    handleAttendeeSearch(e) { this.attendeeSearch = e.target.value || ''; }
    handleAttendeeFilter(e) { this.attendeeFilter = e.detail.value; }

    async toggleAttendance(e) {
        const id = e.target.dataset.id;
        const a = this.data.attendees.find((x) => x.id === id);
        try {
            await setAttendance({ registrationId: id, attended: !a.attended });
            await this.loadDetail();
        } catch (err) {
            this.toast('Could not update attendance', this.msg(err), 'error');
        }
    }

    async handleAttendeeAction(e) {
        const id = e.target.dataset.id;
        const action = e.detail.value;
        if (action === 'qr') {
            this.qrFor = this.data.attendees.find((x) => x.id === id);
            try {
                this.qrRows = await getQr({ registrationId: id });
            } catch (err) {
                this.toast('Could not load QR code', this.msg(err), 'error');
            }
        } else if (action === 'cancel') {
            // eslint-disable-next-line no-alert
            if (!window.confirm('Cancel this registration? Paid tickets are refunded and the attendee is emailed.')) return;
            try {
                await cancelRegistration({ registrationId: id });
                this.toast('Registration cancelled', 'The attendee has been emailed. Any payment was refunded.', 'success');
                await this.refreshAll();
            } catch (err) {
                this.toast('Could not cancel', this.msg(err), 'error');
            }
        }
    }

    get qrView() { return this.qrRows && this.qrRows.length ? `0 0 ${this.qrRows.length + 8} ${this.qrRows.length + 8}` : null; }
    get qrPath() {
        if (!this.qrRows || !this.qrRows.length) return null;
        let d = '';
        this.qrRows.forEach((row, y) => {
            for (let x = 0; x < row.length; x++) if (row[x] === '1') d += `M${x + 4} ${y + 4}h1v1h-1z`;
        });
        return d;
    }
    get showQr() { return !!this.qrFor; }
    closeQr() { this.qrFor = undefined; this.qrRows = undefined; }

    // ---------- check-in ----------

    get canScan() { return this.scanner && this.scanner.isAvailable(); }
    get resultCls() {
        if (!this.checkInResult) return '';
        const r = this.checkInResult.result;
        return 'result ' + (r === 'CHECKED_IN' ? 'ok' : r === 'ALREADY' ? 'info' : 'bad');
    }
    get resultTitle() {
        const r = this.checkInResult && this.checkInResult.result;
        if (r === 'CHECKED_IN') return `✓ ${this.checkInResult.name} is checked in`;
        if (r === 'ALREADY') return `${this.checkInResult.name} was already checked in at ${this.time(this.checkInResult.attendedAt)}`;
        if (r === 'NOT_CONFIRMED') return `${this.checkInResult.name}'s registration is ${this.checkInResult.status.toLowerCase()}`;
        return `No registration found for code ${this.checkInResult ? this.checkInResult.code : ''}`;
    }
    get resultSub() {
        const c = this.checkInResult;
        return c && c.eventName ? `${c.eventName}${c.ticket ? ' · ' + c.ticket : ''}` : 'Check the code and try again.';
    }

    handleCheckInInput(e) { this.checkInInput = e.target.value; }

    handleCheckInKey(e) {
        if (e.key === 'Enter') this.submitCheckIn();
    }

    submitCheckIn() {
        if (this.checkInInput) this.doCheckIn(this.checkInInput);
    }

    async doCheckIn(value) {
        this.checkingIn = true;
        try {
            this.checkInResult = await checkIn({ codeOrLink: value });
            this.checkInInput = '';
            if (this.checkInResult.eventId && this.checkInResult.eventId !== this.selectedId) {
                await this.selectEvent(this.checkInResult.eventId);
                this.activeTab = 'checkin';
            } else {
                await this.loadDetail();
            }
            this.loadEvents();
        } catch (e) {
            this.toast('Check-in failed', this.msg(e), 'error');
        }
        this.checkingIn = false;
    }

    async scan() {
        try {
            const result = await this.scanner.beginCapture({ barcodeTypes: [this.scanner.barcodeTypes.QR] });
            await this.doCheckIn(result.value);
        } catch (e) {
            if (!e || e.code !== 'USER_DISMISSED') this.toast('Scan failed', this.msg(e), 'error');
        } finally {
            this.scanner.endCapture();
        }
    }

    handleTab(e) { this.activeTab = e.target.value; }

    // ---------- event create and edit ----------

    get showEventForm() { return !!this.eventFormMode; }
    get eventFormId() { return this.eventFormMode === 'edit' ? this.selectedId : null; }
    get eventFormTitle() { return this.eventFormMode === 'edit' ? 'Edit event' : 'New event'; }
    newEvent() { this.eventFormMode = 'new'; }
    editEvent() { this.eventFormMode = 'edit'; }
    closeEventForm() { this.eventFormMode = undefined; }

    async handleEventSaved(e) {
        const id = e.detail.id;
        const created = this.eventFormMode === 'new';
        this.eventFormMode = undefined;
        this.toast(created ? 'Event created' : 'Event saved', created ? 'Add tickets and sessions, then publish it.' : '', 'success');
        if (created) {
            this.filter = 'All';
            this.selectedId = id;
            this.activeTab = 'tickets';
        }
        await this.refreshAll();
    }

    handleFormError(e) {
        this.toast('Could not save', (e.detail && (e.detail.detail || e.detail.message)) || 'Check the highlighted fields.', 'error');
    }

    handleHeaderAction(e) {
        const v = e.detail.value;
        if (v === 'site') window.open(this.ev.siteUrl, '_blank');
        else if (v === 'invite') this.handleInviteWaitlist();
        else if (v === 'noshow') this.handleNoShows();
    }

    async togglePublish() {
        try {
            await setStatus({ eventId: this.selectedId, status: this.isPublished ? 'Draft' : 'Published' });
            this.toast(this.isPublished ? 'Event unpublished' : 'Event published', this.isPublished ? 'It is hidden from the website.' : 'It is now bookable on the website.', 'success');
            await this.refreshAll();
        } catch (e) {
            this.toast('Could not change status', this.msg(e), 'error');
        }
    }

    async handleInviteWaitlist() {
        try {
            const n = await inviteWaitlist({ eventId: this.selectedId });
            this.toast('Waitlist invited', `${n} people were emailed that seats are available.`, 'success');
            await this.loadDetail();
        } catch (e) {
            this.toast('Could not invite', this.msg(e), 'error');
        }
    }

    async handleNoShows() {
        try {
            const n = await sendNoShowEmails({ eventId: this.selectedId });
            this.toast('Follow-ups sent', `${n} no-show emails sent.`, 'success');
            await this.loadDetail();
        } catch (e) {
            this.toast('Could not send follow-ups', this.msg(e), 'error');
        }
    }

    // ---------- sessions ----------

    get sessions() {
        return (this.data ? this.data.sessions : []).map((s) => {
            const pct = s.capacity ? Math.min(100, Math.round((s.taken / s.capacity) * 100)) : 0;
            return {
                ...s,
                when: s.start ? `${this.fmt(s.start)}${s.end ? ' to ' + this.time(s.end) : ''}` : 'Time to be announced',
                seats: s.capacity ? `${s.taken} / ${s.capacity}` : `${s.taken} booked`,
                fill: `width:${pct}%`,
                trackStyle: s.trackColor ? `background:${s.trackColor}` : '',
                editing: this.sessionEditId === s.id
            };
        });
    }
    get hasSessions() { return this.sessions.length > 0; }
    get addingSession() { return this.sessionEditId === 'new'; }
    addSession() { this.sessionEditId = 'new'; }
    editSession(e) { this.sessionEditId = e.target.dataset.id; }
    cancelSession() { this.sessionEditId = undefined; }
    async handleSessionSaved() {
        this.sessionEditId = undefined;
        this.toast('Session saved', '', 'success');
        await this.loadDetail();
    }
    async deleteSession(e) {
        // eslint-disable-next-line no-alert
        if (!window.confirm('Delete this session?')) return;
        try {
            await deleteRecord(e.target.dataset.id);
            await this.loadDetail();
        } catch (err) {
            this.toast('Could not delete session', this.msg(err), 'error');
        }
    }

    // ---------- tickets ----------

    get tickets() {
        return (this.data ? this.data.tickets : []).map((t) => ({
            ...t, priceLabel: t.price ? this.money(t.price) : 'Free', editing: this.ticketEditId === t.id, activeLabel: t.active ? 'On sale' : 'Hidden'
        }));
    }
    get hasTickets() { return this.tickets.length > 0; }
    get addingTicket() { return this.ticketEditId === 'new'; }
    addTicket() { this.ticketEditId = 'new'; }
    editTicket(e) { this.ticketEditId = e.target.dataset.id; }
    cancelTicket() { this.ticketEditId = undefined; }
    async handleTicketSaved() {
        this.ticketEditId = undefined;
        this.toast('Ticket saved', '', 'success');
        await this.loadDetail();
    }
    async deleteTicket(e) {
        // eslint-disable-next-line no-alert
        if (!window.confirm('Delete this ticket type?')) return;
        try {
            await deleteRecord(e.target.dataset.id);
            await this.loadDetail();
        } catch (err) {
            this.toast('Could not delete ticket', this.msg(err), 'error');
        }
    }

    // ---------- waitlist ----------

    get waitlist() {
        return (this.data ? this.data.waitlist : []).map((w) => ({
            ...w, joined: this.fmt(w.joinedAt, false), statusCls: 'pill s-' + w.status.toLowerCase(), invited: w.invitedAt ? `Invited ${this.fmt(w.invitedAt)}` : ''
        }));
    }
    get hasWaitlist() { return this.waitlist.length > 0; }

    // ---------- helpers ----------

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }

    msg(e) {
        return (e && e.body && e.body.message) || (e && e.message) || 'Something went wrong.';
    }
}
