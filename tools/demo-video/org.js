// Org helpers for the recordings: run anonymous Apex, read results, render email HTML.
const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const ROOT = '/home/user/eventmanagment';
const TMP = path.join(__dirname, 'tmp.apex');

function apex(code) {
  fs.writeFileSync(TMP, code);
  const out = execSync(`sf apex run -f ${TMP} -o eventorg --json`, { cwd: ROOT, maxBuffer: 64 * 1024 * 1024 }).toString();
  const j = JSON.parse(out).result;
  if (!j.compiled || !j.success) throw new Error('Apex failed: ' + (j.compileProblem || j.exceptionMessage) + '\n' + (j.exceptionStackTrace || ''));
  return j.logs;
}

/** Runs Apex that debugs 'OUT:' + EncodingUtil.base64Encode(Blob.valueOf(value)); returns the decoded value. */
function apexValue(code) {
  const logs = apex(code);
  const m = logs.match(/\|DEBUG\|OUT:([A-Za-z0-9+/=]+)/);
  if (!m) throw new Error('No OUT value in logs');
  return Buffer.from(m[1], 'base64').toString('utf8');
}

function query(soql) {
  const out = execSync(`sf data query -o eventorg --json -q "${soql.replace(/"/g, '\\"')}"`, { cwd: ROOT, maxBuffer: 16 * 1024 * 1024 }).toString();
  return JSON.parse(out).result.records;
}

const EVENT_Q = `SELECT Id, Name, Type__c, Format__c, Start__c, End__c, Venue__c, Address__c, Summary__c, Theme__c, Image_URL__c, Online_Join_Link__c,
  Capacity__c, Seats_Available__c, (SELECT Name FROM Sessions__r ORDER BY Start__c, Name), (SELECT Price__c FROM Ticket_Types__r WHERE Active__c = true)
  FROM Assemvo_Event__c`;

function invitationHtml(eventId, note) {
  return apexValue(`Assemvo_Event__c e = [${EVENT_Q} WHERE Id = '${eventId}'];
System.debug('OUT:' + EncodingUtil.base64Encode(Blob.valueOf(AssemvoNotificationService.invitationHtml(e, '${note.replace(/'/g, "\\'")}'))));`);
}

function confirmationHtml(regId, manageUrl) {
  return apexValue(`Assemvo_Registration__c r = [SELECT Id, Name, First_Name__c, Last_Name__c, Email__c, Amount__c, Status__c, Ticket_Type__r.Name, Check_In_Code__c,
  Event__c, Event__r.Name, Event__r.Start__c, Event__r.End__c, Event__r.Venue__c, Event__r.Online_Join_Link__c, Event__r.Format__c,
  Event__r.Type__c, Event__r.Summary__c, Event__r.Theme__c, Event__r.Address__c, Event__r.Image_URL__c,
  (SELECT Session__r.Name, Session__r.Start__c, Session__r.End__c, Session__r.Room__c, Session__r.Online_Join_Link__c
   FROM Session_Registrations__r WHERE Status__c = 'Confirmed' ORDER BY Session__r.Start__c)
  FROM Assemvo_Registration__c WHERE Id = '${regId}'];
System.debug('OUT:' + EncodingUtil.base64Encode(Blob.valueOf(AssemvoNotificationService.confirmationHtml(r, '${manageUrl}'))));`);
}

/** Replaces each <img src="https://..."> with a data URI, so the preview works under any page's CSP. */
function inlineImages(html) {
  const cache = {};
  return html.replace(/src="(https:[^"]+)"/g, (m, url) => {
    const u = url.replace(/&amp;/g, '&');
    if (!cache[u]) {
      const buf = execSync(`curl -sS --fail ${JSON.stringify(u)}`, { maxBuffer: 16 * 1024 * 1024 });
      const type = buf[0] === 0x89 ? 'image/png' : 'image/jpeg';
      cache[u] = `data:${type};base64,${buf.toString('base64')}`;
    }
    return `src="${cache[u]}"`;
  });
}

module.exports = { inlineImages, apex, apexValue, query, invitationHtml, confirmationHtml };
