"""Generates Assemvo custom objects, fields, tabs, the Lightning app and permission sets
as Salesforce DX source under force-app/main/default. Re-run after changing SPEC."""
import os
from xml.sax.saxutils import escape

ROOT = os.path.join(os.path.dirname(__file__), '..', 'force-app', 'main', 'default')
NS = 'http://soap.sforce.com/2006/04/metadata'

def pick(*vals):
    return {'type': 'Picklist', 'values': vals}

# object api name -> (label, plural, name field (label, type), fields, tab icon)
SPEC = {
    'Assemvo_Event__c': ('Event Program', 'Event Programs', ('Event Name', 'Text'), [
        ('Type__c', 'Type', pick('Conference', 'Class', 'Event')),
        ('Format__c', 'Format', pick('In Person', 'Online', 'Hybrid')),
        ('Status__c', 'Status', pick('Draft', 'Published', 'On Hold', 'Completed', 'Closed', 'Cancelled')),
        ('Start__c', 'Start', {'type': 'DateTime'}),
        ('End__c', 'End', {'type': 'DateTime'}),
        ('Venue__c', 'Venue', {'type': 'Text', 'length': 255}),
        ('Summary__c', 'Summary', {'type': 'TextArea'}),
        ('Description__c', 'Description', {'type': 'LongTextArea', 'length': 32000, 'lines': 6}),
        ('Image_URL__c', 'Image URL', {'type': 'Url'}),
        ('Theme__c', 'Theme', dict(pick('Automatic', 'CPR and First Aid', 'Heart Health', 'Cancer Care', 'Diabetes Care', 'Maternity and Family',
            'Mind and Wellbeing', 'AI in Healthcare', 'Nursing and Leadership', 'Child Health', 'Nutrition', 'Blood Donation', 'Conference', 'Class', 'Community'),
            help='Picks the artwork and colors on the site and in emails. Automatic chooses from the title and summary. Image URL, when set, replaces the artwork.')),
        ('Address__c', 'Street Address', {'type': 'Text', 'length': 255, 'help': 'Full street address for directions and the Google Maps QR code in emails. Blank uses Venue.'}),
        ('Capacity__c', 'Capacity', {'type': 'Number', 'precision': 9, 'scale': 0}),
        ('Seats_Taken__c', 'Seats Taken', {'type': 'Number', 'precision': 9, 'scale': 0, 'default': '0'}),
        ('Seats_Held__c', 'Seats Held', {'type': 'Number', 'precision': 9, 'scale': 0, 'default': '0'}),
        ('Seats_Available__c', 'Seats Available', {'type': 'Formula', 'formula': 'BLANKVALUE(Capacity__c, 0) - BLANKVALUE(Seats_Taken__c, 0) - BLANKVALUE(Seats_Held__c, 0)', 'returnType': 'Number'}),
        ('Registration_Opens__c', 'Registration Opens', {'type': 'DateTime'}),
        ('Registration_Closes__c', 'Registration Closes', {'type': 'DateTime'}),
        ('Online_Join_Link__c', 'Online Join Link', {'type': 'Url'}),
        ('Waitlist_Enabled__c', 'Waitlist Enabled', {'type': 'Checkbox', 'default': 'true'}),
        ('Business_Unit__c', 'Business Unit', {'type': 'Text', 'length': 80}),
        ('Payment_Gateway__c', 'Payment Gateway', {'type': 'Text', 'length': 80, 'help': 'Developer name of an Assemvo Payment Gateway setting. Blank uses the default gateway.'}),
        ('Cancellation_Reason__c', 'Cancellation Reason', {'type': 'TextArea'}),
        ('Meeting_Id__c', 'Meeting Id', {'type': 'Text', 'length': 255, 'help': 'Id of the online meeting created with the configured meeting provider.'}),
        ('No_Shows_Processed__c', 'No-Show Emails Sent', {'type': 'Checkbox', 'default': 'false', 'help': 'Set when follow-up emails have gone to registrants who did not attend.'}),
    ], 'Custom20: Calendar'),
    'Assemvo_Track__c': ('Track', 'Tracks', ('Track Name', 'Text'), [
        ('Event__c', 'Event Program', {'type': 'MasterDetail', 'ref': 'Assemvo_Event__c', 'rel': 'Tracks'}),
        ('Color__c', 'Color', {'type': 'Text', 'length': 7}),
    ], None),
    'Assemvo_Speaker__c': ('Speaker', 'Speakers', ('Speaker Name', 'Text'), [
        ('Credentials__c', 'Credentials', {'type': 'Text', 'length': 80, 'help': 'Post-nominal letters shown after the name, e.g. MD, FACC or RN, BSN.'}),
        ('Title__c', 'Title', {'type': 'Text', 'length': 120}),
        ('Organization__c', 'Organization', {'type': 'Text', 'length': 120}),
        ('Specialty__c', 'Specialty', {'type': 'Text', 'length': 120, 'help': 'Clinical or subject specialty, e.g. Interventional cardiology.'}),
        ('Bio__c', 'Bio', {'type': 'LongTextArea', 'length': 5000, 'lines': 4}),
        ('Qualifications__c', 'Qualifications', {'type': 'LongTextArea', 'length': 2000, 'lines': 4, 'help': 'Board certifications, degrees, licenses and instructor certifications. One per line; shown as a list on the website.'}),
        ('Disclosure__c', 'Disclosure', {'type': 'LongTextArea', 'length': 2000, 'lines': 3, 'help': 'Relevant financial relationships, shown to attendees. Required for sessions that award CME credit. Write "None" when there are none.'}),
        ('Photo_URL__c', 'Photo URL', {'type': 'Url'}),
        ('Email__c', 'Email', {'type': 'Email', 'help': 'For staff only. Never shown on the website or in emails.'}),
    ], 'Custom15: People'),
    'Assemvo_Event_Speaker__c': ('Event Speaker', 'Event Speakers', ('Event Speaker Number', 'AutoNumber'), [
        ('Event__c', 'Event Program', {'type': 'MasterDetail', 'ref': 'Assemvo_Event__c', 'rel': 'Event_Speakers'}),
        ('Speaker__c', 'Speaker', {'type': 'Lookup', 'ref': 'Assemvo_Speaker__c', 'rel': 'Event_Speakers'}),
        ('Role__c', 'Role', pick('Speaker', 'Instructor', 'Keynote', 'Moderator', 'Panelist', 'Host')),
        ('Sort_Order__c', 'Sort Order', {'type': 'Number', 'precision': 4, 'scale': 0}),
    ], None),
    'Assemvo_Session__c': ('Session', 'Sessions', ('Session Title', 'Text'), [
        ('Event__c', 'Event Program', {'type': 'MasterDetail', 'ref': 'Assemvo_Event__c', 'rel': 'Sessions'}),
        ('Track__c', 'Track', {'type': 'Lookup', 'ref': 'Assemvo_Track__c', 'rel': 'Sessions'}),
        ('Room__c', 'Room', {'type': 'Text', 'length': 80}),
        ('Start__c', 'Start', {'type': 'DateTime'}),
        ('End__c', 'End', {'type': 'DateTime'}),
        ('Abstract__c', 'Abstract', {'type': 'LongTextArea', 'length': 5000, 'lines': 4}),
        ('Capacity__c', 'Capacity', {'type': 'Number', 'precision': 9, 'scale': 0}),
        ('Seats_Taken__c', 'Seats Taken', {'type': 'Number', 'precision': 9, 'scale': 0, 'default': '0'}),
        ('Seats_Held__c', 'Seats Held', {'type': 'Number', 'precision': 9, 'scale': 0, 'default': '0'}),
        ('Seats_Available__c', 'Seats Available', {'type': 'Formula', 'formula': 'BLANKVALUE(Capacity__c, 0) - BLANKVALUE(Seats_Taken__c, 0) - BLANKVALUE(Seats_Held__c, 0)', 'returnType': 'Number'}),
        ('CME_Credits__c', 'CME Credits', {'type': 'Number', 'precision': 4, 'scale': 2}),
        ('Online_Join_Link__c', 'Online Join Link', {'type': 'Url'}),
    ], 'Custom33: Microphone'),
    'Assemvo_Session_Speaker__c': ('Session Speaker', 'Session Speakers', ('Session Speaker Number', 'AutoNumber'), [
        ('Session__c', 'Session', {'type': 'MasterDetail', 'ref': 'Assemvo_Session__c', 'rel': 'Session_Speakers'}),
        ('Speaker__c', 'Speaker', {'type': 'Lookup', 'ref': 'Assemvo_Speaker__c', 'rel': 'Session_Speakers'}),
        ('Role__c', 'Role', pick('Speaker', 'Keynote', 'Moderator', 'Panelist', 'Instructor')),
    ], None),
    'Assemvo_Ticket_Type__c': ('Ticket Type', 'Ticket Types', ('Ticket Name', 'Text'), [
        ('Event__c', 'Event Program', {'type': 'MasterDetail', 'ref': 'Assemvo_Event__c', 'rel': 'Ticket_Types'}),
        ('Price__c', 'Price', {'type': 'Currency', 'precision': 10, 'scale': 2}),
        ('Audience__c', 'Audience', pick('Provider', 'Nurse and Allied Health', 'Caregiver', 'Patient', 'Community', 'Everyone')),
        ('Active__c', 'Active', {'type': 'Checkbox', 'default': 'true'}),
        ('Sort_Order__c', 'Sort Order', {'type': 'Number', 'precision': 4, 'scale': 0}),
    ], None),
    'Assemvo_Registration__c': ('Registration', 'Registrations', ('Registration Number', 'AutoNumber'), [
        ('Event__c', 'Event Program', {'type': 'Lookup', 'ref': 'Assemvo_Event__c', 'rel': 'Registrations'}),
        ('Ticket_Type__c', 'Ticket Type', {'type': 'Lookup', 'ref': 'Assemvo_Ticket_Type__c', 'rel': 'Registrations'}),
        ('Contact__c', 'Contact', {'type': 'Lookup', 'ref': 'Contact', 'rel': 'Assemvo_Registrations'}),
        ('First_Name__c', 'First Name', {'type': 'Text', 'length': 80}),
        ('Last_Name__c', 'Last Name', {'type': 'Text', 'length': 80}),
        ('Email__c', 'Email', {'type': 'Email'}),
        ('Phone__c', 'Phone', {'type': 'Phone'}),
        ('Attendee_Type__c', 'Attendee Type', pick('Patient', 'Caregiver', 'Provider', 'Community')),
        ('Status__c', 'Status', pick('Pending Payment', 'Confirmed', 'Cancelled', 'Expired')),
        ('Amount__c', 'Amount', {'type': 'Currency', 'precision': 10, 'scale': 2}),
        ('Unique_Key__c', 'Unique Key', {'type': 'Text', 'length': 255, 'unique': True, 'external': True}),
        ('Manage_Token_Hash__c', 'Manage Token Hash', {'type': 'Text', 'length': 64, 'external': True}),
        ('Hold_Expires__c', 'Hold Expires', {'type': 'DateTime'}),
        ('Confirmed_At__c', 'Confirmed At', {'type': 'DateTime'}),
        ('Cancelled_At__c', 'Cancelled At', {'type': 'DateTime'}),
        ('Session_Count__c', 'Sessions', {'type': 'Summary', 'op': 'count', 'child': 'Assemvo_Session_Registration__c.Registration__c'}),
        ('Check_In_Code__c', 'Check-In Code', {'type': 'Text', 'length': 20, 'unique': True, 'external': True}),
        ('Attended__c', 'Attended', {'type': 'Checkbox', 'default': 'false'}),
        ('Attended_At__c', 'Attended At', {'type': 'DateTime'}),
        ('No_Show_Email_Sent__c', 'No-Show Email Sent', {'type': 'Checkbox', 'default': 'false'}),
    ], 'Custom18: Form'),
    'Assemvo_Session_Registration__c': ('Session Registration', 'Session Registrations', ('Session Registration Number', 'AutoNumber'), [
        ('Registration__c', 'Registration', {'type': 'MasterDetail', 'ref': 'Assemvo_Registration__c', 'rel': 'Session_Registrations'}),
        ('Session__c', 'Session', {'type': 'Lookup', 'ref': 'Assemvo_Session__c', 'rel': 'Session_Registrations'}),
        ('Status__c', 'Status', pick('Held', 'Confirmed', 'Cancelled')),
        ('Unique_Key__c', 'Unique Key', {'type': 'Text', 'length': 255, 'unique': True, 'external': True}),
    ], None),
    'Assemvo_Waitlist_Entry__c': ('Waitlist Entry', 'Waitlist Entries', ('Waitlist Number', 'AutoNumber'), [
        ('Event__c', 'Event Program', {'type': 'Lookup', 'ref': 'Assemvo_Event__c', 'rel': 'Waitlist_Entries'}),
        ('Session__c', 'Session', {'type': 'Lookup', 'ref': 'Assemvo_Session__c', 'rel': 'Waitlist_Entries'}),
        ('First_Name__c', 'First Name', {'type': 'Text', 'length': 80}),
        ('Last_Name__c', 'Last Name', {'type': 'Text', 'length': 80}),
        ('Email__c', 'Email', {'type': 'Email'}),
        ('Preferences__c', 'Preferences', {'type': 'TextArea'}),
        ('Status__c', 'Status', pick('Waiting', 'Invited', 'Converted', 'Expired', 'Transferred')),
        ('Invited_At__c', 'Invited At', {'type': 'DateTime'}),
        ('Unique_Key__c', 'Unique Key', {'type': 'Text', 'length': 255, 'unique': True, 'external': True}),
    ], 'Custom62: Hourglass'),
    'Assemvo_Payment__c': ('Payment', 'Payments', ('Payment Number', 'AutoNumber'), [
        ('Registration__c', 'Registration', {'type': 'MasterDetail', 'ref': 'Assemvo_Registration__c', 'rel': 'Payments'}),
        ('Gateway__c', 'Gateway', {'type': 'Text', 'length': 80}),
        ('Gateway_Reference__c', 'Gateway Reference', {'type': 'Text', 'length': 120, 'unique': True, 'external': True}),
        ('Idempotency_Key__c', 'Idempotency Key', {'type': 'Text', 'length': 120, 'unique': True, 'external': True}),
        ('Amount__c', 'Amount', {'type': 'Currency', 'precision': 10, 'scale': 2}),
        ('Refunded_Amount__c', 'Refunded Amount', {'type': 'Currency', 'precision': 10, 'scale': 2, 'default': '0'}),
        ('Status__c', 'Status', pick('Initiated', 'Succeeded', 'Failed', 'Refunded', 'Partially Refunded')),
        ('Last4__c', 'Card Last 4', {'type': 'Text', 'length': 4}),
        ('Token__c', 'Gateway Token', {'type': 'Text', 'length': 120}),
    ], 'Custom41: Building'),
    'Assemvo_Meeting_Config__c': ('Meeting Provider Setting', 'Meeting Provider Settings', ('Setting Name', 'Text'), [
        ('Provider__c', 'Provider', pick('Manual link', 'Zoom', 'Microsoft Teams', 'Google Meet')),
        ('Active__c', 'Active', {'type': 'Checkbox', 'default': 'false'}),
        ('Account_Id__c', 'Account Id (Zoom)', {'type': 'Text', 'length': 255}),
        ('Tenant_Id__c', 'Tenant Id (Microsoft)', {'type': 'Text', 'length': 255}),
        ('Client_Id__c', 'Client Id', {'type': 'Text', 'length': 255}),
        ('Client_Secret__c', 'Client Secret', {'type': 'EncryptedText', 'length': 175}),
        ('Organizer__c', 'Organizer user (email or id)', {'type': 'Text', 'length': 255}),
        ('Service_Account_Email__c', 'Service Account Email (Google)', {'type': 'Text', 'length': 255}),
        ('Private_Key__c', 'Private Key (Google)', {'type': 'LongTextArea', 'length': 5000, 'lines': 3}),
        ('Last_Test_Result__c', 'Last Test Result', {'type': 'Text', 'length': 255}),
        ('Last_Tested__c', 'Last Tested', {'type': 'DateTime'}),
    ], None),
    'Assemvo_Integration_Config__c': ('Integration Setting', 'Integration Settings', ('Setting Name', 'Text'), [
        ('Kind__c', 'Kind', pick('Payment', 'AI')),
        ('Provider__c', 'Provider', pick('Stripe', 'Anthropic Claude')),
        ('Active__c', 'Active', {'type': 'Checkbox', 'default': 'false'}),
        ('Secret_Key__c', 'Secret Key', {'type': 'EncryptedText', 'length': 175}),
        ('Webhook_Secret__c', 'Webhook Signing Secret', {'type': 'EncryptedText', 'length': 175}),
        ('Public_Key__c', 'Publishable Key', {'type': 'Text', 'length': 255}),
        ('Currency__c', 'Currency', {'type': 'Text', 'length': 3}),
        ('Model__c', 'Model', {'type': 'Text', 'length': 80}),
        ('Last_Test_Result__c', 'Last Test Result', {'type': 'Text', 'length': 255}),
        ('Last_Tested__c', 'Last Tested', {'type': 'DateTime'}),
    ], None),
    'Assemvo_Refund__c': ('Refund', 'Refunds', ('Refund Number', 'AutoNumber'), [
        ('Payment__c', 'Payment', {'type': 'MasterDetail', 'ref': 'Assemvo_Payment__c', 'rel': 'Refunds'}),
        ('Amount__c', 'Amount', {'type': 'Currency', 'precision': 10, 'scale': 2}),
        ('Reason__c', 'Reason', {'type': 'Text', 'length': 255}),
        ('Status__c', 'Status', pick('Succeeded', 'Failed')),
        ('Gateway_Reference__c', 'Gateway Reference', {'type': 'Text', 'length': 120}),
    ], None),
}

