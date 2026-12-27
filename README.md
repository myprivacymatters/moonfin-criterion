# moonfin-criterion

A small add-on for [Moonfin](https://github.com/Moonfin-Client/Moonfin-Core), and a daily build that keeps it current. Personal project, not connected with Moonfin or the Criterion Collection.

On the page of a movie in the Criterion Collection, it shows a logo to the right of the ratings. The film's cover appears beside the title on the Modern page style, and an administrator can press and hold it to send a cover from the phone. Other movies show their poster there. On a phone, a tap opens either one full size. On a phone, tapping the logo opens the film's page on criterion.com. The logo comes from the Criterion Badge plugin on your own Jellyfin server; there is none in this repository.

- `addon/apply.py` makes the changes to a fresh copy of Moonfin's source. It stops if Moonfin has changed one of the places it needs.
- `.github/workflows/build.yml` checks for a new Moonfin release every day, then builds, signs and publishes it under Releases. The app looks there for updates.
- `signing/key.p12.enc` is the signing key, encrypted with the `NEW_SIGNING_PASSPHRASE` secret (or `SIGNING_PASSPHRASE` where that one is not set). Keep a copy of that passphrase: without it, updates can't install over the old version.

Moonfin and this add-on are under the GNU General Public License (see `LICENSE`).
