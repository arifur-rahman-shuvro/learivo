# Staging check (done by the owner on a phone)

The debug APK talks to the staging Supabase project, never production. Use a test account only.
Each step says what should happen. Note any step that differs and send a screenshot.

1. Install the latest debug APK and sign in with the test account (email and password typed on the phone only).
2. Study: add 2 questions with a chapter and a tag. Expected: they show in the list at once.
3. Turn on airplane mode, add 1 more question, turn it off. Expected: the sync indicator clears and the question is on the staging web app.
4. On the web app (staging), edit one of the questions. Pull to refresh on the phone. Expected: the edit appears.
5. Edit the same question on both sides while the phone is offline. Expected: a conflict entry appears in Conflicts on the phone.
6. Practice: use Subject, a filter and Smart mix. Expected: "N available" matches the count in Study.
7. Finish a session, then check Progress on the web. Expected: the session appears.
8. Make a flashcard, a glossary term and a saved exam. Expected: each shows on the web app after sync.
9. Sign out and in again. Expected: all data is still there.
