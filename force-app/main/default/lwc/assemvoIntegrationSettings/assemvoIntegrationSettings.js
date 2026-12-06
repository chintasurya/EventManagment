import { LightningElement } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getPaymentSettings from '@salesforce/apex/AssemvoStaffController.getPaymentSettings';
import savePaymentSettings from '@salesforce/apex/AssemvoStaffController.savePaymentSettings';
import testPaymentSettings from '@salesforce/apex/AssemvoStaffController.testPaymentSettings';
import getAiSettings from '@salesforce/apex/AssemvoAiController.getAiSettings';
import saveAiSettings from '@salesforce/apex/AssemvoAiController.saveAiSettings';
import testAiSettings from '@salesforce/apex/AssemvoAiController.testAiSettings';
import testPromptBuilder from '@salesforce/apex/AssemvoAiController.testPromptBuilder';

// Plug-and-play keys for Stripe and Claude, and a check of the Prompt Builder template. Keys are typed here once, saved encrypted in
// Salesforce and never sent back to the browser (only a short hint such as sk_test_...1234).
export default class AssemvoIntegrationSettings extends LightningElement {
    pay;
    payDraft;
    ai;
    aiDraft;
    busy = false;
    pbTest;

    connectedCallback() { this.load(); }

    async load() {
        try {
            const [pay, ai] = await Promise.all([getPaymentSettings(), getAiSettings()]);
            this.pay = pay;
            this.payDraft = { active: pay.active, currency: pay.currency, publishableKey: pay.publishableKey || '', secretKey: '', webhookSecret: '' };
            this.ai = ai;
            this.aiDraft = { active: ai.active, model: ai.model, apiKey: '' };
        } catch (e) {
            this.toast('Could not load settings', this.msg(e), 'error');
        }
    }

    get ready() { return this.payDraft && this.aiDraft; }
    get payKeyPlaceholder() { return this.pay && this.pay.keyHint ? `Saved (${this.pay.keyHint}). Leave blank to keep it` : 'sk_test_...'; }
    get hookPlaceholder() { return this.pay && this.pay.hasWebhookSecret ? 'Saved. Leave blank to keep it' : 'whsec_... (optional)'; }
    get aiKeyPlaceholder() { return this.ai && this.ai.keyHint ? `Saved (${this.ai.keyHint}). Leave blank to keep it` : 'sk-ant-...'; }
    get payMode() {
        if (!this.pay || !this.pay.keyHint) return { label: 'Not connected', cls: 'mode off' };
        return this.pay.testMode ? { label: 'Test mode', cls: 'mode test' } : { label: 'LIVE mode', cls: 'mode live' };
    }
    get payStatus() { return this.pay && this.pay.active ? 'Stripe takes payments for paid tickets.' : 'The built-in test gateway takes payments (no real charges).'; }
    get payTest() { return this.result(this.pay); }
    get aiTest() { return this.result(this.ai); }
    get pbTestCls() { return 'testres ' + (this.pbTest && this.pbTest.startsWith('Failed') ? 'bad' : 'ok'); }
    get payTestCls() { return this.resultCls(this.pay); }
    get aiTestCls() { return this.resultCls(this.ai); }

    result(s) {
        if (!s || !s.lastTestResult) return null;
        const when = s.lastTested ? new Date(s.lastTested).toLocaleString() : '';
        return `${s.lastTestResult} (${when})`;
    }
    resultCls(s) { return 'testres ' + (s && s.lastTestResult && s.lastTestResult.startsWith('Failed') ? 'bad' : 'ok'); }

    handlePay(e) {
        const f = e.target.dataset.field;
        this.payDraft = { ...this.payDraft, [f]: e.target.type === 'toggle' ? e.target.checked : e.target.value };
    }
    handleAi(e) {
        const f = e.target.dataset.field;
        this.aiDraft = { ...this.aiDraft, [f]: e.target.type === 'toggle' ? e.target.checked : e.target.value };
    }

    async savePay() {
        await this.run(async () => {
            await savePaymentSettings({ settingsJson: JSON.stringify(this.payDraft) });
            this.toast('Payment settings saved', this.payDraft.active ? 'Paid tickets now go to Stripe Checkout.' : 'Stripe is off; the test gateway is used.', 'success');
        });
    }
    async testPay() {
        await this.run(async () => {
            const r = await testPaymentSettings();
            this.toast(r.startsWith('Failed') ? 'Stripe test failed' : 'Stripe connected', r, r.startsWith('Failed') ? 'error' : 'success');
        });
    }
    async saveAi() {
        await this.run(async () => {
            await saveAiSettings({ settingsJson: JSON.stringify(this.aiDraft) });
            this.toast('AI settings saved', this.aiDraft.active ? 'Claude is the fallback when Prompt Builder is not available.' : 'AI Studio uses built-in rules and templates.', 'success');
        });
    }
    async testPb() {
        this.busy = true;
        this.pbTest = 'Asking Prompt Builder for a sample...';
        try {
            this.pbTest = await testPromptBuilder();
        } catch (e) {
            this.pbTest = 'Failed: ' + this.msg(e);
        } finally {
            this.busy = false;
        }
    }

    async testAi() {
        await this.run(async () => {
            const r = await testAiSettings();
            this.toast(r.startsWith('Failed') ? 'Claude test failed' : 'Claude connected', r, r.startsWith('Failed') ? 'error' : 'success');
        });
    }

    async run(fn) {
        this.busy = true;
        try {
            await fn();
            await this.load();
        } catch (e) {
            this.toast('Could not save', this.msg(e), 'error');
        }
        this.busy = false;
    }

    copyWebhook() {
        if (navigator.clipboard && this.pay) navigator.clipboard.writeText(this.pay.webhookUrl);
        this.toast('Copied', 'Webhook URL copied to the clipboard.', 'success');
    }

    toast(title, message, variant) { this.dispatchEvent(new ShowToastEvent({ title, message, variant })); }
    msg(e) { return (e && e.body && e.body.message) || (e && e.message) || 'Unknown error'; }
}
