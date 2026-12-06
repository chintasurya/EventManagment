import { LightningElement, api } from 'lwc';
import getEvents from '@salesforce/apex/AssemvoSiteController.getEvents';
import { fmtTime, money, errorMessage, navigate, artFor, artUrl, countdown } from 'c/assemvoUtils';

const TABS = [
    { value: 'All', label: 'All' },
    { value: 'Conference', label: 'Conferences' },
    { value: 'Class', label: 'Classes' },
    { value: 'Event', label: 'Events' }
];
const FORMATS = [
    { value: 'All', label: 'Any format' },
    { value: 'In Person', label: 'In person' },
    { value: 'Online', label: 'Online' },
    { value: 'Hybrid', label: 'Hybrid' }
];
const SORTS = [
    { value: 'soon', label: 'Soonest first' },
    { value: 'popular', label: 'Most popular' },
    { value: 'price', label: 'Price: low to high' }
];
const ROTATE_MS = 6000;

// Public catalog: featured carousel, search, type, format and topic filters, sort, and image cards.
export default class AssemvoCatalog extends LightningElement {
    @api siteTitle;
    events = [];
    filter = 'All';
    format = 'All';
    sort = 'soon';
    topic = null;
    search = '';
    loading = true;
    error;
    slide = 0;
    skeletons = [1, 2, 3, 4, 5, 6];
    _timer;
    _paused = false;

    connectedCallback() {
        this.load();
    }

    disconnectedCallback() {
        window.clearInterval(this._timer);
    }

    async load() {
        this.loading = true;
        this.error = undefined;
        try {
            this.events = (await getEvents({ typeFilter: 'All' })).map((e) => this.decorate(e));
        } catch (e) {
            this.error = errorMessage(e);
        }
        this.loading = false;
        window.clearInterval(this._timer);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this._timer = window.setInterval(() => { if (!this._paused) this.step(1); }, ROTATE_MS);
    }

    decorate(e) {
        const d = e.start ? new Date(e.start) : null;
        const theme = e.theme || { key: 'community', label: 'Community', color: '#3b2a6b', accent: '#f3f0fa' };
        const cap = e.capacity || 0;
        const avail = e.available === null || e.available === undefined ? null : Math.max(0, e.available);
        const fill = cap ? Math.min(100, Math.round(((cap - (avail || 0)) / cap) * 100)) : 0;
        const days = e.start && e.end ? Math.round((new Date(e.end) - new Date(e.start)) / 86400000) + 1 : 1;
        const kindBits = [e.type];
        if (e.type === 'Conference' && days > 1) kindBits.push(days + ' days');
        let badge = null;
        let badgeCls = 'badge';
        if (e.full) { badge = e.waitlistEnabled ? 'Waitlist open' : 'Sold out'; badgeCls += ' hot'; }
        else if (cap && fill >= 75) { badge = 'Almost full'; badgeCls += ' warm'; }
        else if (!e.minPrice) { badge = 'Free'; badgeCls += ' free'; }
        let seats = '';
        let seatCls = 'seats';
        if (e.full) { seats = 'Fully booked'; seatCls += ' low'; }
        else if (avail !== null && cap) { seats = `${avail} of ${cap} seats left`; if (avail <= 5) seatCls += ' low'; }
        const place = e.format === 'Online' ? 'Online' : [e.venue, e.format === 'Hybrid' ? 'or online' : null].filter(Boolean).join(' ');
        return {
            ...e,
            theme,
            themeKey: theme.key,
            themeLabel: theme.label,
            image: artFor(e),
            day: d ? String(d.getDate()).padStart(2, '0') : '--',
            month: d ? d.toLocaleString('en-US', { month: 'short' }) : 'TBA',
            whenText: d ? `${d.toLocaleString('en-US', { weekday: 'short', month: 'short', day: 'numeric' })}, ${fmtTime(e.start)}` : 'Date to be announced',
            countdown: countdown(e.start),
            place: place || 'Venue to be announced',
            kind: kindBits.join(' · '),
            fill,
            hasBar: !!cap,
            barStyle: `width:${fill}%`,
            badge,
            badgeCls,
            seats,
            seatCls,
            priceLabel: e.minPrice ? 'From ' + money(e.minPrice) : 'Free',
            cta: e.full ? (e.waitlistEnabled ? 'Join waitlist' : 'Fully booked') : 'Book now',
            ctaCls: 'cta' + (e.full ? ' ghost' : ''),
            fullFlag: e.full ? 'true' : 'false',
            vars: `--c:${theme.color};--a:${theme.accent}`,
            haystack: [e.name, e.summary, e.venue, e.type, e.format, theme.label].join(' ').toLowerCase()
        };
    }