# "All" list view columns per object (objects deployed from source get no list views otherwise)
LIST_VIEWS = {
    'Assemvo_Event__c': ['NAME', 'Type__c', 'Format__c', 'Status__c', 'Start__c', 'Venue__c', 'Capacity__c', 'Seats_Taken__c', 'Seats_Available__c'],
    'Assemvo_Session__c': ['NAME', 'Event__c', 'Track__c', 'Start__c', 'Room__c', 'Capacity__c', 'Seats_Taken__c', 'Seats_Available__c'],
    'Assemvo_Speaker__c': ['NAME', 'Credentials__c', 'Title__c', 'Organization__c', 'Specialty__c'],
    'Assemvo_Registration__c': ['NAME', 'Event__c', 'First_Name__c', 'Last_Name__c', 'Email__c', 'Ticket_Type__c', 'Status__c', 'Attended__c', 'Amount__c', 'CREATED_DATE'],
    'Assemvo_Waitlist_Entry__c': ['NAME', 'Event__c', 'Session__c', 'First_Name__c', 'Last_Name__c', 'Email__c', 'Status__c', 'Invited_At__c', 'CREATED_DATE'],
    'Assemvo_Payment__c': ['NAME', 'Registration__c', 'Gateway__c', 'Amount__c', 'Status__c', 'Last4__c', 'Refunded_Amount__c', 'CREATED_DATE'],
    'Assemvo_Ticket_Type__c': ['NAME', 'Event__c', 'Price__c', 'Audience__c', 'Active__c'],
    'Assemvo_Track__c': ['NAME', 'Event__c', 'Color__c'],
    'Assemvo_Refund__c': ['NAME', 'Payment__c', 'Amount__c', 'Status__c', 'Reason__c'],
}

