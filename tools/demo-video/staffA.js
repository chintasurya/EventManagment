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
  const ctx = await L.context(b, { videoDir: 'rec-staffA' });
  const p = await ctx.newPage();
  global.__p = p; global.__ctx = ctx; const t0 = Date.now();
  await p.goto(front, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.locator('button[title="App Launcher"]').waitFor({ timeout: 120000 });
  await L.sleep(4000);
  fs.writeFileSync('trim-staffA.txt', String((Date.now() - t0) / 1000));
  await L.titleCard(p, 'Staff journey: create and run an event', 'From Salesforce to the end of the event: set up, tickets, publish, invite, check in with QR, close out and follow up', 4200);

  // 1. Open the app
  await L.caption(p, 'Staff sign in to Salesforce and open the Assemvo app from the App Launcher', 'Step 1');
  await L.sleep(1500);
  await L.click(p, p.locator('button[title="App Launcher"]'));
  await L.type(p, p.getByPlaceholder(/Search apps/i), 'Assemvo', { delay: 110 });
  await L.sleep(1000);
  await L.click(p, p.locator('one-app-launcher-menu-item').filter({ hasText: /^\s*Assemvo\s*$/ }).or(p.getByRole('option', { name: 'Assemvo', exact: true })));
  await L.sleep(3000);
  const tab = p.locator('one-app-nav-bar-item-root a, one-app-nav-bar a').filter({ hasText: /^\s*Event 360\s*$/ });
  if (!(await p.getByRole('button', { name: 'New event' }).isVisible())) {
    await L.caption(p, 'The Assemvo app: open the Event 360 tab', 'Step 1');
    await L.hover(p, tab, 900);
    await L.click(p, tab);
  }
  await p.getByRole('button', { name: 'New event' }).waitFor({ timeout: 120000 });
  await L.sleep(3500);

  // 2. Dashboard
  await L.caption(p, 'Event 360 opens on the dashboard: events by status, registrations, attendance, no-shows and revenue', 'Step 2');
  await L.hover(p, p.getByText('Upcoming', { exact: true }).first(), 1500);
  await L.hover(p, p.getByText('Attendance rate (completed)'), 1500);
  await L.hover(p, p.getByText('Registrations, last 30 days'), 1800);
  await L.click(p, p.getByRole('button', { name: 'Events', exact: true }));
  await L.caption(p, 'The Events view lists every class, event and conference with its status and seats', 'Step 2');
  await L.sleep(3500);

  // 3. New event
  await L.caption(p, 'Create a new event: a hands-on CPR class at the Texas Medical Center', 'Step 3');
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
  await L.caption(p, 'The street address drives the Get directions button and the Google Maps QR code in emails', 'Step 3');
  await L.type(p, field('Address__c').locator('input'), EVENT.address, { delay: 40 });
  await L.type(p, field('Capacity__c').locator('input'), EVENT.capacity, { delay: 80 });
  await L.caption(p, 'Theme stays on Automatic: "CPR" in the name gives the CPR artwork and colors on the site and in emails', 'Step 3');
  await L.hover(p, field('Theme__c'), 2600);
  await L.type(p, field('Summary__c').locator('textarea'), EVENT.summary, { delay: 14 });
  await L.caption(p, 'Waitlist is on, so people can still join once the 20 seats are taken', 'Step 3');
  await L.hover(p, field('Waitlist_Enabled__c'), 2000);
  await L.click(p, p.locator('section[role="dialog"]').getByRole('button', { name: 'Save', exact: true }));
  await L.caption(p, 'Saved as a Draft. Event 360 opens it on the Tickets tab, ready for ticket types', 'Step 3');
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
  await L.caption(p, 'Add a free community ticket', 'Step 4');
  await addTicket('Community', '0');
  await L.caption(p, 'and a paid ticket that includes the certification card. Payments run through the configured gateway', 'Step 4');
  await addTicket('Certification card', '35');
  await L.sleep(1500);

  // 5. Instructor
  await L.caption(p, 'Add the instructor: pick an existing speaker profile instead of creating it again', 'Step 5');
  await L.click(p, p.getByRole('tab', { name: /Speakers/ }));
  await L.click(p, p.getByRole('button', { name: 'Add speaker' }), { after: 1200 });
  const sdlg = p.locator('section[role="dialog"]');
  await L.type(p, sdlg.locator('lightning-record-picker input'), 'Maria', { delay: 150 });
  await L.sleep(2500);
  await L.click(p, p.locator('lightning-base-combobox-item').filter({ hasText: 'Maria Gomez' }), { after: 900 });
  await L.caption(p, 'Role: Instructor, for the whole class. The same profile can also be added to other classes and conference sessions', 'Step 5');
  await L.hover(p, sdlg.locator('lightning-combobox').first(), 1500);
  await L.click(p, sdlg.getByRole('button', { name: 'Save', exact: true }), { after: 2500 });
  await L.caption(p, 'Her credentials, qualifications and disclosure come from the profile and appear on the website and in emails', 'Step 5');
  await L.hover(p, p.locator('.spk').filter({ hasText: 'Maria Gomez' }), 4000);

  // 5. Publish
  await L.caption(p, 'Publish: the class goes live on the public website and registration opens', 'Step 6');
  await L.click(p, p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button'));
  await L.click(p, p.getByRole('menuitem', { name: 'Publish' }), { after: 2500 });
  await L.sleep(2500);
  const ev = O.query(`SELECT Id FROM Assemvo_Event__c WHERE Name = '${EVENT.name}' ORDER BY CreatedDate DESC LIMIT 1`)[0];
  fs.writeFileSync('event.json', JSON.stringify({ id: ev.Id, name: EVENT.name }));

  await L.caption(p, 'Actions > Open on website shows the live event page', 'Step 6');
  await L.click(p, p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button'));
  await L.hover(p, p.getByRole('menuitem', { name: 'Open on website' }), 1200);
  await p.keyboard.press('Escape');
  await p.goto(`${SITE}?view=event&id=${ev.Id}`, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.locator('.hbody h1, h1').first().waitFor({ timeout: 90000 });
  await L.sleep(2500);
  await L.caption(p, 'Live on the website with the CPR artwork, date, address, directions, seats left and the instructor', 'Step 6');
  await L.sleep(3500);
  await L.scroll(p, 500, 1500);
  await L.sleep(2500);
  await L.caption(p, null);

  // 6. Back to Event 360 and email an invitation
  await p.goto(`${LIGHTNING}/lightning/n/Assemvo_360`, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.getByRole('button', { name: 'New event' }).waitFor({ timeout: 120000 });
  await L.sleep(2500);
  await L.caption(p, 'Back in Event 360: find the class and send an email invitation', 'Step 7');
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

  await L.caption(p, 'What the invitee receives: CPR banner, details, the instructor, seats left and a Register now button', 'Step 7');
  const html = O.invitationHtml(ev.Id, note);
  await L.emailOverlay(p, { html, subject: 'You are invited: ' + EVENT.name, to: 'community.list@example.com' });
  await L.sleep(2500);
  await L.scrollEmail(p, 500, 1800);
  await L.sleep(3000);
  await L.scrollEmail(p, 500, 1800);
  await L.sleep(3000);
  await L.closeOverlay(p);
  await L.caption(p, 'Next: a patient registers on the website (see the patient registration video)');
  await L.sleep(3500);
  await ctx.close();
  await b.close();
})().catch(async e => { console.error(e); try { await global.__p.screenshot({ path: 'x-err.png' }); await global.__ctx.close(); } catch (x) {} process.exit(1); });
