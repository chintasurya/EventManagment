// Patient video: find the class on the public site, register, pay, thank-you page, confirmation email, manage booking.
const L = require('./lib');
const O = require('./org');
const fs = require('fs');
const ev = require('./event.json');
const SITE = 'https://orgfarm-0054ddc238-dev-ed.develop.my.site.com/events/';
const PATIENT = { first: 'Ana', last: 'Rivera', email: 'ana.rivera@example.com', phone: '(713) 555-0142' };

(async () => {
  const b = await L.launch();
  const ctx = await L.context(b, { videoDir: 'rec-patient' });
  const p = await ctx.newPage();
  global.__p = p; global.__ctx = ctx; const t0 = Date.now();
  await p.goto(SITE, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await p.locator('.feature').waitFor({ timeout: 120000 });
  await L.sleep(3000);
  fs.writeFileSync('trim-patient.txt', String((Date.now() - t0) / 1000));
  await L.titleCard(p, 'Patient journey: find a class and register', 'From the public website to the thank-you page, the confirmation email with QR codes, and managing the booking', 4200);

  // 1. Browse
  await L.caption(p, 'The public website: featured events rotate at the top, each with its topic artwork', 'Step 1');
  await L.moveTo(p, 900, 300);
  await L.sleep(5000);
  await L.caption(p, 'Patients can search, filter by type and format, sort, or browse by topic', 'Step 1');
  await L.scroll(p, 380, 1200);
  await L.sleep(1500);
  await L.hover(p, p.locator('.topics'), 1800);
  await L.type(p, p.getByPlaceholder(/Search, e.g. CPR/), 'CPR', { delay: 160 });
  await L.sleep(1500);
  await L.caption(p, 'Searching "CPR" shows the matching classes with dates, seats left and price', 'Step 1');
  await L.scroll(p, 300, 900);
  await L.sleep(2500);

  // 2. Event page
  const card = p.locator('article.card').filter({ hasText: ev.name });
  await L.caption(p, 'Open the new Hands-only CPR and AED Skills Class', 'Step 2');
  await L.hover(p, card, 1200);
  await L.click(p, card, { after: 2500 });
  await p.locator('.side').first().waitFor({ timeout: 60000 });
  await L.caption(p, 'Event page: date and time, countdown, add to calendar, directions and share', 'Step 2');
  await L.moveTo(p, 600, 380);
  await L.sleep(4000);
  await L.scroll(p, 420, 1300);
  await L.caption(p, 'Seats left, what the class covers, and the location with a Google Maps link', 'Step 2');
  await L.sleep(3500);

  await L.caption(p, 'Meet the instructor: name with credentials, title, specialty and role', 'Step 2');
  await L.hover(p, p.locator('.spks .spk').first(), 2500);
  await L.click(p, p.locator('.spk-more').first(), { after: 1200 });
  await L.caption(p, 'View profile shows her bio, qualifications and disclosure', 'Step 2');
  await L.scroll(p, 260, 1000);
  await L.sleep(3500);

  // 3. Register
  const side = p.locator('.side');
  await L.caption(p, 'Choose a ticket: free community seat, or $35 with the certification card', 'Step 3');
  await L.click(p, side.locator('.ticket, [data-id]').filter({ hasText: 'Certification card' }), { after: 900 });
  await L.caption(p, 'Enter contact details. No account or login needed', 'Step 3');
  await L.type(p, side.getByLabel('First name'), PATIENT.first, { delay: 90 });
  await L.type(p, side.getByLabel('Last name'), PATIENT.last, { delay: 90 });
  await L.type(p, side.getByLabel('Email'), PATIENT.email, { delay: 55 });
  await L.type(p, side.getByLabel('Phone'), PATIENT.phone, { delay: 55 });
  await L.click(p, side.locator('select'), { after: 300 });
  await side.locator('select').selectOption('Patient');
  await L.sleep(800);
  await L.caption(p, 'Continue to payment: the seat is held for 10 minutes while the patient pays', 'Step 3');
  await L.click(p, side.getByRole('button', { name: /Continue to payment/ }), { after: 1500 });

  // 4. Pay
  await p.getByRole('button', { name: /^Pay / }).waitFor({ timeout: 60000 });
  await L.caption(p, 'Secure payment page (test mode). In production this is the configured gateway\'s hosted page, such as Chase', 'Step 4');
  await L.sleep(3500);
  await L.click(p, p.getByRole('button', { name: /^Pay / }), { after: 1000 });

  // 5. Thank you
  await p.getByText(`Thank you, ${PATIENT.first}!`).waitFor({ timeout: 60000 });
  await L.caption(p, 'Booked: a thank-you page with the booking details', 'Step 5');
  await L.moveTo(p, 700, 300);
  await L.sleep(4000);
  await L.scroll(p, 450, 1300);
  await L.caption(p, 'Getting there with directions, and the check-in QR code to show at the door', 'Step 5');
  await L.sleep(4500);
  await L.scroll(p, 400, 1200);
  await L.caption(p, 'Patients can add it to their calendar, or change or cancel the booking themselves', 'Step 5');
  await L.sleep(3500);

  // 6. Confirmation email
  const manage = p.url().replace(/&new=1/, '');
  const reg = O.query(`SELECT Id, Name FROM Assemvo_Registration__c WHERE Event__c = '${ev.id}' AND Email__c = '${PATIENT.email}' ORDER BY CreatedDate DESC LIMIT 1`)[0];
  fs.writeFileSync('patient.json', JSON.stringify({ regId: reg.Id, name: reg.Name, manage }));
  const html = O.confirmationHtml(reg.Id, manage);
  await L.caption(p, 'The confirmation email arrives right away, sent from Salesforce', 'Step 6');
  await L.emailOverlay(p, { html, subject: `You are registered: ${ev.name} (${reg.Name})`, to: PATIENT.email });
  await L.sleep(2500);
  await L.caption(p, 'Booking details: date, time, venue, instructor, ticket and amount paid', 'Step 6');
  await L.scrollEmail(p, 260, 1500);
  await L.sleep(3500);
  await L.scrollEmail(p, 330, 1500);
  await L.caption(p, 'Get directions, plus two QR codes: scan for Google Maps, and the check-in pass for the door', 'Step 6');
  await L.sleep(5500);
  await L.scrollEmail(p, 300, 1500);
  await L.caption(p, 'A calendar invite (.ics) is attached, with links to manage the booking', 'Step 6');
  await L.sleep(3500);
  await L.closeOverlay(p);
  await L.caption(p, 'At the class, staff scan this QR code to check Ana in (see the staff video)');
  await L.sleep(4000);
  await ctx.close();
  await b.close();
})().catch(async e => { console.error(e); try { await global.__p.screenshot({ path: 'x-err.png' }); await global.__ctx.close(); } catch (x) {} process.exit(1); });
