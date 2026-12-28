# Compass 1.4 · build 5

Native iPhone release candidate. The original 138 controls and their checks are in WEB-ACTION-MAP.md. They include repeated navigation and existing actions. Search More for Graphics, Saved shortcuts, Daily review, Compass Cloud and Google. The native Tools library remains available.

## Setup and acceptance

- Build the compass-native-recovery branch with the existing signing configuration. The GitHub personal artifact is unsigned. Keep the current installation and export a verified recovery file before an upgrade.
- Deploy the matching backend to use monitor rules and Google consent. Set ENABLE_GOOGLE_CONSENT=true, BACKEND_ORIGIN to the exact public HTTPS origin and register that origin followed by /google/callback in the Google web OAuth client. Enable Gmail or Calendar with their existing client ID, secret and feature flags. For Calendar also configure GOOGLE_CALENDAR_ID. Environment refresh tokens remain externally managed. Remove a stored link in Compass and revoke unwanted grants at Google. Sign-in expires after ten minutes and must finish on the same backend instance.
- Apply supabase/migrations/20261228170000_native_recovery_slots.sql after the existing migrations to use native slots. Test isolation with two nonproduction users before storing personal data. Back up the recovery key separately. Encrypted native slots, the web vault and backend task sync are independent. A cloud session is screen-only. Automatic uploads and inbox delivery stop when it locks.
- Automatic local reports and routines require the unlocked foreground app. The server scheduler needs a running deployment. Use dummy records to test restoration, paused routines and monitoring before live use.
- For Office, keep original files. Reopen exported copies to check styles, tabs, line breaks and sheet values. Unsupported layout and embedded objects can be lost.
- Keep test credentials and private data out of screenshots and issue reports. Check Plaid disconnect only against a disposable link. No live authorization or production deployment is certified by this build.
