// Patient video: find the class on the public site, register, pay, thank-you page, confirmation email, manage booking.
const L = require('./lib');
const O = require('./org');
const fs = require('fs');
const ev = require('./event.json');
const SITE = 'https://orgfarm-0054ddc238-dev-ed.develop.my.site.com/events/';
const PATIENT = { first: 'Ana', last: 'Rivera', email: 'ana.rivera@example.com', phone: '(713) 555-0142' };

(async () => {
  const b = await L.launch();
  const ctx = await L.context(b);
  const p = await ctx.newPage();
  global.__p = p; global.__ctx = ctx; const t0 = await L.start(p, 'rec-patient');
  await p.goto(SITE, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.locator('.feature').waitFor({ timeout: 120000 });
  await L.sleep(3000);
  await L.titleCard(p, 'A patient registers', 'From the public website to the confirmation email with QR codes', 3600,
    'Patients find classes on the public website. No account needed.');

  // 1. Browse
  await L.caption(p, 'The website features upcoming events at the top, each with its own artwork.');
  await L.moveTo(p, 900, 300);
  await L.sleep(5000);
  await L.caption(p, 'Patients can search, filter by type and format, or browse by topic.');
  await L.scroll(p, 380, 1200);
  await L.sleep(1500);
  await L.hover(p, p.locator('.topics'), 1800);
  await L.type(p, p.getByPlaceholder(/Search, e.g. CPR/), 'CPR', { delay: 160 });
  await L.sleep(1500);
  await L.caption(p, 'Searching for CPR shows matching classes, with dates, seats left and price.');
  await L.scroll(p, 300, 900);
  await L.zoom(p, p.locator('article.card').filter({ hasText: ev.name }), { hold: 2200, max: 1.8 });

  // 2. Event page
  const card = p.locator('article.card').filter({ hasText: ev.name });
  await L.caption(p, 'Ana opens the new CPR class.');
  await L.hover(p, card, 1200);
  await L.click(p, card, { after: 2500 });
  await p.locator('.side').first().waitFor({ timeout: 60000 });
  await L.caption(p, 'The event page has the date and time, a countdown, and calendar, directions and share buttons.');
  await L.moveTo(p, 600, 380);
  await L.sleep(4000);
  await L.scroll(p, 420, 1300);
  await L.caption(p, 'Below that: seats left, what the class covers, and the location with a map link.');
  await L.sleep(3500);

  await L.caption(p, 'She can meet the instructor, with her credentials, title and specialty.');
  await L.hover(p, p.locator('.spks .spk').first(), 600);
  await L.zoom(p, p.locator('.spks .spk').first(), { hold: 2000 });
  await L.click(p, p.locator('.spk-more').first(), { after: 1200 });
  await L.caption(p, 'View profile shows her bio, qualifications and disclosure.');
  await L.scroll(p, 260, 1000);
  await L.zoom(p, p.locator('.spk-profile').first(), { hold: 2200 });

  // 3. Register
  const side = p.locator('.side');
  await L.caption(p, 'Ana picks the $35 ticket, which includes the certification card.');
  await L.click(p, side.locator('.ticket, [data-id]').filter({ hasText: 'Certification card' }), { after: 900 });
  await L.caption(p, 'She enters her details. No account or password needed.');
  await L.type(p, side.getByLabel('First name'), PATIENT.first, { delay: 90 });
  await L.type(p, side.getByLabel('Last name'), PATIENT.last, { delay: 90 });
  await L.type(p, side.getByLabel('Email'), PATIENT.email, { delay: 55 });
  await L.type(p, side.getByLabel('Phone'), PATIENT.phone, { delay: 55 });
  await L.click(p, side.locator('select'), { after: 300 });
  await side.locator('select').selectOption('Patient');
  await L.sleep(800);
  await L.caption(p, 'Her seat is held for 10 minutes while she pays.');
  await L.click(p, side.getByRole('button', { name: /Continue to payment/ }), { after: 1500 });

  // 4. Pay
  await p.getByRole('button', { name: /^Pay / }).waitFor({ timeout: 60000 });
  await L.caption(p, "This secure payment page is in test mode. In production, it's the hospital's own payment gateway.");
  await L.sleep(3500);
  await L.click(p, p.getByRole('button', { name: /^Pay / }), { after: 1000 });

  // 5. Thank you
  await p.getByText(`Thank you, ${PATIENT.first}!`).waitFor({ timeout: 60000 });
  await L.caption(p, "She's booked! The thank-you page confirms everything.");
  await L.moveTo(p, 700, 300);
  await L.sleep(4000);
  await L.scroll(p, 450, 1300);
  await L.caption(p, 'It shows how to get there, and the check-in QR code to show at the door.');
  await L.zoom(p, p.locator('.qrbox').first(), { hold: 2400, max: 1.7 });
  await L.scroll(p, 400, 1200);
  await L.caption(p, 'She can add it to her calendar, or change or cancel the booking herself.');
  await L.sleep(3500);

  // 6. Confirmation email
  const manage = p.url().replace(/&new=1/, '');
  const reg = O.query(`SELECT Id, Name FROM Assemvo_Registration__c WHERE Event__c = '${ev.id}' AND Email__c = '${PATIENT.email}' ORDER BY CreatedDate DESC LIMIT 1`)[0];
  fs.writeFileSync('patient.json', JSON.stringify({ regId: reg.Id, name: reg.Name, manage }));
  const html = O.confirmationHtml(reg.Id, manage);
  await L.caption(p, 'A confirmation email arrives right away, sent from Salesforce.');
  await L.emailOverlay(p, { html, subject: `You are registered: ${ev.name} (${reg.Name})`, to: PATIENT.email });
  await L.sleep(2500);
  await L.caption(p, 'It has the date, time, venue, instructor, ticket and amount paid.');
  await L.scrollEmail(p, 260, 1500);
  await L.sleep(3500);
  await L.scrollEmail(p, 330, 1500);
  await L.caption(p, 'Plus two QR codes: one opens Google Maps, and the other is her check-in pass.');
  await L.sleep(800);
  await L.zoom(p, p.frameLocator('#__mail iframe').getByText('Your check-in pass').first(), { hold: 2600, max: 1.6 });
  await L.scrollEmail(p, 300, 1500);
  await L.caption(p, 'A calendar invite is attached, with links to manage the booking.');
  await L.sleep(3500);
  await L.closeOverlay(p);
  await L.caption(p, 'On the day, staff scan that QR code to check Ana in.');
  await L.sleep(2500);
  await L.saveTimeline('patient');
  await ctx.close();
  await b.close();
})().catch(async e => { console.error(e); try { await global.__p.screenshot({ path: 'x-err.png' }); await global.__ctx.close(); } catch (x) {} process.exit(1); });
