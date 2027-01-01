# Private backend recovery and verification

Run one server process per encrypted state file. The local transaction queue cannot
coordinate independent server processes. Back up the encrypted state and keep
its key separately before an upgrade. Stop the process before copying or
restoring state. Review the latest delivery receipts before any rollback.
Replacing recent state with an older queue could repeat requests that a gateway
already accepted.

## Delivery receipts

A reminder moves from `queued` to a flushed `sending` checkpoint before the
outbound call. Other transactions can run during that call. A 2xx result marks
it `sent`, which means gateway acceptance only. Physical delivery still needs
device evidence. Explicit transient rejections can retry up to three total
attempts. Revoked registrations expire on 404 or 410. A transport failure,
12-second deadline or restart during handoff leaves `unconfirmed` for owner
review. Do not automatically resubmit those jobs. A late response can still
represent delivery. Cancellation affects queued work only.

Use the authenticated `/push/jobs` endpoint to review status by identifier.
Resolved history is capped at 200 entries within seven days on delivery cleanup.
Unconfirmed and queued jobs remain outside that cap. Batch cancellation requires
a series identifier and explicit confirmation.

## Public lookup schedules

When creating a public research schedule, reuse the same optional `requestId`
(1–100 letters, digits or hyphens) and original approved payload after a
transport failure. Replays return the current receipt for a retained schedule,
including a cancelled one. Different content under that identifier returns 409.
Removal ends this protection. Authorization, payment and policy refusals need
review before retry. Transient lookup failures consume at most three attempts.
Provider rate limits honor available Retry-After hints up to one day. Local daily
quota exhaustion defers work until after the next UTC reset.

## Provider boundaries

Keep paid features disabled for a zero budget. Verify an account's spending
controls independently before enabling remote providers. A price cap on the
free router and rejection of reported charges cannot prevent an upstream
provider with unknown billing behavior from charging a request. Disable cloud
features inside Ollama before private use. A loopback URL alone cannot attest
to daemon configuration.

## Development evidence

Run `npm run check` and `npm test` from this directory with locked dependencies
installed. The restart test uses a temporary encrypted state file and child
processes. Delivery and provider failures are isolated fixtures. These tests
do not certify live provider availability, costs, external delivery, production
disk durability under power loss or physical device behavior.

## Retired schedule identifiers

Removing a canceled, failed or completed public agent or research schedule
now commits the removal and a scoped digest of its request ID in one encrypted
transaction. During the following 32 days, HTTP 409 on replay requires a queue
refresh. Only send a new ID for a newly approved request. Do not regenerate an
ID automatically. Both APIs restrict new deadlines to 31 days ahead. The
extra day covers the agent endpoint's one-minute late allowance. Expired
receipts are pruned on the next schedule change. No topic, finding, client
identifier or notification token is copied into a receipt. A digest still
counts as sensitive application state. Keep ordinary state protections in place.

This cannot recover IDs removed before the upgrade, protect old research
clients that omitted an ID, or recover newer receipts after restoring an
older backup. Check offline outboxes before rolling back. The receipt does
not cancel an existing operation. Use the approved cancellation flow first.
Test with `node --test server.test.mjs agent-platform.test.mjs scheduler.test.mjs`.
