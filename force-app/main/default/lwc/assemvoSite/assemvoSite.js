import { LightningElement, api, track } from 'lwc';

const VIEWS = ['catalog', 'event', 'pay', 'stripe-return', 'manage'];

// Single-page shell for the public site: reads the view from the URL (?view=...) so emailed
// links (manage booking, waitlist invites, gateway returns) open the right screen.
export default class AssemvoSite extends LightningElement {
    @api siteTitle = 'Classes, events and conferences';
    @api brandName = 'Assemvo Events';
    @track params = {};
    view = 'catalog';

    connectedCallback() {
        this.readUrl();
        this._pop = () => this.readUrl();
        window.addEventListener('popstate', this._pop);
    }

    disconnectedCallback() {
        window.removeEventListener('popstate', this._pop);
    }

    readUrl() {
        const q = new URLSearchParams(window.location.search);
        const p = {};
        q.forEach((v, k) => { p[k] = v; });
        this.params = p;
        this.view = VIEWS.includes(p.view) ? p.view : 'catalog';
    }

    handleNavigate(event) {
        const p = event.detail || {};
        const q = new URLSearchParams();
        Object.keys(p).forEach((k) => { if (p[k] !== undefined && p[k] !== null && p[k] !== '') q.set(k, p[k]); });
        const search = q.toString();
        window.history.pushState({}, '', window.location.pathname + (search ? '?' + search : ''));
        this.readUrl();
        window.scrollTo(0, 0);
    }

    goHome() {
        this.handleNavigate({ detail: {} });
    }

    get isCatalog() { return this.view === 'catalog'; }
    get isEvent() { return this.view === 'event'; }
    get isPay() { return this.view === 'pay'; }
    get isStripeReturn() { return this.view === 'stripe-return'; }
    get isManage() { return this.view === 'manage'; }
    get year() { return new Date().getFullYear(); }
}
