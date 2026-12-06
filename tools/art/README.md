# Topic artwork

`force-app/main/default/staticresources/AssemvoArt.resource` is a zip of 1200x500 JPG banners:
`site/<theme>.jpg` (no text, for the public site) and `email/<theme>.jpg` (topic name and tagline
built in, for emails). Themes and keywords live in `AssemvoTheme.cls`.

Rebuild (from a scratch folder):

```bash
python3 gen_site.py && node render_site.js        # SVG -> out/*.jpg
python3 gen_email.py && node render_email.js      # SVG with text -> out/email/*.jpg
mkdir -p zip/site zip/email && cp out/*.jpg zip/site/ && cp out/email/*.jpg zip/email/
(cd zip && zip -qr ../AssemvoArt.zip site email)  # copy to staticresources/AssemvoArt.resource
```

The artwork is original (drawn from SVG shapes), so there are no image licences to track.
