# Compass 1.5 · Build 7

Native iPhone review candidate. The existing web service and web interface are unchanged. Keep the installed copy and verify an offline backup before upgrading. Use the same Codemagic signing team, bundle ID and provisioning profile on branch compass-native-1-5. GitHub packages are unsigned and cannot be installed directly. See README.md and the 1.4 setup notes for installation, backend settings and the Supabase recovery slot migration.

## Review checklist

| Work | Try this on iPhone | Required validation |
|---|---|---|
| Multi-step tasks | Tell Friday “Queue tasks outline then draft then publish”. Review the linked steps and their order. | Device |
| Agent coordination | Run a specialist team and check that later roles receive the earlier excerpts. Select report items to turn into tasks. | AI authorization |
| Conversation memory | Select earlier conversations for one reply. Verify the next turn omits that selection. | Device and AI authorization |
| Siri | Read the next task, open habits or day summary, then propose a dated task. Unlock and confirm before saving. | Device |
| Word layout | Change margins, columns, orientation and paper. Edit a rectangular table and repeat its header. Reopen the DOCX. | Device |
| Excel | Try nested arithmetic, percentages, median, rounding and bold currency cells. Reopen the XLSX. | Device |
| PDF | Rotate, reorder or remove a page, undo and add visible text. Save a new copy. Overlays do not redact text. | Device |
| Objects | Insert a PNG or JPEG in a Word document. Verify its appearance after export. | Device |
| Document automation | Fill repeated template fields and check the generated document. | Device |
| Events | Configure a due routine using completed tasks, spending, income, water, work, training or study. Confirm it runs once per occurrence. | Device |
| Background | Opt in on a routine. Check the latest status after returning. iOS decides when to run. Calendar, manual and sequential routines require foreground use. | Device |
| Recovery | Interrupt a specialist sequence after a saved report. Reopen Specialists, review and resume from its checkpoint. | Device and AI authorization |
| Cross-device sync | Enable encrypted Studio draft sync on two updated clients and review conflicting edits. Only text and tags are included for drafts. | Cloud authorization |
| Account recovery | Request a Supabase password code and verify a vault recovery key separately. The recovery email template must contain {{ .Token }}. Resetting a password cannot restore a lost encryption key. | Cloud authorization |
| Automatic sync | Choose 2, 5, 15 or 30 minutes and verify foreground sync and conflict review. | Cloud authorization |
| Dashboards | Open Home → Explore daily trends and switch between 7, 30 and 90 days. | Device |
| Charts | Select a day and compare financial, wellness and task details with your entries. | Device |
| Accessibility | Check spoken values, date controls and Home at accessibility text sizes with VoiceOver. | Device |

## Limits and rollback

Use copies of documents. Complex Office features such as merged or nested tables, linked media, OLE objects and arbitrary Excel functions are outside this editor’s supported subset. The PDF editor preserves the original file. Background refresh cannot promise exact timing or uninterrupted operation. Specialist calls require a configured provider and approval.

Upgrade all clients before syncing Studio drafts. A vault containing synced drafts uses version 2 and older clients cannot read it. For rollback, pause automatic sync, preserve the newer vault and use your pre-upgrade backup with the previous signed build. Do not overwrite a remote vault from an older client. Apple may require a higher build number for a rollback distribution. Keep the existing app until a signed replacement and verified backup are available.

## Build 7 additions

- Tell Friday “Run actions log 8 ounces of water then add task Stretch then prioritize task Stretch”. Review up to five local actions together. Changing a target or waiting over two minutes can invalidate a proposal. Calendar and Reminders use separate permissions and actions.
- Try Siri shortcuts for habit check-ins, task priority, multiple actions and water logging. Confirm water with Siri and unlock Compass. Review other changes in Friday.
- In PDF Markup choose Markup → Rewrite page text. Verify the extracted text, replacements and preview before committing. This rebuilds one unrestricted, selectable page as text, dropping its visual layout and annotations. Use Undo to restore it. Update individual comment and text annotations separately.
- Use Word headers, footers, page numbers, row sorting, shading and CSV mail merge. Verify names and merged rows in the new DOCX.
- Use IF, SUMIF, COUNTIF and AVERAGEIF with numeric conditions. Both IF branches must be valid calculations. Blank and nonnumeric range cells are excluded. Use Format → Fill rectangular range to propagate styles or copy into empty cells with relative and fixed references.
- Optional daily sync covers 14 categories grouped into journal, notes, work and study, money, and wellness. Source-linked imports are excluded. Review conflicts on both devices and preserve encrypted backups. Existing separate IDs remain distinct. Syncing daily records upgrades the vault to version 3. Update all devices first. Old builds cannot read this vault. Disable scheduled sync before a rollback.
