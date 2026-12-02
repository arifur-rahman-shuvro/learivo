# Learivo: accessibility and production-readiness report

Date: 2026-12-02. Detail and evidence for every line live in `docs/READINESS.md`; this is the summary. "Passed" means a command or test was run and its result seen. Anything a person reported, without the assistant seeing it, is marked owner-reported.

## What was done, by phase

1. **Audit.** Readiness matrix written (`docs/READINESS.md`) with an honest status per item.
2. **Accessibility.** WCAG 2.2 automated checks at phone widths down to 320 px and with reduced motion; real fixes (small tap targets, button names, scroll areas reachable by keyboard).
3. **Offline sync conflicts.** Offline renames, colour changes, merges and deletes of subjects, tags and collections are checked against the account before they are sent. Nothing is overwritten and nothing vanishes silently; what was left alone is listed in plain words.
4. **Error handling.** Database requests time out after 30 seconds instead of loading forever; an old tab reloads once after a new release.
5. **Security audit.** Production database, edge function, app code and secrets reviewed read-only. One real fix: the unsaved question draft was shared by everyone on a device.
6. **Performance.** Lighthouse measured (lab); a 10,000-question bank guarded by a test.
7. **Device QA and release gates.** 9 device profiles in CI; a CI check that tables work on a database built without Supabase defaults; real-phone checklist; `main` protected.
8. **This report.**

Also done along the way: Sentry turned on, and the first real restore drill (weekly backup restored into the staging project, security check passed). The drill found a real bug (missing table grants for the focus and push tables on a rebuilt database), fixed by a migration and now guarded in CI.

## Passed with evidence

- 1,191 unit and component tests, end-to-end run, accessibility run, 9-device smoke run, type check, lint, format, bundle budget, security-header check, dependency audit, database security checks, grants check: all green in CI on the last merge, and the live site check passed after deploy.
- Production database: 0 tables without row security, 69 policies all tied to the signed-in person, no access for visitors.
- Backup restore into a fresh database, then a check that each student sees only their own rows.
- `main` branch protection read back from GitHub: `frontend` and `database` required, force pushes blocked.

## Owner-reported (not seen by the assistant)

- The 9-step real Android phone checklist (`docs/QA.md`): install, practise, offline and sync, PDF reader, rotation, reminders, TalkBack. No phone model, Android version or numbers were recorded.

## Not done, or only partly done

- **iPhone:** the checks now also run in real Firefox and WebKit (Safari's engine) in CI and pass, but not on a real iPhone: touch, the iOS keyboard, home-screen install and notifications are untested.
- **WCAG 2.2 AA compliance:** not claimed. Automated tools find only part of it; no full manual audit, no NVDA or VoiceOver run. Scanned PDFs without text stay inaccessible. Some games need touch or timing.
- **Sentry:** switched on, but a real event and an alert rule have not been confirmed in the Sentry dashboard (owner step). No source-map upload (needs a secret token).
- **Leaked-password protection:** off; needs a paid Supabase plan. Accepted risk (passwords need at least 8 characters).
- **Rate limiting on sign-in:** Supabase dashboard setting, not reviewed.
- **Recovery:** up to 7 days of data could be lost (weekly backup; changed to daily on 2026-12-02, so up to 1 day once the daily runs are confirmed) for anyone without their own backup file; recovery takes hours, not minutes. Rollback of a bad release is documented but never practised.
- **Performance:** lab numbers only (Lighthouse about 95 to 96 on a slow-phone profile; first screen about 2.1 s). No real-phone numbers, no load test, no Lighthouse gate in CI. Signed-in screens not measured.
- **Staging site:** a staging database exists (used by the restore drill) but there is no staging copy of the app. The staging database holds a copy of real student data from the backup.
- **Offline conflicts:** tested by unit tests, not on two real devices; colour changes are checked only for deletion.
- Administrators can bypass branch protection (the owner account), by design.

## Suggested next steps

1. Check Sentry once: open the dashboard, confirm an event arrives, add one alert rule.
2. Practise a rollback once (`docs/OPERATIONS.md`), so it is known to work.
3. If the number of users grows: consider the paid Supabase plan (leaked-password check, longer backups) and a load test.
4. Ask someone with an iPhone to run the `docs/QA.md` checklist.
