import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import getInsights from '@salesforce/apex/AssemvoAiController.getInsights';
import getAiBriefing from '@salesforce/apex/AssemvoAiController.getAiBriefing';

const BRIEF_CACHE = 'assemvoAiBriefing';
const BRIEF_TTL = 30 * 60 * 1000;
import createFromSuggestion from '@salesforce/apex/AssemvoAiController.createFromSuggestion';
import createRepeat from '@salesforce/apex/AssemvoAiController.createRepeat';
import createOverflow from '@salesforce/apex/AssemvoAiController.createOverflow';
import draftCopy from '@salesforce/apex/AssemvoAiController.draftCopy';
import applyCopy from '@salesforce/apex/AssemvoAiController.applyCopy';

const KIND = {
    SOLD_OUT: { label: 'Sold out', color: '#ba0517', icon: 'utility:ban' },
    SESSION_FULL: { label: 'Session full', color: '#dd7a01', icon: 'utility:people' },
    FAST: { label: 'Selling fast', color: '#2e844a', icon: 'utility:trending' },
    LOW_FILL: { label: 'Needs promotion', color: '#0176d3', icon: 'utility:announcement' },
    NO_SHOW: { label: 'No-show risk', color: '#5a4b9a', icon: 'utility:clock' }
};
const TONES = ['Friendly and professional', 'Warm and reassuring', 'Upbeat and energetic', 'Formal and clinical'].map((t) => ({ label: t, value: t }));

// AI Studio: suggestions from the health awareness calendar, demand signals with one-click
// fixes (repeat date, overflow room, promotion) and topic interest. Copy is written by Salesforce
// Prompt Builder; a Claude key or built-in templates are the fallback.
export default class AssemvoAiStudio extends LightningElement {
    data;
    loading = false;
    busyKey;
    confirm;      // { kind, title, text, id, invite }
    copy;         // { eventId, key, title, result, tone, loading, error }
    tones = TONES;
    calFilter = 'all';
    ai;           // Prompt Builder briefing { source, headline, points, notice }
    aiLoading = false;

    connectedCallback() { this.load(); }

    async load(event) {
        const force = !!(event && event.type === 'click');
        this.loading = true;
        try {
            this.data = await getInsights();
        } catch (e) {
            this.toast('Could not load AI Studio', this.msg(e), 'error');
        }
        this.loading = false;
        if (this.data) this.loadBriefing(force);
    }

    // The written briefing costs one Einstein request, so it is reused for 30 minutes in this
    // browser session while the underlying facts are unchanged. Refresh asks for a new one.
    async loadBriefing(force) {
        const sig = JSON.stringify(this.data.briefing);
        if (!force) {
            try {
                const c = JSON.parse(window.sessionStorage.getItem(BRIEF_CACHE) || 'null');
                if (c && c.sig === sig && Date.now() - c.at < BRIEF_TTL) { this.ai = c.ai; return; }
            } catch (e) { /* storage unavailable */ }
        }
        this.aiLoading = true;
        try {
            const ai = await getAiBriefing();
            this.ai = ai;
            if (ai.source === 'Prompt Builder') {
                try { window.sessionStorage.setItem(BRIEF_CACHE, JSON.stringify({ sig, at: Date.now(), ai })); } catch (e) { /* ignore */ }
            }
        } catch (e) {
            this.ai = { source: 'Rules', notice: this.msg(e) };
        }
        this.aiLoading = false;
    }

    // ---------- view models ----------

    get aiWritten() { return this.ai && this.ai.source === 'Prompt Builder'; }
    get aiHeadline() { return this.aiWritten ? this.ai.headline : null; }
    get briefing() {
        const lines = this.aiWritten ? this.ai.points : (this.data ? this.data.briefing : []);
        return lines.map((t, i) => ({ key: 'b' + i, text: t }));
    }
    get engine() {
        if (!this.data) return '';
        if (this.aiLoading) return 'Rules briefing · Prompt Builder is writing today\'s briefing...';
        if (this.aiWritten) return 'Briefing written by Salesforce Prompt Builder (Einstein Trust Layer) from live demand signals';
        return 'Rules briefing' + (this.ai && this.ai.notice ? ` (${this.ai.notice})` : '');
    }
    get updated() { return this.data ? this.fmt(this.data.generatedAt, true) : ''; }

