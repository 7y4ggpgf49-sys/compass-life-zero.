# Compass 1.3 • personal build 4

Use the personal IPA for Windows signing. Retain 1.2 and your existing signing identity. Save an encrypted recovery export, keep its key separately and back up your device before installing over the previous copy. This version adds an optional field for routine rules. Older apps cannot enforce those rules. Pause advanced routines before a downgrade. See README.md for checksum, installation and rollback steps.

## Round 3 • additions 81–120

**Routines.** Start paused before configuration. Limit weekdays, wait for another routine with cycle protection, wait for unfinished steps, require a habit check-in, check for upcoming bills or completed calendar meetings, link a goal, choose step duration and preview conditions without executing. New runs still need an unlocked foreground app. Changes to schedules can take effect immediately. Backup files now include rule settings.

**Watch.** Briefings include due and overdue counts, goal progress, optional logged wellness totals and shared deadlines. Use dictated quick commands, confirm completion before phone review, retry outstanding requests offline and schedule generic alerts. Revoking sharing clears related alerts on receipt. Privacy controls cover inactive views and expire same-day briefing details. The Watch requires the full build and a paired phone.

**Health.** Choose HealthKit categories, see dated resting heart rate and variability, inspect workout duration and distance, and review daily logs. Add recovery ratings, compare time windows, inspect longer trends, set weekly thresholds, track smoking triggers and remove imported XML totals with confirmation. HealthKit needs the full build. Self-reported trends are not diagnoses.

**Security.** Reauthenticate to review account status. Three-minute review sessions can be closed or revoked and are cleared locally on leaving the foreground. Review server counts, filter redacted API events, share a redacted report, verify a cloud copy without writing, revoke memory grants and preview dated local cleanup before authentication. Server history and review sessions are process-local. Closing a review does not rotate the backend owner token.

## Round 4 • additions 121–160

**Planner.** Open the month grid, switch to weekly planning, jump to a date, inspect task and event indicators, select visible calendars, include completed tasks, search across the period, edit a selected task, open the Apple event editor and identify heavy or clear days. Hidden calendars and search filters affect the displayed workload.

**Communications.** Save templates, restore drafts, file mail copies in local folders, expand name and date fields, add CC and BCC, attach files, draft a reply, check inferred meeting times, review locations and alerts, and create follow-up reminders. Review before sending. Attachments may retain metadata and are limited to five files totaling 5 MB.

**Media.** Review available camera metadata, crop, mirror, sharpen, adjust vignette and tune JPEG output size. Search selectable PDF text, jump between pages, underline or strike through with undo, and compare indexed duplicate text. Keep original PDF files and review metadata before sharing.

**Profile.** Review proposed changes to Home visibility, recurring tasks, measurable goals, habit targets, project checklists, paused routines, spending limits, wellness targets, Friday speech settings and local privacy settings. No financial or health goal is inferred automatically.

## Round 5 • additions 161–200

**Voice.** Optional single interruption recovery, language choice, input preference, output picker, headphone or Bluetooth requirement, audio diagnostics, vocabulary hints, partial transcript review, outbound context inspection and failed prompt restoration. Bluetooth can include speakers. Route changes may require manual restart.

**Field tools.** Capture still photos, save packing lists and calculate flight arrival, hyperfocal distance, angle of view, neutral-density shutter time, time-lapse duration, currency after fees, fuel range and shared accommodation cost. Prices, exchange rates and travel inputs are manual.

**Automation.** Search server jobs, pause and resume, reschedule, retry failed research, cancel or remove history after review, reject stale changes, guard duplicate schedules, defer exhausted daily quotas, inspect sanitized failure causes and share attempt history. The server must be awake. In-flight work may finish after cancellation, but stale output is discarded.

**Banking.** Check provider status, distinguish sandbox from production, start explicit external Plaid authorization, sync linked accounts, refresh cached records on return, search and filter transactions, exclude pending or unsupported records, match prior imports, review selected net totals and save checked USD entries. This requires an authorized provider and a matching HTTPS backend origin. Live providers may charge fees. Never enter bank credentials into Compass. Plaid availability for Chime has not been confirmed. Exclude refunds and transfers manually. No automatic payments.

## Release limits

Deployment and real-account verification are separate from source changes. Deploy the updated backend before using the new security and scheduling endpoints. No new production database migration is required by these additions. The personal edition excludes Watch, widget and HealthKit entitlements. Full historical web parity, independent source verification and advanced document fidelity remain unverified. Use TOOL-AUDIT.md, NATIVE-PARITY.md and DEVICE-PASS.md for scope and acceptance.
