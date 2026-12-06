// Staff video, part A: Salesforce > Assemvo > Event 360, create the event, tickets, publish, invite.
const L = require('./lib');
const O = require('./org');
const { execSync } = require('child_process');
const fs = require('fs');

const EVENT = {
  name: 'Hands-only CPR and AED Skills Class',
  date: 'Dec 19, 2026', start: '6:00 PM', end: '8:00 PM',
  venue: 'Sample Health Learning Center, Texas Medical Center',
  address: '6411 Fannin St, Houston, TX 77030',
  capacity: '20',
  summary: 'Learn hands-only CPR and how to use an AED in two hours. Practice on manikins with certified instructors. No experience needed.'
};
const LIGHTNING = 'https://orgfarm-0054ddc238-dev-ed.develop.lightning.force.com';
const SITE = 'https://orgfarm-0054ddc238-dev-ed.develop.my.site.com/events/';

(async () => {
  const front = JSON.parse(execSync('sf org open -o eventorg --url-only -p /lightning/page/home --json', { cwd: '/home/user/eventmanagment' })).result.url;
  const b = await L.launch();
  const ctx = await L.context(b);
  const p = await ctx.newPage();
  global.__p = p; global.__ctx = ctx; const t0 = await L.start(p, 'rec-staffA');
  await p.goto(front, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.locator('button[title="App Launcher"]').waitFor({ timeout: 120000 });
  await L.sleep(4000);
  await L.titleCard(p, 'Assemvo: AI-powered event management', 'Plan with AI, set up in Salesforce, register on the website, check in with QR codes, track attendance and follow up', 4200,
    "Meet Assemvo, an AI-powered event management app, built on Salesforce. Here's how it runs an event from start to finish: AI helps plan it, staff set it up, patients register online, and the team checks people in, tracks attendance, and follows up.");

  // 1. Open the app
  await L.caption(p, 'Staff start in Salesforce. Open the App Launcher and choose the Assemvo app.');
  await L.sleep(1500);
  await L.click(p, p.locator('button[title="App Launcher"]'));
  await L.type(p, p.getByPlaceholder(/Search apps/i), 'Assemvo', { delay: 110 });
  await L.sleep(1000);
  await L.click(p, p.locator('one-app-launcher-menu-item').filter({ hasText: /^\s*Assemvo\s*$/ }).or(p.getByRole('option', { name: 'Assemvo', exact: true })));
  await L.sleep(3000);
  const tab = p.locator('one-app-nav-bar-item-root a, one-app-nav-bar a').filter({ hasText: /^\s*Event 360\s*$/ });
  if (!(await p.getByRole('button', { name: 'New event' }).isVisible())) {
    await L.caption(p, 'Then open the Event 360 tab.');
    await L.hover(p, tab, 900);
    await L.click(p, tab);
  }
  await p.getByRole('button', { name: 'New event' }).waitFor({ timeout: 120000 });
  await L.sleep(3500);

  // 2. Dashboard
  await L.caption(p, 'Event 360 opens on a live dashboard: events by status, attendance, no-shows and revenue at a glance.');
  await L.hover(p, p.getByText('Upcoming', { exact: true }).first(), 900);
  await L.zoom(p, p.locator('.ptiles.four'), { hold: 2600 });
  await L.hover(p, p.getByText('Registrations, last 30 days'), 1800);

  // AI Studio
  await L.caption(p, "Assemvo is AI-powered. AI Studio opens with today's briefing, written by Salesforce Prompt Builder from live bookings.");
  await L.click(p, p.getByRole('button', { name: 'AI Studio', exact: true }), { after: 800 });
  await p.getByText('Briefing written by Salesforce Prompt Builder').waitFor({ timeout: 90000 }).catch(() => {});
  await L.sleep(800);
  await L.zoom(p, p.locator('.hero').first(), { hold: 3200, max: 1.5 });
  await L.caption(p, 'The demand radar flags sold-out events, full sessions, fast sellers and expected no-shows, each with a one-click fix.');
  await L.hover(p, p.locator('.signal').first(), 600);
  await L.zoom(p, p.locator('.signal').first(), { hold: 2600, max: 1.9 });
  await L.caption(p, 'The health awareness calendar suggests new events for upcoming awareness days, scored on how similar events filled.');
  await L.hover(p, p.locator('.idea').first(), 800);
  await L.zoom(p, p.locator('.idea').first(), { hold: 2600, max: 1.9 });
  await L.caption(p, 'Write copy asks the AI copywriter for a headline, event page text, an email and a social post, in the tone you choose.');
  await L.click(p, p.locator('.idea').first().getByRole('button', { name: 'Write copy' }), { after: 600 });
  await p.locator('.copybody').getByText('Headline', { exact: true }).waitFor({ timeout: 90000 });
  await L.sleep(1200);
  await L.zoom(p, p.locator('.copybody .field').first(), { hold: 3200, max: 1.7 });
  await L.scroll(p, 300, 1200);
  await L.caption(p, "One click turns it into a draft event. Now let's set up a CPR class ourselves.");
  await L.hover(p, p.getByRole('button', { name: 'Create draft with this copy' }), 1500);
  await L.click(p, p.getByRole('button', { name: 'Close', exact: true }), { after: 800 });
  await L.click(p, p.getByRole('button', { name: 'Events', exact: true }));
  await L.caption(p, 'The Events view lists every class, event and conference, with its status and seats.');
  await L.sleep(3500);

  // 3. New event
  await L.caption(p, "Let's create a new event: a hands-on CPR class at the Texas Medical Center.");
  await L.click(p, p.getByRole('button', { name: 'New event' }));
  const ORDER = ['Name', 'Type__c', 'Format__c', 'Status__c', 'Start__c', 'End__c', 'Venue__c', 'Address__c', 'Capacity__c', 'Theme__c', 'Summary__c', 'Description__c',
    'Registration_Opens__c', 'Registration_Closes__c', 'Online_Join_Link__c', 'Waitlist_Enabled__c', 'Image_URL__c', 'Payment_Gateway__c', 'Business_Unit__c'];
  const field = n => p.locator('section[role="dialog"] lightning-input-field').nth(ORDER.indexOf(n));
  await field('Name').locator('input').waitFor({ timeout: 60000 });
  await L.sleep(1200);
  const pick = async (n, label) => {
    await L.click(p, field(n).locator('button').first(), { after: 500 });
    await L.click(p, field(n).getByRole('option', { name: label, exact: true }), { after: 400 });
  };
  await L.type(p, field('Name').locator('input'), EVENT.name, { delay: 40 });
  await pick('Type__c', 'Class');
  await L.type(p, field('Start__c').locator('input').nth(0), EVENT.date, { delay: 60 });
  await L.type(p, field('Start__c').locator('input').nth(1), EVENT.start, { delay: 60 });
  await p.keyboard.press('Tab');
  await L.type(p, field('End__c').locator('input').nth(0), EVENT.date, { delay: 60 });
  await L.type(p, field('End__c').locator('input').nth(1), EVENT.end, { delay: 60 });
  await p.keyboard.press('Tab');
  await L.type(p, field('Venue__c').locator('input'), EVENT.venue, { delay: 25 });
  await L.caption(p, 'The street address powers the Get directions button and the map QR code in emails.');
  await L.type(p, field('Address__c').locator('input'), EVENT.address, { delay: 40 });
  await L.type(p, field('Capacity__c').locator('input'), EVENT.capacity, { delay: 80 });
  await L.caption(p, 'The theme stays on Automatic, so the CPR artwork and colors are picked for us.');
  await L.hover(p, field('Theme__c'), 600);
  await L.zoom(p, field('Theme__c'), { hold: 2200, max: 1.8 });
  await L.type(p, field('Summary__c').locator('textarea'), EVENT.summary, { delay: 14 });
  await L.caption(p, 'Waitlist is on, so people can still sign up once all 20 seats are taken.');
  await L.hover(p, field('Waitlist_Enabled__c'), 2000);
  await L.click(p, p.locator('section[role="dialog"]').getByRole('button', { name: 'Save', exact: true }));
  await L.caption(p, 'We save it as a draft, and it opens on the Tickets tab.');
  await p.getByRole('button', { name: 'Add ticket type' }).waitFor({ timeout: 60000 });
  await L.sleep(3000);

  // 4. Tickets
  const addTicket = async (name, price) => {
    await L.click(p, p.getByRole('button', { name: 'Add ticket type' }));
    const TO = ['Event__c', 'Name', 'Price__c', 'Audience__c', 'Active__c', 'Sort_Order__c'];
    const f = n => p.locator('lightning-record-edit-form').filter({ has: p.getByRole('button', { name: 'Save ticket' }) }).locator('lightning-input-field').nth(TO.indexOf(n));
    await f('Name').locator('input').waitFor({ timeout: 30000 });
    await L.type(p, f('Name').locator('input'), name, { delay: 45 });
    await L.type(p, f('Price__c').locator('input'), price, { delay: 90 });
    await L.click(p, f('Audience__c').locator('button').first(), { after: 500 });
    await L.click(p, f('Audience__c').getByRole('option', { name: 'Everyone', exact: true }), { after: 400 });
    await L.click(p, p.getByRole('button', { name: 'Save ticket' }));
    await L.sleep(2500);
  };
  await L.caption(p, 'First, a free community ticket.');
  await addTicket('Community', '0');
  await L.caption(p, 'Then a $35 ticket that includes the certification card.');
  await addTicket('Certification card', '35');
  await L.zoom(p, p.locator('.item:visible').filter({ hasText: 'Certification card' }).locator('xpath=..'), { hold: 2200, max: 1.8 });

  // 5. Instructor
  await L.caption(p, "Now add the instructor. We pick Maria's existing speaker profile, instead of creating it again.");
  await L.click(p, p.getByRole('tab', { name: /Speakers/ }));
  await L.click(p, p.getByRole('button', { name: 'Add speaker' }), { after: 1200 });
  const sdlg = p.locator('section[role="dialog"]');
  await L.type(p, sdlg.locator('lightning-record-picker input'), 'Maria', { delay: 150 });
  await L.sleep(2500);
  await L.click(p, p.locator('lightning-base-combobox-item').filter({ hasText: 'Maria Gomez' }), { after: 900 });
  await L.caption(p, "She's the instructor for the whole class, and the same profile can be reused for other classes and conferences.");
  await L.hover(p, sdlg.locator('lightning-combobox').first(), 1500);
  await L.click(p, sdlg.getByRole('button', { name: 'Save', exact: true }), { after: 2500 });
  await L.caption(p, 'Her credentials and qualifications come straight from her profile, and show on the website and in emails.');
  await L.hover(p, p.locator('.spk').filter({ hasText: 'Maria Gomez' }), 600);
  await L.zoom(p, p.locator('.spk').filter({ hasText: 'Maria Gomez' }), { hold: 2600 });

  // 5. Publish
  await L.caption(p, 'One click on Publish, and the class goes live on the public website.');
  await L.click(p, p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button'));
  await L.click(p, p.getByRole('menuitem', { name: 'Publish' }), { after: 2500 });
  await L.sleep(2500);
  const ev = O.query(`SELECT Id FROM Assemvo_Event__c WHERE Name = '${EVENT.name}' ORDER BY CreatedDate DESC LIMIT 1`)[0];
  fs.writeFileSync('event.json', JSON.stringify({ id: ev.Id, name: EVENT.name }));

  await L.caption(p, 'Open on website takes us straight to the live page.');
  await L.click(p, p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button'));
  await L.hover(p, p.getByRole('menuitem', { name: 'Open on website' }), 1200);
  await p.keyboard.press('Escape');
  await p.goto(`${SITE}?view=event&id=${ev.Id}`, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.locator('.hbody h1, h1').first().waitFor({ timeout: 90000 });
  await L.sleep(2500);
  await L.caption(p, 'Here it is, with the CPR artwork, date, address, seats left, and the instructor.');
  await L.sleep(1500);
  await L.scroll(p, 420, 1300);
  await L.zoom(p, p.locator('.spks .spk').first(), { hold: 2200 });
  await L.caption(p, null);

  // 6. Back to Event 360 and email an invitation
  await p.goto(`${LIGHTNING}/lightning/n/Assemvo_360`, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.getByRole('button', { name: 'New event' }).waitFor({ timeout: 120000 });
  await L.sleep(2500);
  await L.caption(p, 'Back in Event 360, we find the class and email an invitation to the community list.');
  await L.click(p, p.getByRole('button', { name: 'Events', exact: true }));
  await L.type(p, p.getByPlaceholder('Search events'), 'CPR and AED Skills', { delay: 60 });
  await L.sleep(2000);
  await L.click(p, p.locator('[role="button"]').filter({ hasText: EVENT.name }));
  await p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button').waitFor({ timeout: 60000 });
  await L.sleep(1500);
  await L.click(p, p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button'));
  await L.click(p, p.getByRole('menuitem', { name: 'Email invitation' }));
  const dlg = p.locator('section[role="dialog"]');
  await L.type(p, dlg.locator('textarea').nth(0), 'community.list@example.com, school.nurses@example.com', { delay: 30 });
  const note = 'Bring a friend: anyone can learn to save a life in two hours.';
  await L.type(p, dlg.locator('textarea').nth(1), note, { delay: 30 });
  await L.click(p, dlg.getByRole('button', { name: 'Send invitation' }), { after: 2500 });
  await L.sleep(1500);

  await L.caption(p, 'This is what people receive: the details, the instructor, seats left, and a Register now button.');
  const html = O.invitationHtml(ev.Id, note);
  await L.emailOverlay(p, { html, subject: 'You are invited: ' + EVENT.name, to: 'community.list@example.com' });
  await L.sleep(1500);
  await L.scrollEmail(p, 500, 1800);
  const mail = p.frameLocator('#__mail iframe');
  await L.zoom(p, mail.getByText('Led by').first(), { hold: 2200, max: 1.7 });
  await L.scrollEmail(p, 500, 1800);
  await L.zoom(p, mail.getByText('Register now').first(), { hold: 1800, max: 1.7 });
  await L.closeOverlay(p);
  await L.caption(p, "The invitation is out. Now let's see it from the patient's side.");
  await L.sleep(1500);
  await L.saveTimeline('staffA');
  await ctx.close();
  await b.close();
})().catch(async e => { console.error(e); try { await global.__p.screenshot({ path: 'x-err.png' }); await global.__ctx.close(); } catch (x) {} process.exit(1); });