    get signals() {
        if (!this.data) return [];
        return this.data.radar.map((s) => {
            const k = KIND[s.kind] || { label: s.kind, color: '#8c8c8c', icon: 'utility:info' };
            const m = s.metrics || {};
            const chips = [];
            if (m.capacity) chips.push({ key: 'f', text: `${m.registered} / ${m.capacity} booked (${m.fill}%)` });
            else chips.push({ key: 'f', text: `${m.registered} booked` });
            if (m.waitlist) chips.push({ key: 'w', text: `${m.waitlist} waiting` });
            if (m.last7) chips.push({ key: 'v', text: `${m.last7} in last 7 days` });
            chips.push({ key: 'd', text: m.daysAway === 0 ? 'today' : `in ${m.daysAway} days` });
            return {
                ...s, kindLabel: k.label, icon: k.icon, chips,
                style: `border-left-color:${k.color}`, badge: `background:${k.color}`,
                when: this.fmt(s.start, false), busy: this.busyKey === s.id
            };
        });
    }
    get hasSignals() { return this.signals.length > 0; }
    get signalCount() { return this.signals.length; }

    get calFilters() {
        return [
            { value: 'all', label: 'All' }, { value: 'open', label: 'Not planned yet' }, { value: 'soon', label: 'Next 60 days' }
        ].map((f) => ({ ...f, variant: f.value === this.calFilter ? 'brand' : 'neutral' }));
    }
    get suggestions() {
        if (!this.data) return [];
        return this.data.calendar
            .filter((c) => this.calFilter === 'all' || (this.calFilter === 'open' ? !c.planned : c.daysAway <= 60))
            .map((c) => ({
                ...c,
                strip: `background:${c.color}`,
                scoreStyle: `width:${Math.max(4, c.score)}%;background:${c.color}`,
                dateLabel: this.fmt(c.date + 'T12:00:00', false, true),
                days: c.daysAway === 0 ? 'Today' : `${c.daysAway} days`,
                startLabel: this.fmt(c.start, true),
                priceLabel: c.price ? `$${Number(c.price).toFixed(0)}` : 'Free',
                sessionList: (c.sessions || []).join(' · '),
                reasonList: (c.reasons || []).map((r, i) => ({ key: c.key + i, text: r })),
                timingCls: 'timing ' + (c.timing === 'Ideal lead time' ? 'good' : c.timing === 'Short notice' ? 'bad' : 'mid'),
                busy: this.busyKey === c.key
            }));
    }
    get hasSuggestions() { return this.suggestions.length > 0; }

    get topics() {
        if (!this.data) return [];
        const max = Math.max(1, ...this.data.topics.map((t) => t.score));
        return this.data.topics.map((t, i) => ({
            ...t, key: t.topic, rank: i + 1,
            bar: `width:${Math.round((t.score / max) * 100)}%`,
            detail: [t.fill != null ? `${t.fill}% full` : null, `${t.waitlist} waiting`, t.attendance != null ? `${t.attendance}% attended` : null, `${t.events} events`]
                .filter((x) => x).join(' · ')
        }));
    }
    get hasTopics() { return this.topics.length > 0; }

    // ---------- actions ----------

    setCalFilter(e) { this.calFilter = e.currentTarget.dataset.value; }

    openEvent(e) {
        const id = e.currentTarget.dataset.event;
        if (id) this.dispatchEvent(new CustomEvent('openevent', { detail: { id } }));
    }

    signalAction(e) {
        const s = this.signals.find((x) => x.id === e.currentTarget.dataset.id);
        if (!s) return;
        if (s.action === 'PROMOTE') {
            this.openCopy({ eventId: s.eventId, title: s.eventName });
        } else if (s.action === 'REPEAT') {
            this.confirm = {
                kind: 'REPEAT', id: s.eventId, invite: true, title: 'Open a repeat date',
                text: `Copies "${s.eventName}" one week later with its agenda, speakers and tickets, publishes it, and moves the people on the waitlist to the new date.`
            };
        } else if (s.action === 'OVERFLOW') {
            this.confirm = {
                kind: 'OVERFLOW', id: s.sessionId, invite: true, title: 'Add an overflow session',
                text: 'Copies the session into an overflow room at the same time with the same speakers. If the event itself is full, its capacity is raised to match.'
            };
        }
    }

    toggleInvite(e) { this.confirm = { ...this.confirm, invite: e.target.checked }; }
    closeConfirm() { this.confirm = undefined; }

