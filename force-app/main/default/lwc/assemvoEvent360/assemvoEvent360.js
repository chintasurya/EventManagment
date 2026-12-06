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
import getDashboard from '@salesforce/apex/AssemvoStaffController.getDashboard';
import reschedule from '@salesforce/apex/AssemvoStaffController.reschedule';
import sendInvitation from '@salesforce/apex/AssemvoStaffController.sendInvitation';
import cancelEvent from '@salesforce/apex/AssemvoStaffController.cancelEvent';
import createMeetingLink from '@salesforce/apex/AssemvoStaffController.createMeetingLink';
import getMeetingSettings from '@salesforce/apex/AssemvoStaffController.getMeetingSettings';
import saveMeetingSettings from '@salesforce/apex/AssemvoStaffController.saveMeetingSettings';
import testMeetingSettings from '@salesforce/apex/AssemvoStaffController.testMeetingSettings';
import addSpeaker from '@salesforce/apex/AssemvoStaffController.addSpeaker';
import removeSpeaker from '@salesforce/apex/AssemvoStaffController.removeSpeaker';

const FILTERS = ['Upcoming', 'In progress', 'Completed', 'On hold', 'Cancelled', 'Draft', 'All'];
// One color per lifecycle phase, used for list cards, pills, dashboard tiles and charts.
const PHASE_COLORS = {
    Upcoming: '#0176d3', 'In progress': '#2e844a', Completed: '#5a4b9a', 'On hold': '#dd7a01', Cancelled: '#ba0517', Draft: '#8c8c8c'
};
const PROVIDERS = ['Manual link', 'Zoom', 'Microsoft Teams', 'Google Meet'];
const ATTENDEE_FILTERS = ['All', 'Checked in', 'Not checked in', 'Pending payment', 'Cancelled'];
const EVENT_FIELDS = ['Name', 'Type__c', 'Format__c', 'Status__c', 'Start__c', 'End__c', 'Venue__c', 'Address__c', 'Capacity__c', 'Theme__c', 'Summary__c', 'Description__c',
    'Registration_Opens__c', 'Registration_Closes__c', 'Online_Join_Link__c', 'Waitlist_Enabled__c', 'Image_URL__c', 'Payment_Gateway__c', 'Business_Unit__c'];