# Holds meeting provider keys: private to its owner and admins.
PRIVATE_OBJECTS = {'Assemvo_Meeting_Config__c', 'Assemvo_Integration_Config__c'}

TAB_OBJECTS = ['Assemvo_Event__c', 'Assemvo_Session__c', 'Assemvo_Speaker__c', 'Assemvo_Registration__c', 'Assemvo_Waitlist_Entry__c', 'Assemvo_Payment__c']

def w(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, 'w').write('<?xml version="1.0" encoding="UTF-8"?>\n' + text)

def field_xml(api, label, f):
    t = f['type']
    x = [f'<CustomField xmlns="{NS}">', f'    <fullName>{api}</fullName>', f'    <label>{escape(label)}</label>']
    if f.get('help'):
        x.append(f'    <inlineHelpText>{escape(f["help"])}</inlineHelpText>')
    if t == 'Picklist':
        x.append('    <type>Picklist</type>')
        x.append('    <valueSet><restricted>true</restricted><valueSetDefinition><sorted>false</sorted>')
        for i, v in enumerate(f['values']):
            x.append(f'        <value><fullName>{escape(v)}</fullName><default>{"true" if i == 0 else "false"}</default><label>{escape(v)}</label></value>')
        x.append('    </valueSetDefinition></valueSet>')
    elif t == 'Formula':
        x += [f'    <formula>{escape(f["formula"])}</formula>', '    <formulaTreatBlanksAs>BlankAsZero</formulaTreatBlanksAs>',
              '    <precision>18</precision>', '    <scale>0</scale>', f'    <type>{f["returnType"]}</type>']
    elif t == 'Summary':
        x += [f'    <summaryForeignKey>{f["child"]}</summaryForeignKey>', f'    <summaryOperation>{f["op"]}</summaryOperation>', '    <type>Summary</type>']
    elif t in ('MasterDetail', 'Lookup'):
        x += [f'    <referenceTo>{f["ref"]}</referenceTo>', f'    <relationshipLabel>{escape(f["rel"].replace("_", " "))}</relationshipLabel>',
              f'    <relationshipName>{f["rel"]}</relationshipName>', f'    <type>{t}</type>']
        if t == 'MasterDetail':
            x += ['    <relationshipOrder>0</relationshipOrder>', '    <reparentableMasterDetail>false</reparentableMasterDetail>', '    <writeRequiresMasterRead>false</writeRequiresMasterRead>']
        else:
            x.append('    <deleteConstraint>SetNull</deleteConstraint>')
    else:
        x.append(f'    <type>{t}</type>')
        if t in ('Text',):
            x.append(f'    <length>{f["length"]}</length>')
        if t == 'EncryptedText':
            x += [f'    <length>{f["length"]}</length>', '    <maskChar>asterisk</maskChar>', '    <maskType>all</maskType>']
        if t in ('LongTextArea',):
            x += [f'    <length>{f["length"]}</length>', f'    <visibleLines>{f["lines"]}</visibleLines>']
        if t in ('Number', 'Currency'):
            x += [f'    <precision>{f["precision"]}</precision>', f'    <scale>{f["scale"]}</scale>']
        if t == 'Checkbox':
            x.append(f'    <defaultValue>{f.get("default", "false")}</defaultValue>')
        elif 'default' in f:
            x.append(f'    <defaultValue>{f["default"]}</defaultValue>')
        if f.get('unique'):
            x += ['    <unique>true</unique>', '    <caseSensitive>false</caseSensitive>']
        if f.get('external'):
            x.append('    <externalId>true</externalId>')
    x.append('</CustomField>')
    return '\n'.join(x) + '\n'

