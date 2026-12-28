# Compass 1.2 • personal build 3

This update keeps the personal bundle ID. Back up your iPhone and save a separate copy of your recovery key. Keep the 1.1 IPA for rollback. Download Compass-iPhone-Windows from the successful personal run for the review branch. Extract the ZIP and compare Get-FileHash .\Compass-Personal.ipa -Algorithm SHA256 against Compass-Personal.sha256 before signing with the same Sideloadly identity and bundle ID. Install over the existing copy. Stop before syncing if existing records are unexpectedly absent.

## On your iPhone

- Tap Talk to Friday, then the microphone. Allow microphone and Speech permissions. Settings in the conversation lets you preview the installed Apple voices and choose speed, pitch and hands-free replies. Wake filtering works only during active listening. Use the top-left arrows for full screen.
- Try “Add a task to buy milk tomorrow at 5 PM.” Then try “Mark buy milk as done.” Say “confirm” or “cancel” within 90 seconds, or use the buttons. Completion requires a unique matching open title and completed prerequisites.
- Try “Remind me to call Alex in 30 minutes” or “Schedule dentist tomorrow at 5 PM for 45 minutes.” Verify the readback before confirming. The default event duration is 30 minutes. Use the Calendar and Reminders screens for more complex requests. Compass does not take commands from model output.
- Tap Done above the keyboard or tap the chat to dismiss without losing your draft. Scrolling, sending and tapping the microphone also dismiss it.
- Tap the gold day dial to plan, then choose a day in the week strip. Customize Home at the bottom. In More, try Tools for the orbital menu and Memory for the constellation. Memory merges can be undone in the same session. Review remote copies before syncing.
- Routines create linked tasks in order while unlocked and coalesce missed starts. They do not run continuously while the phone is locked. Routine definitions and their conditions are included in new offline recovery files. The separate full build supports opt-in Watch task sharing and iPhone approval.
- The connected AI can help with profile follow-ups after explicit approval. Streaming and specialist prompts require the updated backend and an eligible configured model. Local task commands do not require backend credentials.

## Remaining release checks

Physical microphone and keyboard behavior, interrupts, Watch delivery, in-place data migration, live AI, accessibility and battery still need device validation. This update does not establish complete parity with all web tools. The personal IPA excludes Watch, HealthKit and widgets. Keep existing backups and the previous IPA until the new installation is confirmed.

## Additional workflows

- Ask Friday to move a named task, log water or an expense, review your day, list bills, or make a plan to reach a goal. Check the proposed plan and approve before saving. AI plans require a connected model. Memory sharing requires both active grants and the next-chat switch.
- In Finances, inspect the signs before saving any imported CSV. Income is positive and expenses are negative. Category limits group records by matching text. Net worth uses manually entered balances.
- Import a small extracted Apple Health export.xml with preview. Overlapping sources may double-count values. The full edition also offers HealthKit.
- Use Studio to save copies of supported spreadsheets. Original styling and complex formulas are not preserved. Keep original files.
- Before first sync, export a recovery file. Review conflicting records and deletion choices carefully. Keep your recovery key separately. See [coverage](NATIVE-PARITY.md) and [device checks](DEVICE-PASS.md).
