// Staff video, part B: event day check-in (QR scan, code, button), event ends, mark completed, no-show follow-ups, dashboard.
const L = require('./lib');
const O = require('./org');
const fs = require('fs');
const { execSync } = require('child_process');
const ev = require('./event.json');
const LIGHTNING = 'https://orgfarm-0054ddc238-dev-ed.develop.lightning.force.com';

const setTimes = (startMin, endMin) => O.apex(`update new Assemvo_Event__c(Id = '${ev.id}', Start__c = System.now().addMinutes(${startMin}), End__c = System.now().addMinutes(${endMin}));`);
const code = first => O.query(`SELECT Check_In_Code__c FROM Assemvo_Registration__c WHERE Event__c = '${ev.id}' AND First_Name__c = '${first}'`)[0].Check_In_Code__c;

(async () => {
  setTimes(-10, 110); // the class is under way
  const ana = code('Ana'), james = code('James');
  const front = JSON.parse(execSync('sf org open -o eventorg --url-only -p /lightning/n/Assemvo_360 --json', { cwd: '/home/user/eventmanagment' })).result.url;
  const b = await L.launch();
  const ctx = await L.context(b, { videoDir: 'rec-staffB' });
  const p = await ctx.newPage();
  global.__p = p; global.__ctx = ctx; const t0 = Date.now();
  await p.goto(front, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.getByRole('button', { name: 'New event' }).waitFor({ timeout: 120000 });
  await L.sleep(3000);
  fs.writeFileSync('trim-staffB.txt', String((Date.now() - t0) / 1000));
  await L.titleCard(p, 'Event day: check-in', 'Four people registered: Ana paid for the certification card on the website, three took free seats.<br><span style="font-size:17px;opacity:.75">Demo note: the class time is moved to right now so the recording can show event day</span>', 5200);

  const openEvent = async () => {
    await L.click(p, p.getByRole('button', { name: 'Events', exact: true }));
    await L.type(p, p.getByPlaceholder('Search events'), 'CPR and AED Skills', { delay: 60 });
    await L.sleep(1500);
    const show = p.locator('lightning-combobox').filter({ hasText: /Upcoming|In progress|Completed|All/ }).first();
    await L.click(p, show.locator('button'), { after: 500 });
    await L.click(p, show.getByRole('option', { name: 'All', exact: true }), { after: 1500 });
    await L.click(p, p.locator('[role="button"]').filter({ hasText: ev.name }));
    await p.getByRole('tab', { name: 'Attendees' }).waitFor({ timeout: 60000 });
    await L.sleep(1500);
  };

  // 7. Event day
  await L.caption(p, 'The class has started: it shows as In progress, with registrations and revenue', 'Step 8');
  await openEvent();
  await L.hover(p, p.getByText('Registered', { exact: true }).first(), 2200);
  await L.caption(p, 'Attendees tab: everyone registered, with ticket, amount and check-in status', 'Step 8');
  await L.click(p, p.getByRole('tab', { name: 'Attendees' }));
  await L.sleep(3000);

  // 8. QR scan
  await L.caption(p, 'Ana arrives and shows the QR code from her email or booking page', 'Step 9');
  const row = name => p.locator('.person').filter({ hasText: name });
  await L.click(p, row('Ana Rivera').locator('lightning-button-menu button'));
  await L.click(p, p.getByRole('menuitem', { name: 'Show check-in QR' }), { after: 1500 });
  const qr = p.locator('section[role="dialog"] svg.qr');
  await qr.waitFor({ timeout: 30000 });
  await L.sleep(1500);
  await L.caption(p, 'Staff scan it with a phone camera', 'Step 9');
  await L.scanEffect(p, qr, 3000);
  await L.caption(p, 'The QR link opens Event 360 and checks Ana in. No app to install', 'Step 9');
  await p.goto(`${LIGHTNING}/lightning/n/Assemvo_360?c__checkin=${ana}`, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.getByText(/Ana Rivera/).first().waitFor({ timeout: 120000 });
  await L.sleep(1500);
  await L.hover(p, p.getByText(/Ana Rivera/).first(), 4000);

  // 9. Code and button
  await L.caption(p, 'No phone handy? Type the code printed under the QR code', 'Step 10');
  await L.click(p, p.getByRole('tab', { name: 'Check-in' }));
  await L.type(p, p.getByPlaceholder(/Code, e.g./), james, { delay: 110 });
  await L.click(p, p.getByRole('button', { name: 'Check in', exact: true }), { after: 2500 });
  await L.hover(p, p.getByText(/James Carter/).first(), 3000);
  await L.caption(p, 'Or check people in from the attendee list with one click', 'Step 10');
  await L.click(p, p.getByRole('tab', { name: 'Attendees' }));
  await L.sleep(1500);
  await L.click(p, row('Michael Nguyen').getByRole('button', { name: 'Check in' }), { after: 2500 });
  await L.caption(p, 'Attended updates live: 3 of 4 checked in. Priya has not arrived', 'Step 10');
  await L.hover(p, p.getByText('Attended', { exact: true }).first(), 3500);

  // 10. The class ends
  await L.showCard(p, 'After the class', 'The class has ended. Event 360 knows who attended and who did not');
  setTimes(-130, -5);
  await L.sleep(2500);
  await p.reload({ waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.getByRole('button', { name: 'New event' }).waitFor({ timeout: 120000 });
  await L.sleep(1500);
  await L.hideCard(p);
  await openEvent();
  await L.caption(p, 'Once the end time passes, unchecked attendees are marked No-show', 'Step 11');
  await L.click(p, p.getByRole('tab', { name: 'Attendees' }));
  await L.sleep(1200);
  await L.hover(p, row('Priya Shah'), 3500);

  // 11. Close out
  const actions = p.locator('lightning-button-menu').filter({ hasText: 'Actions' }).locator('button');
  await L.click(p, actions);
  const complete = p.getByRole('menuitem', { name: 'Mark completed' });
  if (await complete.count()) {
    await L.caption(p, 'Mark the event completed (events also complete automatically when they end)', 'Step 12');
    await L.sleep(1200);
    await L.click(p, complete, { after: 3500 });
  } else {
    await p.keyboard.press('Escape');
  }
  await L.caption(p, 'Send a kind follow-up email to no-shows, with a link to book another date', 'Step 12');
  await L.click(p, actions);
  await L.click(p, p.getByRole('menuitem', { name: 'Send no-show follow-ups' }), { after: 3000 });
  await L.hover(p, row('Priya Shah'), 3000);
  await L.caption(p, 'The follow-up is recorded so nobody is emailed twice (the daily job also sends them)', 'Step 12');
  await L.sleep(3000);

  // 12. Dashboard
  await L.caption(p, 'The dashboard picks it up: completed events, attendance rate and no-shows', 'Step 13');
  await L.click(p, p.getByRole('button', { name: 'Dashboard', exact: true }), { after: 2500 });
  await L.hover(p, p.getByText('Attendance rate (completed)'), 2500);
  await L.scroll(p, 600, 1500);
  const bar = p.locator('.hrow').filter({ hasText: ev.name });
  if (await bar.count()) {
    await L.caption(p, 'Attendance at recent events: Hands-only CPR, 3 of 4 attended', 'Step 13');
    await L.hover(p, bar, 4000);
  } else {
    await L.sleep(3000);
  }
  await L.caption(p, null);
  await L.titleCard(p, 'One place for the whole event', 'Create, publish and invite in Salesforce. Patients book on the website. Staff check in with QR codes, close out and follow up', 4500);
  await ctx.close();
  await b.close();
})().catch(async e => { console.error(e); try { await global.__p.screenshot({ path: 'x-err.png' }); await global.__ctx.close(); } catch (x) {} process.exit(1); });