    // ---------- featured carousel ----------

    get featuredList() {
        const open = this.events.filter((e) => e.start);
        const pick = [...open].sort((a, b) => (b.type === 'Conference') - (a.type === 'Conference') || b.fill - a.fill).slice(0, 4);
        return pick.sort((a, b) => new Date(a.start) - new Date(b.start));
    }

    get hasFeatured() { return !this.loading && this.featuredList.length > 0; }

    get featured() {
        return this.featuredList.map((e, i) => ({
            ...e,
            slideCls: 'slide' + (i === this.slide % this.featuredList.length ? ' on' : ''),
            hidden: i === this.slide % this.featuredList.length ? 'false' : 'true',
            bg: `background-image:url('${e.image}')`,
            chip: `background:${e.theme.color}`,
            cta: e.full ? 'Join the waitlist' : 'See details and book'
        }));
    }

    get dots() {
        return this.featuredList.map((e, i) => ({ key: e.id, i, label: `Show ${e.name}`, cls: 'dot' + (i === this.slide % this.featuredList.length ? ' on' : '') }));
    }

    step(d) {
        const n = this.featuredList.length;
        if (n) this.slide = (this.slide + d + n) % n;
    }
    next() { this.step(1); }
    prev() { this.step(-1); }
    goTo(event) { this.slide = Number(event.currentTarget.dataset.i); }
    pause() { this._paused = true; }
    resume() { this._paused = false; }

    // ---------- filters ----------

    get tabs() {
        return TABS.map((t) => {
            const count = t.value === 'All' ? this.events.length : this.events.filter((e) => e.type === t.value).length;
            return { ...t, count, cls: 'tab' + (t.value === this.filter ? ' on' : '') };
        });
    }
    get formats() { return FORMATS.map((f) => ({ ...f, selected: f.value === this.format })); }
    get sorts() { return SORTS.map((s) => ({ ...s, selected: s.value === this.sort })); }

    get topics() {
        const map = new Map();
        this.events.forEach((e) => {
            if (!map.has(e.themeKey)) map.set(e.themeKey, { key: e.themeKey, label: e.themeLabel, count: 0 });
            map.get(e.themeKey).count++;
        });
        return Array.from(map.values())
            .sort((a, b) => b.count - a.count)
            .map((t) => ({
                ...t,
                unit: t.count === 1 ? 'event' : 'events',
                thumb: `background-image:url('${artUrl(t.key)}')`,
                cls: 'topic' + (this.topic === t.key ? ' on' : '')
            }));
    }
    get hasTopics() { return !this.loading && this.topics.length > 1; }

    get cards() {
        const term = this.search.trim().toLowerCase();
        const list = this.events
            .filter((e) => this.filter === 'All' || e.type === this.filter)
            .filter((e) => this.format === 'All' || e.format === this.format)
            .filter((e) => !this.topic || e.themeKey === this.topic)
            .filter((e) => !term || term.split(/\s+/).every((w) => e.haystack.includes(w)));
        if (this.sort === 'popular') list.sort((a, b) => b.fill - a.fill);
        else if (this.sort === 'price') list.sort((a, b) => (a.minPrice || 0) - (b.minPrice || 0));
        else list.sort((a, b) => new Date(a.start || 8.64e15) - new Date(b.start || 8.64e15));
        return list;
    }

    get hasCards() { return !this.loading && this.cards.length > 0; }
    get showEmpty() { return !this.loading && !this.error && this.cards.length === 0; }
    get hasFilters() { return this.filter !== 'All' || this.format !== 'All' || !!this.topic || !!this.search.trim(); }
    get resultText() {
        const n = this.cards.length;
        return `Showing ${n} ${n === 1 ? 'event' : 'events'}`;
    }

    handleTab(event) { this.filter = event.currentTarget.dataset.value; }
    handleFormat(event) { this.format = event.target.value; }
    handleSort(event) { this.sort = event.target.value; }
    handleSearch(event) { this.search = event.target.value || ''; }
    handleTopic(event) {
        const k = event.currentTarget.dataset.key;
        this.topic = this.topic === k ? null : k;
    }
    clearFilters() {
        this.filter = 'All';
        this.format = 'All';
        this.topic = null;
        this.search = '';
    }

    open(event) {
        const id = event.currentTarget.dataset.id;
        const full = event.currentTarget.dataset.full === 'true';
        navigate(this, { view: 'event', id, waitlist: full ? '1' : null });
    }

    openKey(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            this.open(event);
        }
    }
}
