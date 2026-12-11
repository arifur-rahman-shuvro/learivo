# Play Store checklist

Nothing here is done yet unless marked.

## Owner actions

- [ ] Google Play developer account (one-time fee, identity check)
- [ ] App created in Play Console, name and default language
- [ ] Upload key created and secrets set (see RELEASE.md)
- [ ] Privacy policy page on a public web address (Claude can draft the text; it must describe real data use: email, study data, synced to Supabase)
- [ ] Data safety form: email and user content collected, encrypted in transit, can be deleted
- [ ] Account deletion: Play requires a way to delete the account and data, in the app and by web address. The web app has it, and the Android app now has it too (Home, account icon, Delete account), not yet tried on a real phone or staging. Play also wants a web address for deletion requests: add it to the privacy policy page.
- [ ] Content rating questionnaire
- [ ] Target audience and ads declaration (no ads)
- [ ] Closed testing: new personal accounts need a set number of testers for a set number of days before production. Check the current Play rule when you start.

## Assets (pictures needed from the owner or a designer)

| Asset             | Size                  | Where to put it                                                                               |
| ----------------- | --------------------- | --------------------------------------------------------------------------------------------- |
| App icon          | 512x512 PNG           | `mobile/store/icon-512.png` (owner's own artwork; original in `mobile/store/icon-source.png`) |
| Feature graphic   | 1024x500 PNG          | `mobile/store/feature-1024x500.png`                                                           |
| Phone screenshots | 2 to 8, 16:9 or 9:16  | `mobile/store/screenshots/`                                                                   |
| Short description | up to 80 characters   | text, Claude can draft                                                                        |
| Full description  | up to 4000 characters | text, Claude can draft                                                                        |

An image prompt for the icon can be written when the owner wants one.

## App side, still to do

- [x] Launcher icon (adaptive) set from the icon; splash not changed. Not yet seen on a phone
- [ ] Permissions explained in the listing (notifications, exact alarms, biometric)
- [ ] TalkBack pass (TEST_MATRIX 18)
- [ ] Release build run and installed once from the bundle
