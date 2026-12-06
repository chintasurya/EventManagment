/**
 * Public QR code images for registrant emails, so emails carry a small image instead of a large
 * HTML table (Gmail clips emails over about 100 KB). It only draws two kinds of code:
 *   GET /services/apexrest/assemvo/qr?c=CHECKINCODE   the attendee's check-in link
 *   GET /services/apexrest/assemvo/qr?m=ADDRESS       a Google Maps link to the address
 */
@RestResource(urlMapping='/assemvo/qr/*')
global without sharing class AssemvoQrImage {
    @HttpGet
    global static void image() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        String text = textFor(req.params.get('c'), req.params.get('m'));
        if (text == null) {
            res.statusCode = 400;
            res.addHeader('Content-Type', 'text/plain');
            res.responseBody = Blob.valueOf('Unsupported QR request');
            return;
        }
        res.statusCode = 200;
        res.addHeader('Content-Type', 'image/png');
        res.addHeader('Cache-Control', 'public, max-age=86400');
        res.responseBody = AssemvoQrCode.toPng(AssemvoQrCode.encode(text), 6);
    }

    @TestVisible
    private static String textFor(String code, String address) {
        if (String.isNotBlank(code) && Pattern.matches('[A-Za-z0-9]{6,16}', code)) {
            return AssemvoConfig.checkInUrl(code);
        }
        if (String.isNotBlank(address) && address.length() <= 100) {
            return 'https://maps.google.com/?q=' + EncodingUtil.urlEncode(address.trim(), 'UTF-8');
        }
        return null;
    }

    /** Image URL for an email, or null when the site address is not configured. */
    public static String url(String param, String value) {
        String base = AssemvoConfig.publicApiBase();
        return base == null ? null : base + '/services/apexrest/assemvo/qr?' + param + '=' + EncodingUtil.urlEncode(value, 'UTF-8');
    }
}
