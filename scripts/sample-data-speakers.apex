// Sample speaker and instructor profiles (fictional people, marked [sample]). Safe to run again.
// Fills in the conference speakers from sample-data.apex and adds instructors to upcoming classes.
Map<String, Map<String, String>> profiles = new Map<String, Map<String, String>>{
    'Dr. A. Patel' => new Map<String, String>{ 'name' => 'Dr. Anita Patel', 'cred' => 'MD, FACC', 'title' => 'Medical Director, Heart Failure Program', 'org' => 'Sample Heart and Vascular Institute', 'spec' => 'Advanced heart failure and transplant cardiology',
        'bio' => 'Dr. Patel leads a multidisciplinary heart failure clinic and teaches guideline-directed therapy to residents and nurses. [sample profile]',
        'quals' => 'Board certified, cardiovascular disease\nBoard certified, advanced heart failure and transplant cardiology\nFellow, American College of Cardiology (FACC)\nMD, fellowship in cardiology', 'disc' => 'Advisory board: sample device company (ended 2025). All relevant financial relationships have been mitigated. [sample]' },
    'R. Chen, RN' => new Map<String, String>{ 'name' => 'Rachel Chen', 'cred' => 'MSN, RN, CCRN', 'title' => 'Clinical Nurse Educator, Cardiac ICU', 'org' => 'Sample Medical Center', 'spec' => 'Critical care nursing',
        'bio' => 'Rachel has 14 years in cardiac critical care and runs the unit\'s new-graduate residency. [sample profile]',
        'quals' => 'CCRN, critical care registered nurse\nMaster of Science in Nursing, education track\nACLS and PALS instructor', 'disc' => 'None' },
    'Dr. M. Lopez' => new Map<String, String>{ 'name' => 'Dr. Miguel Lopez', 'cred' => 'MD, FSCAI', 'title' => 'Interventional Cardiologist', 'org' => 'Sample Heart and Vascular Institute', 'spec' => 'Structural heart disease',
        'bio' => 'Dr. Lopez performs transcatheter valve procedures and reviews complex cases with the heart team weekly. [sample profile]',
        'quals' => 'Board certified, interventional cardiology\nFellow, Society for Cardiovascular Angiography and Interventions\nStructural heart fellowship', 'disc' => 'Proctor for a sample valve manufacturer. Mitigated by independent content review. [sample]' },
    'J. Okafor' => new Map<String, String>{ 'name' => 'Jordan Okafor', 'cred' => 'MS, RD, LD', 'title' => 'Cardiac Rehabilitation Dietitian', 'org' => 'Sample Medical Center', 'spec' => 'Cardiac nutrition and rehabilitation',
        'bio' => 'Jordan teaches heart-healthy cooking and builds nutrition plans for cardiac rehab patients. [sample profile]',
        'quals' => 'Registered Dietitian (RD)\nLicensed Dietitian, Texas (LD)\nMS, Clinical Nutrition\nCertified Diabetes Care and Education Specialist', 'disc' => 'None' },
    'Dr. N. Rao' => new Map<String, String>{ 'name' => 'Dr. Neha Rao', 'cred' => 'MD, MPH', 'title' => 'Chief Medical Information Officer', 'org' => 'Sample Health System', 'spec' => 'Clinical informatics',
        'bio' => 'Dr. Rao leads clinical AI governance and has deployed decision support tools across 12 hospitals. [sample profile]',
        'quals' => 'Board certified, internal medicine\nBoard certified, clinical informatics\nMPH, health policy', 'disc' => 'None' },
    'K. Alvarez, RN' => new Map<String, String>{ 'name' => 'Karen Alvarez', 'cred' => 'BSN, RN-BC', 'title' => 'Nursing Informatics Specialist', 'org' => 'Sample Health System', 'spec' => 'Nursing informatics and documentation',
        'bio' => 'Karen helps nursing teams adopt ambient documentation and writes the system\'s prompt-writing guidance. [sample profile]',
        'quals' => 'Board certified in nursing informatics (RN-BC)\nBachelor of Science in Nursing\nEpic clinical documentation certification', 'disc' => 'None' },
    'Dr. S. Kim' => new Map<String, String>{ 'name' => 'Dr. Sarah Kim', 'cred' => 'MD', 'title' => 'Radiologist and AI Lead', 'org' => 'Sample Imaging Associates', 'spec' => 'Diagnostic radiology',
        'bio' => 'Dr. Kim evaluates imaging AI tools before clinical use and publishes on real-world accuracy. [sample profile]',
        'quals' => 'Board certified, diagnostic radiology\nFellowship, thoracic imaging', 'disc' => 'Research grant from a sample imaging AI company, paid to the institution. Mitigated by peer review of content. [sample]' },
    'T. Brooks' => new Map<String, String>{ 'name' => 'Taylor Brooks', 'cred' => 'MS', 'title' => 'Lead Data Scientist', 'org' => 'Sample Health System', 'spec' => 'Predictive analytics',
        'bio' => 'Taylor builds and monitors the no-show and readmission models used by care coordinators. [sample profile]',
        'quals' => 'MS, Biostatistics\n8 years in healthcare analytics', 'disc' => 'None' },
    'Dr. L. Mensah' => new Map<String, String>{ 'name' => 'Dr. Lydia Mensah', 'cred' => 'MD, PhD', 'title' => 'Director, Clinical Ethics', 'org' => 'Sample Medical School', 'spec' => 'Bioethics',
        'bio' => 'Dr. Mensah chairs the ethics committee and teaches on bias and trust in clinical AI. [sample profile]',
        'quals' => 'Board certified, internal medicine\nPhD, Philosophy (bioethics)\nHealthcare Ethics Consultant-Certified (HEC-C)', 'disc' => 'None' }
};
List<Assemvo_Speaker__c> toUpdate = new List<Assemvo_Speaker__c>();
for (Assemvo_Speaker__c s : [SELECT Id, Name FROM Assemvo_Speaker__c WHERE Name IN :profiles.keySet()]) {
    Map<String, String> p = profiles.get(s.Name);
    toUpdate.add(new Assemvo_Speaker__c(Id = s.Id, Name = p.get('name'), Credentials__c = p.get('cred'), Title__c = p.get('title'),
        Organization__c = p.get('org'), Specialty__c = p.get('spec'), Bio__c = p.get('bio'), Qualifications__c = p.get('quals'), Disclosure__c = p.get('disc')));
}
update toUpdate;