    async runConfirm() {
        const c = this.confirm;
        this.confirm = undefined;
        this.busyKey = c.kind === 'REPEAT' ? `${c.id}:SOLD_OUT` : null;
        try {
            if (c.kind === 'REPEAT') {
                const r = await createRepeat({ eventId: c.id, inviteWaitlist: c.invite });
                this.toast('Repeat date created', `${r.name}: ${r.moved} moved from the waitlist, ${r.invited} invited.${r.note ? ' ' + r.note : ''}`, 'success');
            } else {
                const r = await createOverflow({ sessionId: c.id, inviteWaitlist: c.invite });
                this.toast('Overflow session added', `${r.invited} people invited.${r.capacityRaised ? ' Event capacity raised.' : ''}`, 'success');
            }
            this.dispatchEvent(new CustomEvent('changed'));
            await this.load();
        } catch (e) {
            this.toast('Could not complete the action', this.msg(e), 'error');
        }
        this.busyKey = undefined;
    }

    async createDraft(e) {
        const key = e.currentTarget.dataset.key;
        this.busyKey = key;
        try {
            const id = await createFromSuggestion({ key });
            this.toast('Draft created', 'Review the details, then publish when ready.', 'success');
            this.dispatchEvent(new CustomEvent('changed'));
            this.dispatchEvent(new CustomEvent('openevent', { detail: { id } }));
        } catch (err) {
            this.toast('Could not create the draft', this.msg(err), 'error');
        }
        this.busyKey = undefined;
    }

    suggestionCopy(e) {
        const c = this.data.calendar.find((x) => x.key === e.currentTarget.dataset.key);
        this.openCopy({ key: c.key, title: c.title });
    }

    openCopy({ eventId, key, title }) {
        this.copy = { eventId, key, title, tone: TONES[0].value, loading: true };
        this.generate();
    }

    async generate() {
        this.copy = { ...this.copy, loading: true, error: undefined };
        try {
            const result = await draftCopy({ eventId: this.copy.eventId || null, suggestionKey: this.copy.key || null, tone: this.copy.tone });
            this.copy = { ...this.copy, result, loading: false };
        } catch (e) {
            this.copy = { ...this.copy, loading: false, error: this.msg(e) };
        }
    }

    setTone(e) { this.copy = { ...this.copy, tone: e.detail.value }; }
    closeCopy() { this.copy = undefined; }
    get copySource() {
        if (!this.copy || !this.copy.result) return '';
        const r = this.copy.result;
        if (r.source === 'Prompt Builder') return 'Written with Salesforce Prompt Builder (Einstein Trust Layer)';
        const why = r.notice ? ` ${r.notice}` : '';
        return r.source === 'Claude' ? `Written by Claude (${r.model}), fallback.${why}` : `Built-in template.${why}`;
    }
    get copySaveLabel() { return this.copy && this.copy.eventId ? 'Save to event page' : 'Create draft with this copy'; }

    async saveCopy() {
        const c = this.copy;
        try {
            let id = c.eventId;
            if (!id) id = await createFromSuggestion({ key: c.key });
            await applyCopy({ eventId: id, summary: c.result.summary, description: c.result.description });
            this.toast('Saved', c.eventId ? 'Summary and description updated.' : 'Draft created with this copy.', 'success');
            this.copy = undefined;
            this.dispatchEvent(new CustomEvent('changed'));
            if (!c.eventId) this.dispatchEvent(new CustomEvent('openevent', { detail: { id } }));
        } catch (e) {
            this.toast('Could not save', this.msg(e), 'error');
        }
    }

    copyText(e) {
        const f = e.currentTarget.dataset.field;
        if (navigator.clipboard && this.copy && this.copy.result) navigator.clipboard.writeText(this.copy.result[f] || '');
        this.toast('Copied', 'Copied to the clipboard.', 'success');
    }

    // ---------- helpers ----------

    fmt(value, withTime, dateOnly) {
        if (!value) return '';
        const opts = withTime
            ? { weekday: 'short', month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit', timeZone: TIME_ZONE }
            : { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', timeZone: dateOnly ? 'UTC' : TIME_ZONE };
        return new Intl.DateTimeFormat(undefined, opts).format(new Date(dateOnly ? value.replace('T12:00:00', 'T12:00:00Z') : value));
    }
    toast(title, message, variant) { this.dispatchEvent(new ShowToastEvent({ title, message, variant })); }
    msg(e) { return (e && e.body && e.body.message) || (e && e.message) || 'Unknown error'; }
}
