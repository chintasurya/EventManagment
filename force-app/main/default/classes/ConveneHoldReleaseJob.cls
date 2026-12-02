/** Releases seats held by unpaid registrations after the hold time. Schedule with scheduleEvery15Minutes(). */
public without sharing class ConveneHoldReleaseJob implements Schedulable {
    public void execute(SchedulableContext sc) {
        ConveneRegistrationService.expireHolds(null);
    }

    public static void scheduleEvery15Minutes() {
        for (Integer m : new List<Integer>{ 0, 15, 30, 45 }) {
            System.schedule('Convene hold release ' + m, '0 ' + m + ' * * * ?', new ConveneHoldReleaseJob());
        }
    }
}
