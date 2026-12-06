import { LightningElement, api, track } from 'lwc';
import getEventDetail from '@salesforce/apex/AssemvoSiteController.getEventDetail';
import register from '@salesforce/apex/AssemvoSiteController.register';
import { fmtDate, fmtTime, fmtRange, money, errorMessage, siteBaseUrl, navigate, artFor, countdown, googleCalendarLink } from 'c/assemvoUtils';

export default class AssemvoEventDetail extends LightningElement {
    @api eventId;
    @api openWaitlist;
    @track ev;
    @track selected = new Set();
    ticketId;
    loading = true;
    submitting = false;
    error;
    notice;
    form = { firstName: '', lastName: '', email: '', phone: '', attendeeType: 'Patient' };
    waitlistFor; // { sessionId, sessionName } or {} for the whole event
    activeDay;
    copied = false;
    @track openSpeakers = {};

    connectedCallback() {
        this.load();
    }

    async load() {
        this.loading = true;
        try {
            this.ev = await getEventDetail({ eventId: this.eventId });
            const t = this.ev.tickets || [];
            this.ticketId = t.length ? t[0].id : null;
            const days = this.days;
            this.activeDay = days.length ? days[0].key : null;
            if (this.openWaitlist && this.ev.full) {
                this.waitlistFor = {};
            }
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.loading = false;
    }

    // ---------- view model ----------

    get when() { return this.ev ? fmtRange(this.ev.start, this.ev.end) : ''; }
    get theme() { return (this.ev && this.ev.theme) || { key: 'community', label: 'Community', color: '#3b2a6b', accent: '#f3f0fa' }; }
    get themeLabel() { return this.theme.label; }
    get heroStyle() { return `background-image:url('${artFor(this.ev)}');--c:${this.theme.color};--a:${this.theme.accent}`; }
    get formatLabel() { return this.ev.format === 'In Person' ? 'In person' : this.ev.format; }
    get typeWord() { return (this.ev.type || 'event').toLowerCase(); }
    get countdownText() { return countdown(this.ev.start); }
    get placeText() {
        if (this.ev.format === 'Online') return 'Online: join from anywhere';
        return [this.ev.venue, this.ev.format === 'Hybrid' ? 'or join online' : null].filter(Boolean).join(', ');
    }
    get showAddress() { return this.ev.address && this.ev.address !== this.ev.venue; }
    get gcal() {
        const where = this.ev.format === 'Online' ? 'Online' : (this.ev.address || this.ev.venue);
        return googleCalendarLink(this.ev.name, this.ev.start, this.ev.end, `${this.ev.summary || ''}\n${window.location.href}`, where);
    }
    get shareLabel() { return this.copied ? 'Link copied' : 'Share'; }
    get hasCapacity() { return !!(this.ev && this.ev.capacity); }
    get seatsLeftNumber() { return this.ev.full ? '0' : String(Math.max(0, this.ev.available)); }
    get seatsLeftLabel() { return this.ev.full ? 'seats left: waitlist open' : (Number(this.ev.available) === 1 ? 'seat left' : 'seats left'); }
    get fillPct() { return Math.min(100, Math.round(((this.ev.capacity - Math.max(0, this.ev.available)) / this.ev.capacity) * 100)); }
    get fillStyle() { return `width:${this.fillPct}%`; }
    get fillText() { return `${this.fillPct}% booked of ${this.ev.capacity}`; }
    get hasSpeakers() { return this.ev && this.ev.speakers && this.ev.speakers.length > 0; }
    get speakersHeading() {
        const n = this.hasSpeakers ? this.ev.speakers.length : 0;
        if (this.ev.type === 'Class') return n > 1 ? 'Your instructors' : 'Your instructor';
        if (this.ev.type === 'Conference') return 'Faculty and speakers';
        return n > 1 ? 'Speakers' : 'Speaker';
    }
    get speakerCards() {
        return (this.ev.speakers || []).map((p) => {
            const open = !!this.openSpeakers[p.id];
            const sessions = (p.sessions || []).map((s) => s.name);
            const quals = p.qualifications || [];
            return {
                ...p,
                open,
                headline: [p.title, p.organization].filter(Boolean).join(', '),
                sessionText: sessions.length ? `${sessions.length > 1 ? 'Sessions' : 'Session'}: ${sessions.join('; ')}` : '',
                hasQuals: quals.length > 0,
                hasProfile: !!(p.bio || quals.length || p.disclosure),
                moreLabel: open ? 'Hide profile' : 'View profile and qualifications'
            };
        });
    }
    toggleSpeaker(e) {
        const id = e.currentTarget.dataset.id;
        this.openSpeakers = { ...this.openSpeakers, [id]: !this.openSpeakers[id] };
    }
    get hasSessions() { return this.ev && this.ev.sessions && this.ev.sessions.length > 0; }
    get isFull() { return this.ev && this.ev.full; }
    get canRegister() { return this.ev && this.ev.registrationOpen && !this.ev.full; }
    get closed() { return this.ev && !this.ev.registrationOpen; }
    get themeVars() { return `--c:${this.theme.color};--a:${this.theme.accent}`; }

    get days() {
        if (!this.hasSessions) return [];
        const map = new Map();
        this.ev.sessions.forEach((s) => {
            const key = s.start ? new Date(s.start).toDateString() : 'TBA';
            if (!map.has(key)) map.set(key, { key, label: s.start ? fmtDate(s.start, { weekday: 'short', month: 'short', day: 'numeric' }) : 'To be announced' });
        });
        return Array.from(map.values()).map((d, i) => ({ ...d, label: `Day ${i + 1} · ${d.label}`, cls: 'day' + (d.key === this.activeDay ? ' on' : '') }));
    }

    get slots() {
        if (!this.hasSessions) return [];
        const slots = new Map();
        this.ev.sessions
            .filter((s) => (s.start ? new Date(s.start).toDateString() : 'TBA') === this.activeDay)
            .forEach((s) => {
                const key = (s.start || '') + '|' + (s.end || '');
                if (!slots.has(key)) slots.set(key, { key, label: s.start ? `${fmtTime(s.start)} to ${fmtTime(s.end)}` : 'Time to be announced', sessions: [] });
                const sel = this.selected.has(s.id);
                const clash = !sel && this.clashesWithSelected(s);
                slots.get(key).sessions.push({
                    ...s,
                    sel,
                    disabled: (s.full && !sel) || clash,
                    cls: 'sess' + (sel ? ' sel' : '') + (s.full && !sel ? ' dis' : '') + (clash ? ' clash' : ''),
                    meta: [s.room, s.speakers].filter(Boolean).join(' · '),
                    seatNote: s.full ? 'Full' : (s.available !== null && s.available !== undefined && s.available <= 10 ? `${s.available} seats left` : ''),
                    clashNote: clash ? 'Clashes with a session you picked' : '',
                    cmeLabel: s.cme ? `CME ${s.cme}` : null,
                    trackStyle: s.trackColor ? `color:${s.trackColor};background:${s.trackColor}1a` : ''
                });
            });
        return Array.from(slots.values());
    }

    clashesWithSelected(s) {
        if (!s.start || !s.end) return false;
        return this.ev.sessions.some((o) => this.selected.has(o.id) && o.id !== s.id && o.start && o.end
            && new Date(s.start) < new Date(o.end) && new Date(o.start) < new Date(s.end));
    }

    get tickets() {
        return (this.ev && this.ev.tickets ? this.ev.tickets : []).map((t) => ({
            ...t, priceLabel: money(t.price), checked: t.id === this.ticketId, cls: 'tk' + (t.id === this.ticketId ? ' on' : '')
        }));
    }

    get ticket() { return (this.ev && this.ev.tickets ? this.ev.tickets : []).find((t) => t.id === this.ticketId); }
    get total() { return money(this.ticket ? this.ticket.price : 0); }
    get isFree() { return !this.ticket || Number(this.ticket.price) === 0; }
    get submitLabel() {
        if (this.submitting) return 'Please wait…';
        return this.isFree ? 'Register' : `Continue to payment · ${this.total}`;
    }
    get selectedCount() { return this.selected.size; }
    get attendeeTypes() {
        return ['Patient', 'Caregiver', 'Provider', 'Community'].map((v) => ({ value: v, label: v, selected: v === this.form.attendeeType }));
    }
    get showLoadError() { return !this.ev && !this.loading; }
    get showWaitlist() { return !!this.waitlistFor; }
    get waitlistSessionId() { return this.waitlistFor ? this.waitlistFor.sessionId : null; }
    get waitlistSessionName() { return this.waitlistFor ? this.waitlistFor.sessionName : null; }

    // ---------- handlers ----------

    back() { navigate(this, {}); }

    async share() {
        const url = window.location.href;
        try {
            if (navigator.share) {
                await navigator.share({ title: this.ev.name, url });
                return;
            }
            await navigator.clipboard.writeText(url);
        } catch (e) {
            return;
        }
        this.copied = true;
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        window.setTimeout(() => { this.copied = false; }, 2500);
    }

    pickDay(event) { this.activeDay = event.currentTarget.dataset.key; }

    toggleSession(event) {
        const id = event.currentTarget.dataset.id;
        const s = this.ev.sessions.find((x) => x.id === id);
        const next = new Set(this.selected);
        if (next.has(id)) {
            next.delete(id);
        } else {
            if (s.full || this.clashesWithSelected(s)) return;
            next.add(id);
        }
        this.selected = next;
    }

    sessionWaitlist(event) {
        event.stopPropagation();
        this.waitlistFor = { sessionId: event.currentTarget.dataset.id, sessionName: event.currentTarget.dataset.name };
    }

    eventWaitlist() { this.waitlistFor = {}; }
    closeWaitlist() { this.waitlistFor = undefined; }

    pickTicket(event) { this.ticketId = event.currentTarget.dataset.id; }

    handleInput(event) {
        this.form = { ...this.form, [event.target.name]: event.target.value };
    }

    async submit() {
        this.error = undefined;
        this.notice = undefined;
        const f = this.form;
        if (!f.firstName.trim() || !f.lastName.trim() || !f.email.trim()) {
            this.error = 'Please enter your first name, last name and email.';
            return;
        }
        if (this.hasSessions && this.selected.size === 0) {
            this.error = 'Please choose at least one session.';
            return;
        }
        this.submitting = true;
        try {
            const res = await register({
                requestJson: JSON.stringify({
                    eventId: this.eventId, ticketTypeId: this.ticketId, sessionIds: Array.from(this.selected),
                    firstName: f.firstName, lastName: f.lastName, email: f.email, phone: f.phone,
                    attendeeType: f.attendeeType, returnUrl: siteBaseUrl()
                })
            });
            if (res.status === 'CONFIRMED') {
                navigate(this, { view: 'manage', t: res.manageToken, new: '1' });
            } else if (res.status === 'PAYMENT_REQUIRED') {
                const url = new URL(res.paymentUrl, window.location.href);
                if (url.origin === window.location.origin) {
                    const p = {};
                    url.searchParams.forEach((v, k) => { p[k] = v; });
                    navigate(this, p);
                } else {
                    window.location.assign(res.paymentUrl);
                }
            } else {
                this.notice = res.message;
                if (res.status === 'FULL' || res.status === 'SESSION_FULL' || res.status === 'PAYMENT_PENDING') {
                    this.load();
                }
            }
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.submitting = false;
    }
}
