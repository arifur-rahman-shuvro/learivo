# Device and browser QA

What is automated, and what only a person with a real phone can check.

## Automated (every change, in CI)

- `pnpm smoke`: first screen on 9 device profiles (phones, small phone, landscape, tablet, two desktops). The profiles copy the screen size and touch; the `browsers` CI job runs smoke, `pnpm a11y` and `pnpm e2e` in real Firefox and real WebKit too (Linux builds, not an iPhone).
- `pnpm a11y`: accessibility rules at phone widths down to 320 px and with reduced motion.
- `pnpm e2e`: sign-in-free walk through the main screens, the PDF reader (highlight, pen, eraser) and the keyboard.
- `pnpm a11y` also presses Tab through every signed-in screen and fails on a keyboard trap in every browser.
- `pnpm pdfdata`: a production build under the real security policy draws a JPEG 2000 scan.
- `sync-check` (nightly, on demand): two devices on the staging project see each other's changes.

## Not covered: needs a real device

Safari on a real iPhone (touch, keyboard, home-screen install, notifications), Samsung Internet, a slow or old Android phone, TalkBack, installing the app to the home screen, and real notifications.

## Real Android phone checklist (about 15 minutes)

1. Open https://learivo.pages.dev in Chrome and sign in.
2. Menu (three dots) > Add to Home screen > Install. Open it from the icon: it should open full screen with no address bar.
3. Practise: start a 5-question session, answer all, finish. Check the result screen.
4. Turn on aeroplane mode. Open Practise again: it should still work. Answer one question, then turn aeroplane mode off and wait a few seconds: the sync dot should clear.
5. Study > PDF reader: import a small PDF, turn pages, select a line, highlight it, close and reopen. Then tap the pen icon: choose Highlight and an orange colour and select a line; choose Pen, write a word with your finger, tap Undo, write again, use Eraser on it, close and reopen the book to see the writing kept. If you have a stylus, turn Finger writes off and check the stylus writes while a finger scrolls.
6. Rotate the phone sideways on the Practise screen: nothing should be cut off.
7. Settings > Notifications: turn reminders on and allow when asked. Tell me if you get one at the set time.
8. TalkBack (Settings > Accessibility > TalkBack): swipe through Home and one question. Tell me anything that is read wrongly or skipped.
9. Write down anything that looks cut off, too small to tap, too slow, or confusing, with the screen name. A screenshot helps.

## Reporting

Send me the results in plain words. I will turn each problem into a fix and record the outcome in `docs/STATUS.md`.