def is_required(f):
    return f['type'] in ('MasterDetail',)

def main():
    fields_for_perms = []
    for obj, (label, plural, (nlabel, ntype), fields, icon) in SPEC.items():
        base = os.path.join(ROOT, 'objects', obj)
        name_field = f'<nameField><label>{nlabel}</label><type>{ntype}</type>' + ('<displayFormat>{0}</displayFormat>'.replace('{0}', {'Assemvo_Session_Speaker__c': 'SS-{0000}', 'Assemvo_Event_Speaker__c': 'ES-{0000}', 'Assemvo_Registration__c': 'REG-{00000}', 'Assemvo_Session_Registration__c': 'SR-{000000}', 'Assemvo_Waitlist_Entry__c': 'WL-{00000}', 'Assemvo_Payment__c': 'PAY-{00000}', 'Assemvo_Refund__c': 'RF-{00000}'}.get(obj, '{0}')) if ntype == 'AutoNumber' else '') + '</nameField>'
        if ntype == 'AutoNumber':
            name_field = name_field.replace('</displayFormat>', '</displayFormat><startingNumber>1</startingNumber>')
        has_md = any(f['type'] == 'MasterDetail' for _, _, f in fields)
        w(os.path.join(base, f'{obj}.object-meta.xml'), f'''<CustomObject xmlns="{NS}">
    <deploymentStatus>Deployed</deploymentStatus>
    <enableActivities>{'false' if has_md else 'true'}</enableActivities>
    <enableHistory>true</enableHistory>
    <enableReports>true</enableReports>
    <enableSearch>true</enableSearch>
    <label>{escape(label)}</label>
    <pluralLabel>{escape(plural)}</pluralLabel>
    {name_field}
    <sharingModel>{'ControlledByParent' if has_md else ('Private' if obj in PRIVATE_OBJECTS else 'ReadWrite')}</sharingModel>
    <externalSharingModel>{'ControlledByParent' if has_md else 'Private'}</externalSharingModel>
</CustomObject>
''')
        for api, flabel, f in fields:
            w(os.path.join(base, 'fields', f'{api}.field-meta.xml'), field_xml(api, flabel, f))
            if not is_required(f):
                fields_for_perms.append((obj, api, f['type'] in ('Formula', 'Summary')))
        if icon:
            w(os.path.join(ROOT, 'tabs', f'{obj}.tab-meta.xml'), f'''<CustomTab xmlns="{NS}">
    <customObject>true</customObject>
    <motif>{icon}</motif>
</CustomTab>
''')

    for obj, cols in LIST_VIEWS.items():
        colxml = ''.join(f'\n    <columns>{c}</columns>' for c in cols)
        w(os.path.join(ROOT, 'objects', obj, 'listViews', 'All.listView-meta.xml'), f'''<ListView xmlns="{NS}">
    <fullName>All</fullName>{colxml}
    <filterScope>Everything</filterScope>
    <label>All</label>
</ListView>
''')

    # Lightning app
    # The Event 360 page is the staff workspace; object tabs stay available but are not in the app's navigation.
    tabs = ''.join(f'\n    <tabs>{t}</tabs>' for t in ['Assemvo_360', 'standard-report', 'standard-Dashboard'])
    w(os.path.join(ROOT, 'applications', 'Assemvo.app-meta.xml'), f'''<CustomApplication xmlns="{NS}">
    <brand>
        <headerColor>#3B2A6B</headerColor>
        <shouldOverrideOrgTheme>false</shouldOverrideOrgTheme>
    </brand>
    <description>Assemvo: event, class and conference management.</description>
    <formFactors>Small</formFactors>
    <formFactors>Large</formFactors>
    <isNavAutoTempTabsDisabled>false</isNavAutoTempTabsDisabled>
    <isNavPersonalizationDisabled>false</isNavPersonalizationDisabled>
    <label>Assemvo</label>
    <navType>Standard</navType>{tabs}
    <uiType>Lightning</uiType>
</CustomApplication>
''')

    # Admin permission set
    objs = ''.join(f'''
    <objectPermissions>
        <allowCreate>true</allowCreate><allowDelete>true</allowDelete><allowEdit>true</allowEdit><allowRead>true</allowRead>
        <modifyAllRecords>true</modifyAllRecords><object>{o}</object><viewAllRecords>true</viewAllRecords>
    </objectPermissions>''' for o in SPEC)
    flds = ''.join(f'''
    <fieldPermissions><editable>{'false' if ro else 'true'}</editable><field>{o}.{f}</field><readable>true</readable></fieldPermissions>''' for o, f, ro in fields_for_perms)
    tabset = ''.join(f'\n    <tabSettings><tab>{t}</tab><visibility>Visible</visibility></tabSettings>' for t in ['Assemvo_360'] + TAB_OBJECTS)
    classes = ''.join(f'\n    <classAccesses><apexClass>{c}</apexClass><enabled>true</enabled></classAccesses>' for c in ['AssemvoStaffController', 'AssemvoAiController'])
    w(os.path.join(ROOT, 'permissionsets', 'Assemvo_Admin.permissionset-meta.xml'), f'''<PermissionSet xmlns="{NS}">
    <applicationVisibilities><application>Assemvo</application><visible>true</visible></applicationVisibilities>{classes}
    <description>Full access to Assemvo for organizers and admins.</description>
    <hasActivationRequired>false</hasActivationRequired>
    <label>Assemvo Admin</label>{objs}{flds}{tabset}
</PermissionSet>
''')

if __name__ == '__main__':
    main()
