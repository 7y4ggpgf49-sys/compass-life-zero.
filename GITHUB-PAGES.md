# Compass hosting migration

All current application files are on main. No build command is needed. The manifest and asset URLs are relative, and the service worker uses project-scoped caches.

## Before publishing

- Keep the repository private unless the owner explicitly approves public source visibility. GitHub Free Pages requires a public repository; eligible paid plans support private source repositories, but their Pages sites are generally public.
- This preview is not security audited. A local passphrase vault is not a server-side access control system. Do not put personal data, backups, passphrases, or API keys into GitHub.
- On a shared github.io origin, other apps on the same origin share browser storage isolation boundaries. Prefer a dedicated hostname for private data.
- Export an encrypted backup from the old site in Settings, if accessible. Keep the original passphrase. Do not delete the old site or browser storage until the new copy has been verified.

## Enable Pages

Repository Settings > Pages > Build and deployment > Deploy from a branch > main > / (root) > Save. This requires an eligible repository and account. Enable HTTPS if offered. Use the URL shown by GitHub after a successful deployment.

## Verify and migrate

Open the published URL in Safari. Verify the dashboard, manifest, audio controls and backup restoration with sample data. To migrate existing records, unlock a temporary vault, then restore the encrypted backup through Settings using its original passphrase. Browser storage does not transfer automatically between hostnames. Reinstall the PWA from the new URL once verified.

No cloud AI, bank sync, Apple Health, or background notifications are configured by hosting migration. Keep the old deployment until verification succeeds.
