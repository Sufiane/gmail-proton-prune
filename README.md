# gmail-proton-prune

Moves Gmail mail to Gmail Trash when it has been deleted in Proton.

Assumes all Gmail mail reaches Proton (history imported via Easy Switch + forwarding on). A Gmail mail whose `Message-ID` is not in any Proton folder except Trash (Inbox, Archive, Spam, Sent, custom folders and labels) counts as deleted.

- Scans `[Gmail]/All Mail`, excluding Sent, Drafts and Chats. Gmail's Spam and Trash are not in All Mail.
- Ignores mail younger than `MIN_AGE_DAYS` because of forwarding delay.
- Mail without a `Message-ID` is listed and left untouched.
- Proton mail in All Mail but in no folder Bridge exposes (e.g. snoozed) counts as kept.
- Aborts if any mailbox fetch comes back short (for example, an incomplete Bridge sync).
- `--apply` only **moves** mail to Gmail Trash (recoverable for 30 days). Nothing is expunged.
- `--apply` aborts if the flagged share exceeds `MAX_FLAGGED_RATIO` (default 0.05), then asks for y/N confirmation.
- `--apply` stops with a non-zero exit if a move batch fails or Gmail's UIDVALIDITY changed since the scan.

## Setup

1. Node 24+.
2. Proton Mail Bridge running (paid plan). Copy the IMAP password it shows.
3. Gmail: enable 2FA, then create an app password.
4. Run `cp .env.example .env` and fill it in.
5. Run `npm ci`.

## Usage

```bash
npm run dry-run   # lists flagged mails (date, from, subject) + writes reports/*.csv
npm run apply     # moves them to Gmail Trash
```

## Weekly schedule (macOS)

```bash
./scripts/install-schedule.sh
```

Installs a launchd agent that runs every Sunday at 10:00: starts Proton Mail Bridge if needed, waits for it to sync, runs `--apply --yes` (retries up to 4 times, 5 min apart, on failure, e.g. an incomplete sync), quits Bridge if it started it, and shows a notification. `MAX_FLAGGED_RATIO` still aborts the run. Log: `~/Library/Logs/gmail-proton-prune.log`.

A Mac asleep at 10:00 runs the job on wake; a Mac that is powered off skips that week.