const SESSION_FIELDS = ['Name', 'Start__c', 'End__c', 'Room__c', 'Track__c', 'Capacity__c', 'CME_Credits__c', 'Online_Join_Link__c', 'Abstract__c'];
const TICKET_FIELDS = ['Name', 'Price__c', 'Audience__c', 'Active__c', 'Sort_Order__c'];
const SPEAKER_FIELDS = ['Name', 'Credentials__c', 'Title__c', 'Organization__c', 'Specialty__c', 'Email__c', 'Photo_URL__c', 'Bio__c', 'Qualifications__c', 'Disclosure__c'];
const SPEAKER_ROLES = ['Speaker', 'Instructor', 'Keynote', 'Moderator', 'Panelist', 'Host'];
const AVATAR_COLORS = ['#3b2a6b', '#0b5ea8', '#2d7d46', '#a3123f', '#b5543b', '#0e5a6e', '#6a1b6e'];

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
    speakerFields = SPEAKER_FIELDS;
    speakerOpen = false;
    speakerEditId; // speaker record id when editing a profile
    speakerFor; // existing speaker when adding them to another session
    speakerForm = { mode: 'existing', role: 'Speaker', sessionId: '', speakerId: null };
    speakerDisplayInfo = { primaryField: 'Name', additionalFields: ['Credentials__c'] };
    speakerMatchingInfo = { primaryField: { fieldPath: 'Name' }, additionalFields: [{ fieldPath: 'Organization__c' }] };
    isPhone = FORM_FACTOR === 'Small';
    scanner;
    view = 'dashboard'; // 'dashboard' | 'events' | 'ai' | 'settings'
    dash;
    loadingDash = false;
    rescheduleOpen = false;
    reschedule = { start: null, end: null, moveSessions: true, notify: true };
    inviteOpen = false;
    inviteForm = { recipients: '', note: '' };
    cancelOpen = false;
    cancelForm = { reason: '', refund: true };
    busy = false;
    settings;
    settingsDraft; // set once the saved settings have loaded
    settingsResult;

    connectedCallback() {
        this.loadEvents();
        this.loadDashboard();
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
            this.view = 'events';
            this.selectEvent(state.c__eventId);
        }
        if (state.c__checkin && state.c__checkin !== this.lastScanned) {
            this.view = 'events';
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
            if (!this.selectedId && this.events.length && !this.isPhone && this.view === 'events') {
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
        await Promise.all([this.loadDetail(), this.loadEvents(), this.loadDashboard()]);
    }

    async loadDashboard() {
        this.loadingDash = true;
        try {
            this.dash = await getDashboard();
        } catch (e) {
            this.toast('Could not load dashboard', this.msg(e), 'error');
        }
        this.loadingDash = false;
    }

    // ---------- top views ----------

    get isDashboard() { return this.view === 'dashboard'; }
    get isEvents() { return this.view === 'events'; }
    get isSettings() { return this.view === 'settings'; }
    get isAi() { return this.view === 'ai'; }
    get viewButtons() {
        return [
            { value: 'dashboard', label: 'Dashboard', icon: 'utility:chart' },
            { value: 'events', label: 'Events', icon: 'utility:event' },
            { value: 'ai', label: 'AI Studio', icon: 'utility:einstein' },
            { value: 'settings', label: 'Settings', icon: 'utility:settings' }
        ].map((v) => ({ ...v, variant: v.value === this.view ? 'brand' : 'neutral' }));
    }

    switchView(e) {
        this.view = e.currentTarget.dataset.value;
        if (this.view === 'settings' && !this.settings) this.loadSettings();
        if (this.view === 'dashboard') this.loadDashboard();
        if (this.view === 'events' && !this.selectedId && this.events.length && !this.isPhone) this.selectEvent(this.events[0].id);
    }

    openEventById(e) {
        const id = e.detail && e.detail.id;
        if (!id) return;
        this.view = 'events';
        this.filter = 'All';
        this.loadEvents();
        this.selectEvent(id);
    }

    handleAiChanged() {
        this.loadEvents();
        this.loadDashboard();
    }

    openEventFromChart(e) {
        const id = e.currentTarget.dataset.id;
        if (!id) return;
        this.view = 'events';
        this.filter = 'All';
        this.loadEvents();
        this.selectEvent(id);
    }

    phaseStyle(phase) {
        return `background:${PHASE_COLORS[phase] || '#8c8c8c'}`;
    }

    // ---------- dashboard ----------

    get phaseTiles() {
        if (!this.dash) return [];
        return ['Upcoming', 'In progress', 'Completed', 'On hold', 'Cancelled', 'Draft'].map((p) => ({
            key: p, label: p, value: this.dash.phases[p] || 0, style: `border-top:4px solid ${PHASE_COLORS[p]}`, dot: this.phaseStyle(p)
        }));
    }
    get dashTotals() {
        if (!this.dash) return [];
        return [
            { key: 'r', label: 'Registrations (30 days)', value: this.dash.registrations30 },
            { key: 'a', label: 'Attendance rate (completed)', value: this.dash.attendanceRate === null || this.dash.attendanceRate === undefined ? 'n/a' : this.dash.attendanceRate + '%' },
            { key: 'n', label: 'No-shows (completed)', value: this.dash.noShows },
            { key: 'v', label: 'Net revenue (30 days)', value: this.money(this.dash.revenue30) }
        ];
    }

    // Vertical bars: registrations per day for the last 30 days.
    get regChart() {
        const W = 600, H = 200, pad = 28, bottom = 26;
        const days = this.dash ? this.dash.registrationsByDay : [];
        const max = Math.max(1, ...days.map((d) => d.count));
        const bw = (W - pad) / Math.max(1, days.length);
        const bars = days.map((d, i) => {
            const h = Math.round(((H - bottom - 10) * d.count) / max);
            const dt = new Date(d.date + 'T12:00:00');
            return {
                key: d.date, x: pad + i * bw + 2, y: H - bottom - h, w: Math.max(2, bw - 4), h,
                title: `${dt.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}: ${d.count}`,
                label: i % 5 === 0 ? dt.toLocaleDateString(undefined, { month: 'short', day: 'numeric' }) : null,
                lx: pad + i * bw + bw / 2, ly: H - 8
            };
        });
        const ticks = [0, Math.ceil(max / 2), max].map((v) => ({ key: 't' + v, v, y: H - bottom - ((H - bottom - 10) * v) / max, ty: H - bottom - ((H - bottom - 10) * v) / max + 4 }));
        return { view: `0 0 ${W} ${H}`, bars, ticks, x2: W, base: H - bottom };
    }
    get hasRegData() { return this.dash && this.dash.registrationsByDay.some((d) => d.count > 0); }

    // Horizontal paired bars: registered vs attended at recent completed events.
    get attendanceRows() {
        const rows = this.dash ? this.dash.attendance : [];
        const max = Math.max(1, ...rows.map((r) => r.registered));
        return rows.map((r) => ({
            ...r,
            regStyle: `width:${(r.registered / max) * 100}%`,
            attStyle: `width:${(r.attended / max) * 100}%`,
            rate: r.registered ? Math.round((r.attended / r.registered) * 100) + '%' : 'n/a',
            when: this.fmt(r.start, false)
        }));
    }
    get hasAttendanceRows() { return this.attendanceRows.length > 0; }

    // Fill rate for the next upcoming and in-progress events.
    get fillRows() {
        return (this.dash ? this.dash.fill : []).map((f) => {
            const pct = f.capacity ? Math.min(100, Math.round((f.registered / f.capacity) * 100)) : 0;
            return {
                ...f, pct: f.capacity ? pct + '%' : `${f.registered} registered`, barStyle: `width:${pct}%;${this.phaseStyle(f.phase)}`,
                seats: f.capacity ? `${f.registered} / ${f.capacity}` : `${f.registered}`, when: this.fmt(f.start, false),
                wl: f.waitlist ? `${f.waitlist} waiting` : ''
            };
        });
    }
    get hasFillRows() { return this.fillRows.length > 0; }

    // Donut: events by phase.
    get donut() {
        if (!this.dash) return { segments: [], total: 0 };
        const entries = Object.keys(PHASE_COLORS).map((p) => ({ p, v: this.dash.phases[p] || 0 })).filter((e) => e.v > 0);
        const total = entries.reduce((a, e) => a + e.v, 0);
        const r = 60, c = 2 * Math.PI * r;
        let offset = 0;
        const segments = entries.map((e) => {
            const len = (e.v / total) * c;
            const seg = { key: e.p, color: PHASE_COLORS[e.p], dash: `${len} ${c - len}`, offset: -offset, label: `${e.p}: ${e.v}` };
            offset += len;
            return seg;
        });
        return { segments, total };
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

    get filterOptions() {
        return FILTERS.map((f) => ({ label: f, value: f }));
    }

    get eventCards() {
        return this.events.map((e) => {
            const pct = e.capacity ? Math.min(100, Math.round((e.registered / e.capacity) * 100)) : 0;
            return {
                ...e,
                when: this.fmt(e.start, false),
                cls: 'ev' + (e.id === this.selectedId ? ' on' : ''),
                cardStyle: `border-left:5px solid ${PHASE_COLORS[e.phase] || '#8c8c8c'}`,
                phaseStyle: this.phaseStyle(e.phase),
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
        this.filter = e.detail.value;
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
    get headPhaseStyle() { return this.phaseStyle(this.ev.phase); }
    get isCancelled() { return this.ev.status === 'Cancelled'; }
    get showMeeting() { return this.ev.virtual; }
    get meetingLabel() { return this.ev.meetingProvider ? `via ${this.ev.meetingProvider}` : 'manual link'; }
    get actionItems() {
        const st = this.ev.status;
        const items = [];
        if (st === 'Cancelled') return [{ value: 'site', label: 'Open on website' }];
        if (st === 'Draft' || st === 'On Hold' || st === 'Completed') items.push({ value: 'publish', label: st === 'On Hold' ? 'Resume (publish)' : 'Publish' });
        if (st === 'Published') items.push({ value: 'hold', label: 'Put on hold' });
        if (st === 'Published') items.push({ value: 'draft', label: 'Unpublish (back to draft)' });
        if (st === 'Published') items.push({ value: 'email', label: 'Email invitation' });
        items.push({ value: 'reschedule', label: 'Reschedule' });
        if (st !== 'Completed') items.push({ value: 'complete', label: 'Mark completed' });
        items.push({ value: 'cancel', label: 'Cancel event' });
        if (this.ev.virtual && !this.ev.joinLink) items.push({ value: 'meeting', label: 'Create meeting link' });
        if (this.ev.siteUrl) items.push({ value: 'site', label: 'Open on website' });
        items.push({ value: 'invite', label: 'Invite waitlist' });
        if (this.ev.ended) items.push({ value: 'noshow', label: 'Send no-show follow-ups' });
        return items;
    }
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
        else if (v === 'publish') this.changeStatus('Published', 'Event published', 'It is bookable on the website.');
        else if (v === 'hold') this.changeStatus('On Hold', 'Event on hold', 'Registration is paused and it is hidden from the website.');
        else if (v === 'draft') this.changeStatus('Draft', 'Event unpublished', 'It is hidden from the website.');
        else if (v === 'complete') this.changeStatus('Completed', 'Event completed', 'No-show follow-ups go out automatically.');
        else if (v === 'reschedule') this.openReschedule();
        else if (v === 'email') this.openInvite();
        else if (v === 'cancel') this.openCancel();
        else if (v === 'meeting') this.makeMeetingLink();
    }

    async changeStatus(status, title, message) {
        this.busy = true;
        try {
            const link = await setStatus({ eventId: this.selectedId, status });
            this.toast(title, link && status === 'Published' && !this.ev.joinLink ? `${message} Meeting link created.` : message, 'success');
            await this.refreshAll();
        } catch (e) {
            this.toast('Could not change status', this.msg(e), 'error');
        }
        this.busy = false;
    }

    async makeMeetingLink() {
        this.busy = true;
        try {
            await createMeetingLink({ eventId: this.selectedId });
            this.toast('Meeting link created', 'It goes into confirmation and reminder emails.', 'success');
            await this.loadDetail();
        } catch (e) {
            this.toast('Could not create meeting link', this.msg(e), 'error');
        }
        this.busy = false;
    }

    // ---------- email invitation ----------

    openInvite() {
        this.inviteForm = { recipients: '', note: '' };
        this.inviteOpen = true;
    }
    closeInvite() { this.inviteOpen = false; }
    handleInvite(e) {
        this.inviteForm = { ...this.inviteForm, [e.target.dataset.field]: e.target.value };
    }
    async saveInvite() {
        this.busy = true;
        try {
            const n = await sendInvitation({ eventId: this.selectedId, recipients: this.inviteForm.recipients, note: this.inviteForm.note });
            this.inviteOpen = false;
            this.toast('Invitation sent', `Sent to ${n} ${n === 1 ? 'person' : 'people'}, with a Register button to the website.`, 'success');
        } catch (e) {
            this.toast('Could not send', this.msg(e), 'error');
        }
        this.busy = false;
    }

    // ---------- reschedule and cancel ----------

    openReschedule() {
        this.reschedule = { start: this.ev.start, end: this.ev.end, moveSessions: true, notify: true };
        this.rescheduleOpen = true;
    }
    closeReschedule() { this.rescheduleOpen = false; }
    handleReschedule(e) {
        const f = e.target.dataset.field;
        this.reschedule = { ...this.reschedule, [f]: e.target.type === 'checkbox' || e.target.type === 'toggle' ? e.target.checked : e.target.value };
    }
    async saveReschedule() {
        this.busy = true;
        try {
            await reschedule({ eventId: this.selectedId, newStart: this.reschedule.start, newEnd: this.reschedule.end,
                moveSessions: this.reschedule.moveSessions, notifyRegistrants: this.reschedule.notify });
            this.rescheduleOpen = false;
            this.toast('Event rescheduled', this.reschedule.notify ? 'Registrants were emailed the new date with an updated calendar invite.' : '', 'success');
            await this.refreshAll();
        } catch (e) {
            this.toast('Could not reschedule', this.msg(e), 'error');
        }
        this.busy = false;
    }

    openCancel() {
        this.cancelForm = { reason: '', refund: true };
        this.cancelOpen = true;
    }
    closeCancel() { this.cancelOpen = false; }
    handleCancelForm(e) {
        const f = e.target.dataset.field;
        this.cancelForm = { ...this.cancelForm, [f]: e.target.type === 'checkbox' || e.target.type === 'toggle' ? e.target.checked : e.target.value };
    }
    async confirmCancel() {
        this.busy = true;
        try {
            await cancelEvent({ eventId: this.selectedId, reason: this.cancelForm.reason, refundAndNotify: this.cancelForm.refund });
            this.cancelOpen = false;
            this.toast('Event cancelled', this.cancelForm.refund ? 'Registrants are being refunded and emailed in the background.' : 'Registrants were not contacted.', 'success');
            await this.refreshAll();
        } catch (e) {
            this.toast('Could not cancel', this.msg(e), 'error');
        }
        this.busy = false;
    }

    // ---------- meeting provider settings ----------

    async loadSettings() {
        try {
            this.settings = await getMeetingSettings();
            this.settingsDraft = { ...this.settings, clientSecret: '', privateKey: '' };
        } catch (e) {
            this.toast('Could not load settings', this.msg(e), 'error');
        }
    }
    get providerOptions() { return PROVIDERS.map((p) => ({ label: p, value: p })); }
    get isZoom() { return this.settingsDraft.provider === 'Zoom'; }
    get isTeams() { return this.settingsDraft.provider === 'Microsoft Teams'; }
    get isGoogle() { return this.settingsDraft.provider === 'Google Meet'; }
    get isManual() { return !this.settingsDraft.provider || this.settingsDraft.provider === 'Manual link'; }
    get usesSecret() { return this.isZoom || this.isTeams; }
    get usesSecretOrGoogle() { return this.usesSecret || this.isGoogle; }
    get secretPlaceholder() { return this.settings && this.settings.hasSecret ? 'Saved. Leave blank to keep it' : 'Paste the client secret'; }
    get keyPlaceholder() { return this.settings && this.settings.hasKey ? 'Saved. Leave blank to keep it' : 'Paste the private_key value from the JSON key file'; }
    get lastTest() {
        if (!this.settings || !this.settings.lastTestResult) return null;
        return `${this.settings.lastTestResult} (${this.fmt(this.settings.lastTested)})`;
    }
    get lastTestCls() { return 'testres ' + (this.settings && this.settings.lastTestResult && this.settings.lastTestResult.startsWith('Failed') ? 'bad' : 'ok'); }
    handleSetting(e) {
        const f = e.target.dataset.field;
        const v = e.target.type === 'checkbox' || e.target.type === 'toggle' ? e.target.checked : (e.detail && e.detail.value !== undefined ? e.detail.value : e.target.value);
        this.settingsDraft = { ...this.settingsDraft, [f]: v };
    }
    async saveSettings() {
        this.busy = true;
        try {
            await saveMeetingSettings({ settingsJson: JSON.stringify(this.settingsDraft) });
            this.toast('Meeting settings saved', this.isManual ? 'Staff paste meeting links on each event.' : 'Virtual events get a meeting link when they are published.', 'success');
            await this.loadSettings();
        } catch (e) {
            this.toast('Could not save', this.msg(e), 'error');
        }
        this.busy = false;
    }
    async testSettings() {
        this.busy = true;
        try {
            const r = await testMeetingSettings();
            this.toast(r.startsWith('Failed') ? 'Connection failed' : 'Connected', r, r.startsWith('Failed') ? 'error' : 'success');
            await this.loadSettings();
        } catch (e) {
            this.toast('Test failed', this.msg(e), 'error');
        }
        this.busy = false;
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

    // ---------- speakers ----------

    get speakers() {
        const sessionsById = {};
        (this.data ? this.data.sessions : []).forEach((s) => { sessionsById[s.id] = s; });
        return (this.data && this.data.speakers ? this.data.speakers : []).map((p, i) => {
            const links = [];
            if (p.eventLinkId) links.push({ linkId: p.eventLinkId, label: `Whole ${this.typeWord} · ${p.eventRole}` });
            (p.sessions || []).forEach((s) => links.push({ linkId: s.linkId, label: `${s.name} · ${s.role}` }));
            const quals = p.qualifications || [];
            return {
                ...p,
                links,
                headline: [p.title, p.organization, p.specialty].filter(Boolean).join(' · '),
                qualText: quals.length ? quals.slice(0, 3).join(' · ') + (quals.length > 3 ? ` +${quals.length - 3} more` : '') : '',
                avStyle: `background:${AVATAR_COLORS[i % AVATAR_COLORS.length]}`
            };
        });
    }
    get hasSpeakers() { return this.speakers.length > 0; }
    get speakersTabLabel() { return this.hasSpeakers ? `Speakers (${this.speakers.length})` : 'Speakers'; }
    get typeWord() { return this.ev && this.ev.type ? this.ev.type.toLowerCase() : 'event'; }
    get speakerHint() {
        const missing = this.speakers.filter((p) => p.needsDisclosure).length;
        if (missing) return `${missing} speaker${missing > 1 ? 's' : ''} on CME sessions need a disclosure.`;
        return 'Shown on the event page and in invitation and confirmation emails.';
    }
    get speakerRoleOptions() { return SPEAKER_ROLES.map((r) => ({ label: r, value: r })); }
    get speakerSessionOptions() {
        return [{ label: `Whole ${this.typeWord}`, value: '' }].concat((this.data ? this.data.sessions : []).map((s) => ({ label: s.name, value: s.id })));
    }
    get speakerModeOptions() { return [{ label: 'Existing speaker', value: 'existing' }, { label: 'New speaker', value: 'new' }]; }
    get speakerAdding() { return !this.speakerEditId; }
    get speakerNeedsPerson() { return !this.speakerFor; }
    get speakerExisting() { return this.speakerForm.mode === 'existing'; }
    get speakerShowsProfileForm() { return !!this.speakerEditId || (!this.speakerFor && this.speakerForm.mode === 'new'); }
    get speakerTitle() {
        if (this.speakerEditId) return 'Edit speaker profile';
        return this.speakerFor ? `Add ${this.speakerFor.displayName}` : `Add a speaker to ${this.ev ? this.ev.name : 'this event'}`;
    }

    openAddSpeaker() {
        this.speakerFor = undefined;
        this.speakerEditId = undefined;
        this.speakerForm = { mode: 'existing', role: this.ev && this.ev.type === 'Class' ? 'Instructor' : 'Speaker', sessionId: '', speakerId: null };
        this.speakerOpen = true;
    }
    openAddSpeakerFor(e) {
        const p = this.speakers.find((x) => x.id === e.target.dataset.id);
        this.speakerEditId = undefined;
        this.speakerFor = p;
        const firstFree = (this.data ? this.data.sessions : []).find((s) => !(p.sessions || []).some((x) => x.sessionId === s.id));
        this.speakerForm = { mode: 'existing', role: 'Speaker', sessionId: firstFree ? firstFree.id : '', speakerId: p.id };
        this.speakerOpen = true;
    }
    editSpeakerProfile(e) {
        this.speakerFor = undefined;
        this.speakerEditId = e.target.dataset.id;
        this.speakerOpen = true;
    }
    closeSpeaker() { this.speakerOpen = false; this.speakerEditId = undefined; this.speakerFor = undefined; }
    handleSpeakerForm(e) { this.speakerForm = { ...this.speakerForm, [e.target.dataset.field]: e.detail.value }; }
    handleSpeakerPick(e) { this.speakerForm = { ...this.speakerForm, speakerId: e.detail.recordId }; }

    saveSpeaker() {
        if (this.speakerShowsProfileForm) {
            // Saves the profile first; handleSpeakerSaved links a new speaker to the event.
            const form = this.template.querySelector('lightning-record-edit-form.spkform');
            if (form) form.submit();
            return;
        }
        this.linkSpeaker(this.speakerForm.speakerId);
    }
    async handleSpeakerSaved(e) {
        if (this.speakerEditId) {
            this.toast('Speaker saved', 'The profile updates everywhere this speaker appears.', 'success');
            this.closeSpeaker();
            await this.loadDetail();
            return;
        }
        await this.linkSpeaker(e.detail.id);
    }
    async linkSpeaker(speakerId) {
        if (!speakerId) {
            this.toast('Choose a speaker', 'Search for an existing speaker, or switch to New speaker.', 'warning');
            return;
        }
        this.busy = true;
        try {
            await addSpeaker({ eventId: this.selectedId, speakerId, sessionId: this.speakerForm.sessionId || null, role: this.speakerForm.role });
            this.toast('Speaker added', 'They now appear on the event page and in emails.', 'success');
            this.closeSpeaker();
            await this.loadDetail();
        } catch (err) {
            this.toast('Could not add speaker', this.msg(err), 'error');
        }
        this.busy = false;
    }
    async removeSpeakerLink(e) {
        try {
            await removeSpeaker({ linkId: e.target.dataset.id });
            this.toast('Removed', 'The speaker profile is kept for other events.', 'success');
            await this.loadDetail();
        } catch (err) {
            this.toast('Could not remove', this.msg(err), 'error');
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
