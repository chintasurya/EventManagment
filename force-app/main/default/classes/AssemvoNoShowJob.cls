/** Daily job (7:00) that sends no-show follow-ups for events that have ended. */
public without sharing class AssemvoNoShowJob implements Schedulable {
    public static final String JOB_NAME = 'Assemvo no-show follow-up';

    public void execute(SchedulableContext sc) {
        AssemvoNoShowService.processEndedEvents();
    }

    public static Boolean scheduleDaily() {
        if (![SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :JOB_NAME].isEmpty()) {
            return false;
        }
        System.schedule(JOB_NAME, '0 0 7 * * ?', new AssemvoNoShowJob());
        return true;
    }
}