// Class instructors
Map<String, Assemvo_Speaker__c> instructors = new Map<String, Assemvo_Speaker__c>{
    'Maria Gomez' => new Assemvo_Speaker__c(Name = 'Maria Gomez', Credentials__c = 'BSN, RN', Title__c = 'CPR and First Aid Instructor', Organization__c = 'Sample Health Learning Center',
        Specialty__c = 'Emergency nursing and resuscitation training', Bio__c = 'Maria has taught hands-on CPR to more than 3,000 community members, parents and school staff. [sample profile]',
        Qualifications__c = 'Basic Life Support (BLS) Instructor\nHeartsaver CPR AED and First Aid Instructor\nCertified Emergency Nurse (CEN)\n10 years in emergency nursing', Disclosure__c = 'None'),
    'Hannah Brooks' => new Assemvo_Speaker__c(Name = 'Hannah Brooks', Credentials__c = 'LCSW', Title__c = 'Caregiver Support Counselor', Organization__c = 'Sample Behavioral Health',
        Specialty__c = 'Caregiver stress and mindfulness', Bio__c = 'Hannah runs weekly caregiver support groups and teaches practical mindfulness for busy families. [sample profile]',
        Qualifications__c = 'Licensed Clinical Social Worker (LCSW)\nCertified Mindfulness-Based Stress Reduction teacher', Disclosure__c = 'None'),
    'Grace Liu' => new Assemvo_Speaker__c(Name = 'Grace Liu', Credentials__c = 'RN, IBCLC', Title__c = 'Childbirth and Lactation Educator', Organization__c = 'Sample Women\'s Center',
        Specialty__c = 'Childbirth education and lactation', Bio__c = 'Grace has supported new families for 12 years, in the birth center and in classes. [sample profile]',
        Qualifications__c = 'International Board Certified Lactation Consultant (IBCLC)\nRegistered Nurse, labor and delivery\nCertified Childbirth Educator', Disclosure__c = 'None'),
    'Dr. Omar Haddad' => new Assemvo_Speaker__c(Name = 'Dr. Omar Haddad', Credentials__c = 'MD, FAAP', Title__c = 'Pediatric Pulmonologist', Organization__c = 'Sample Children\'s Hospital',
        Specialty__c = 'Pediatric asthma', Bio__c = 'Dr. Haddad runs the pediatric asthma clinic and teaches families how to use action plans and inhalers. [sample profile]',
        Qualifications__c = 'Board certified, pediatrics\nBoard certified, pediatric pulmonology\nFellow, American Academy of Pediatrics (FAAP)', Disclosure__c = 'None')
};
Map<String, Id> existing = new Map<String, Id>();
for (Assemvo_Speaker__c s : [SELECT Id, Name FROM Assemvo_Speaker__c WHERE Name IN :instructors.keySet()]) {
    existing.put(s.Name, s.Id);
}
List<Assemvo_Speaker__c> upserts = new List<Assemvo_Speaker__c>();
for (String n : instructors.keySet()) {
    Assemvo_Speaker__c s = instructors.get(n);
    if (existing.containsKey(n)) {
        s.Id = existing.get(n);
    }
    upserts.add(s);
}
upsert upserts;
Map<String, Id> ids = new Map<String, Id>();
for (Assemvo_Speaker__c s : upserts) {
    ids.put(s.Name, s.Id);
}

