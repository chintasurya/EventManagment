// Shared helpers for the Convene site components.
export function fmtDate(value, opts) {
    if (!value) return '';
    return new Intl.DateTimeFormat('en-US', opts || { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric' }).format(new Date(value));
}

export function fmtTime(value) {
    if (!value) return '';
    return new Intl.DateTimeFormat('en-US', { hour: 'numeric', minute: '2-digit', timeZoneName: 'short' }).format(new Date(value));
}

export function fmtRange(start, end) {
    if (!start) return 'Date to be announced';
    const s = new Date(start);
    const e = end ? new Date(end) : null;
    const day = fmtDate(start);
    if (!e) return `${day}, ${fmtTime(start)}`;
    if (s.toDateString() === e.toDateString()) return `${day}, ${fmtTime(start)} to ${fmtTime(end)}`;
    return `${day} to ${fmtDate(end)}`;
}

export function money(value) {
    if (value === null || value === undefined || Number(value) === 0) return 'Free';
    return new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' }).format(value);
}

export function errorMessage(error) {
    if (!error) return 'Something went wrong. Please try again.';
    if (error.body && error.body.message) return error.body.message;
    if (error.message) return error.message;
    return 'Something went wrong. Please try again.';
}

export function siteBaseUrl() {
    return window.location.origin + window.location.pathname;
}

export function googleCalendarLink(title, start, end, details, location) {
    if (!start) return null;
    const f = (d) => new Date(d).toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '');
    const e = end || new Date(new Date(start).getTime() + 3600000).toISOString();
    const p = new URLSearchParams({ action: 'TEMPLATE', text: title || '', dates: `${f(start)}/${f(e)}`, details: details || '', location: location || '' });
    return 'https://calendar.google.com/calendar/render?' + p.toString();
}

export function navigate(component, params) {
    component.dispatchEvent(new CustomEvent('navigate', { detail: params, bubbles: true, composed: true }));
}
