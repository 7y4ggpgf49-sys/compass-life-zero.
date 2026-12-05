# Compass 0.8 configuration and security handoff

## Status
This is a developer preview. Public GitHub Pages hosts the UI, not the private backend. No paid provider, PostgreSQL instance, OAuth credential, Apple signing, or independent security auditor has been activated by these source changes. Use sample data only until a qualified independent review and device tests are complete.

## Cloud and cross-device synchronization
Run the existing backend as described in INTEGRATIONS.md. Choose either ENABLE_CLOUD_SYNC=true for private persistent SQLite, or ENABLE_CLOUD_VAULT=true with a dedicated TLS PostgreSQL database, DATABASE_URL and a randomly generated CLOUD_VAULT_ID (20–100 characters). PostgreSQL takes precedence. Do not switch a running vault between storage engines without a tested migration and separate backup.

For PostgreSQL, provision a dedicated non-owner login named compass_runtime; apply backend/cloud-schema.sql using a database administrator; use the limited runtime connection and verified TLS. Do not expose the database to the browser or share it with unrelated users. The schema is a single-owner prototype, not multi-tenant authorization. Database encryption at rest and physical backup retention depend on the hosting provider. The snapshot itself is AES-GCM encrypted on the client using an independent 256-bit recovery key before transmission. Database revision checks prevent stale writes. Deletion writes a revision tombstone; previous provider backups may retain encrypted data.

In Compass Settings > External integrations, connect the private HTTPS backend. Create a cloud recovery key on the original device and save it offline; upload a snapshot. On another device, create/unlock its local vault, connect the same backend, enter the recovery key, then explicitly restore. The local passphrase remains device-specific. Automatic uploads are opt-in for the unlocked visible session, and remote revision changes pause uploads. There is no silent record merging. Use one active editing device at a time, and export a separate backup before replacement. Device-specific push identifiers are excluded from cloud snapshots.

## Account and vault recovery
Create an offline recovery kit from Settings using the current local passphrase. Save the encrypted file and random recovery code in separate secure places. At the lock screen choose Recover from offline kit. If the current vault authenticates with the recovered passphrase, it is retained; otherwise the kit's older snapshot is restored only with approval. Recreate the kit after passphrase changes.
Cloud snapshot recovery requires both the cloud recovery key and authorized backend access. The server cannot reset the decryption key or recover lost data. The backend operator can rotate OWNER_TOKEN via the private environment and restart; protect the server encryption key and database credentials separately. This is not an email-based account recovery service.

## Calendar
Google Calendar uses server-side OAuth refresh credentials and a chosen calendar. Configure GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET, GOOGLE_REFRESH_TOKEN and GOOGLE_CALENDAR_ID; explicitly enable ENABLE_CALENDAR. Obtain the refresh token through Google's authorized OAuth process, with calendar.events.readonly or calendar.events scope as appropriate; never commit it. Optional ENABLE_CALENDAR_AUTO_SYNC polls every five minutes while the server runs. Optional ENABLE_CALENDAR_WRITE allows explicit publishing of one selected Compass event title/time. The deterministic event ID prevents duplicate publishes, but edits and deletions do not propagate. The API view reads timed events from the previous seven through next 90 days, including expanded recurring instances, skips all-day events, and shows a separate cache. It is not complete bidirectional synchronization.
Native Calendar uses EventKit after permission, refreshes on calendar changes, and exports a read-only JSON snapshot for the browser Planner. This is not continuous native-to-web sync.

## Native iPhone
Use a Mac with Xcode and XcodeGen. In native, run xcodegen generate, open CompassNative.xcodeproj, select a development team and unique bundle identifier, enable the HealthKit capability, then build/install on a test iPhone. Apple signing and distribution requirements apply. The app includes an authenticated WebKit interface, native EventKit calendar read, location regions and HealthKit export. Face ID/device passcode gates native screens; the web vault still requires its own passphrase. WebKit and Safari may store separate vaults; transfer encrypted snapshots explicitly. File exports, microphone, storage persistence, location delivery and web push within the native wrapper require device testing. No App Store build or signed IPA is included.
Native geofences request Always location and notification permissions, use iOS region monitoring, store selected rules locally with file protection, and deliver generic notifications. Background delivery is best effort and subject to system settings. Web geofences are foreground-only, start only after user consent, and stop when hidden or locked. No location history is collected or sent to the server.

## Developer security review (NOT an independent audit)
Implemented safeguards: PBKDF2-derived local AES-GCM vault; random cloud key and per-snapshot IV; owner-token check on backend routes; explicit HTTPS origin and provider consent; encrypted server state; private database role and revision checks; no provider credentials in public UI; generic push/location notices; native authentication gate; permission-based HealthKit and Calendar access; input bounds and escape helpers.

Open risks and required independent review:
1. High: Public GitHub Pages origin is shared across project sites. Use a dedicated trusted HTTPS frontend origin, audit scripts and service worker, and implement a strict CSP before storing sensitive records. Client compromise can capture decrypted data, recovery keys and backend owner tokens.
2. High: Owner token is a prototype single-owner secret, not a production account system. Review token rotation, TLS, request/rate limits, session revocation, provider spending caps and CSRF/CORS. Do not make a public multi-user service.
3. High: Actual database authorization, TLS configuration, backup restoration and stale revision races require live integration testing. Review provider backup retention, access logs and secure deletion policy. No live database has been provisioned here.
4. High: Native code needs Apple SDK compilation, signing, device authentication tests, background location testing, data protection verification and app-switcher snapshot review. Face ID is not cryptographic vault unlocking.
5. High: AI, banking, credit and research providers remain unconnected. Review privacy terms, authorized access, credential isolation, webhook/OAuth flows, data minimization and billing. No automated payment functionality.
6. Medium: Manual conflict resolution can discard edits. Test two simultaneous devices, network loss, local checkpoint failure, old recovery kits, passphrase rotation and interrupted writes. Export independent encrypted backups.
7. Medium: Audit pinned dependencies with lockfile and vulnerability scanner, including native tooling and transitive packages. Review reproducible deployment and supply-chain integrity. No third-party audit or penetration test has been performed.
8. Medium: Cloud snapshot limits and browser quota may block large backups. Test data-size limits, recovery on low storage and old vault schema migration.

Tests to run before production: npm install (retain reviewed lockfile), npm run check, npm test in backend, live isolated PostgreSQL CAS tests, browser Web Crypto round-trip and tamper rejection, permissions and network inspection, iPhone tests and a third-party security assessment. Existing test source covers encrypted envelopes, SQLite persistence, stale revisions and deletion; its real Node test suite must be executed on a supported runtime. Simulated interface and pure logic checks do not establish production security.

Provider references:
- https://developers.google.com/workspace/calendar/api/v3/reference/events/list
- https://developers.google.com/workspace/calendar/api/v3/reference/events/insert
- https://developer.apple.com/documentation/localauthentication
- https://developer.apple.com/documentation/corelocation/monitoring-the-user-s-proximity-to-geographic-regions
- https://developer.apple.com/documentation/eventkit/accessing-the-event-store