Map<String, List<String>> classInstructors = new Map<String, List<String>>{
    'CPR and First Aid Hands-on Class' => new List<String>{ 'Maria Gomez' },
    'Hands-only CPR and AED Skills Class' => new List<String>{ 'Maria Gomez' },
    'CPR and AED for Family and Friends' => new List<String>{ 'Maria Gomez' },
    'Mindfulness for Caregivers' => new List<String>{ 'Hannah Brooks' },
    'Childbirth Preparation' => new List<String>{ 'Grace Liu' },
    'Breastfeeding Basics for New Families' => new List<String>{ 'Grace Liu' },
    'Pediatric Asthma Family Class' => new List<String>{ 'Dr. Omar Haddad' },
    'Heart Healthy Cooking Demo' => new List<String>{ 'Jordan Okafor' }
};
Map<String, Id> speakerByName = new Map<String, Id>(ids);
for (Assemvo_Speaker__c s : [SELECT Id, Name FROM Assemvo_Speaker__c WHERE Name = 'Jordan Okafor']) {
    speakerByName.put(s.Name, s.Id);
}
Integer added = 0;
for (Assemvo_Event__c e : [SELECT Id, Name, (SELECT Speaker__c FROM Event_Speakers__r) FROM Assemvo_Event__c WHERE Name IN :classInstructors.keySet()]) {
    Set<Id> have = new Set<Id>();
    for (Assemvo_Event_Speaker__c es : e.Event_Speakers__r) {
        have.add(es.Speaker__c);
    }
    for (String n : classInstructors.get(e.Name)) {
        Id sid = speakerByName.get(n);
        if (sid != null && !have.contains(sid)) {
            AssemvoSpeakers.link(e.Id, sid, null, 'Instructor');
            added++;
        }
    }
}

// Conference keynotes and hosts at the event level
Map<String, List<String>> confLeads = new Map<String, List<String>>{
    'Heart and Vascular Symposium 2027' => new List<String>{ 'Dr. Anita Patel', 'Keynote' },
    'AI in Clinical Practice Summit 2027' => new List<String>{ 'Dr. Neha Rao', 'Host' }
};
for (Assemvo_Event__c e : [SELECT Id, Name, (SELECT Speaker__c FROM Event_Speakers__r) FROM Assemvo_Event__c WHERE Name IN :confLeads.keySet()]) {
    List<Assemvo_Speaker__c> sp = [SELECT Id FROM Assemvo_Speaker__c WHERE Name = :confLeads.get(e.Name)[0] LIMIT 1];
    if (!sp.isEmpty() && e.Event_Speakers__r.isEmpty()) {
        AssemvoSpeakers.link(e.Id, sp[0].Id, null, confLeads.get(e.Name)[1]);
        added++;
    }
}
System.debug('Speakers updated: ' + toUpdate.size() + ', instructors: ' + upserts.size() + ', links added: ' + added);
