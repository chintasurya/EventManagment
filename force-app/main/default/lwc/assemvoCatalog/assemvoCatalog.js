import { LightningElement, api } from 'lwc';
import getEvents from '@salesforce/apex/AssemvoSiteController.getEvents';
import { fmtTime, money, errorMessage, navigate } from 'c/assemvoUtils';

const TABS = [
    { value: 'All', label: 'All' },
    { value: 'Conference', label: 'Conferences' },
    { value: 'Class', label: 'Classes' },
    { value: 'Event', label: 'Events' }
];

export default class AssemvoCatalog extends LightningElement {
    @api siteTitle;
    events = [];
    filter = 'All';
    search = '';
    loading = true;
    error;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.loading = true;
        this.error = undefined;
        try {
            this.events = await getEvents({ typeFilter: 'All' });
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.loading = false;
    }

    get tabs() {
        return TABS.map((t) => {
            const count = t.value === 'All' ? this.events.length : this.events.filter((e) => e.type === t.value).length;
            return { ...t, count, cls: 'tab' + (t.value === this.filter ? ' on' : '') };
        });
    }

    get cards() {
        const term = this.search.trim().toLowerCase();
        return this.events
            .filter((e) => this.filter === 'All' || e.type === this.filter)
            .filter((e) => !term || [e.name, e.summary, e.venue, e.type].join(' ').toLowerCase().includes(term))
            .map((e) => {
                const d = e.start ? new Date(e.start) : null;
                const days = e.start && e.end ? Math.round((new Date(e.end) - new Date(e.start)) / 86400000) + 1 : 1;
                const kindBits = [e.type];
                if (e.type === 'Conference' && days > 1) kindBits.push(days + ' days');
                if (e.format) kindBits.push(e.format);
                let seats = '';
                let seatCls = 'seats';
                if (e.full) {
                    seats = 'Fully booked';
                    seatCls += ' low';
                } else if (e.available !== null && e.available !== undefined && e.capacity) {
                    seats = e.available + (e.available === 1 ? ' seat left' : ' seats left');
                    if (e.available <= 5) seatCls += ' low';
                }
                const meta = [e.venue, d ? fmtTime(e.start) : null, e.sessionCount ? e.sessionCount + ' sessions' : null].filter(Boolean).join(' · ');
                return {
                    ...e,
                    day: d ? String(d.getDate()).padStart(2, '0') : '--',
                    month: d ? d.toLocaleString('en-US', { month: 'short' }) : 'TBA',
                    kind: kindBits.join(' · '),
                    kindCls: 'kind k-' + (e.type || 'event').toLowerCase(),
                    meta,
                    priceLabel: e.minPrice ? 'From ' + money(e.minPrice) : 'Free',
                    seats,
                    seatCls,
                    cta: e.full ? (e.waitlistEnabled ? 'Join waitlist' : 'Fully booked') : 'Book',
                    ctaCls: e.full ? 'btn ghost' : 'btn',
                    fullFlag: e.full ? 'true' : 'false',
                    cardCls: 'card' + (e.type === 'Conference' ? ' hl' : '')
                };
            });
    }

    get showEmpty() {
        return !this.loading && !this.error && this.cards.length === 0;
    }

    get hasCards() {
        return this.cards.length > 0;
    }

    handleTab(event) {
        this.filter = event.currentTarget.dataset.value;
    }

    handleSearch(event) {
        this.search = event.target.value || '';
    }

    open(event) {
        const id = event.currentTarget.dataset.id;
        const full = event.currentTarget.dataset.full === 'true';
        navigate(this, { view: 'event', id, waitlist: full ? '1' : null });
    }
}
