/** Releases seats held by unpaid registrations after the hold time. Schedule with scheduleEvery15Minutes(). */
public without sharing class AssemvoHoldReleaseJob implements Schedulable {
    public void execute(SchedulableContext sc) {
        AssemvoRegistrationService.expireHolds(null);
    }

    /** Schedules four hourly runs (every 15 minutes); skips any that already exist. */
    public static Integer scheduleEvery15Minutes() {
        Set<String> existing = new Set<String>();
        for (CronTrigger ct : [SELECT CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.Name LIKE 'Assemvo hold release%']) {
            existing.add(ct.CronJobDetail.Name);
        }
        Integer added = 0;
        for (Integer m : new List<Integer>{ 0, 15, 30, 45 }) {
            String name = 'Assemvo hold release ' + m;
            if (!existing.contains(name)) {
                System.schedule(name, '0 ' + m + ' * * * ?', new AssemvoHoldReleaseJob());
                added++;
            }
        }
        return added;
    }
}
