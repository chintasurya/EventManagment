/** Staff action (Invite Waitlist button or Flow): email everyone on an event's waitlist that seats are available. */
public without sharing class ConveneInviteWaitlistAction {
    public class Request {
        @InvocableVariable(label='Event Program Id' required=true)
        public Id eventId;
    }

    public class Response {
        @InvocableVariable(label='People invited')
        public Integer invited;
    }

    @InvocableMethod(label='Invite Convene Waitlist' description='Emails everyone waiting for the event that seats are now available.')
    public static List<Response> invite(List<Request> requests) {
        List<Response> out = new List<Response>();
        for (Request r : requests) {
            Response res = new Response();
            res.invited = ConveneWaitlistService.inviteAll(r.eventId, null);
            out.add(res);
        }
        return out;
    }
}
