# Phase 0 item 4 — GitHub App creation (manual, by hand)

This can't be done by Claude Code or any agent — GitHub requires a human in
the browser to create an App and download its private key exactly once.
There are actually **two** GitHub Apps in the full plan (this doc covers the
first; the second is Phase 9.10, cross-app suggestions — create it later,
same process, different scopes).

## App #1 — platform write access (Phase 0 item 4)

1. Go to your GitHub org (or personal account) → **Settings** → **Developer
   settings** → **GitHub Apps** → **New GitHub App**.
2. Name it something like `dark-factory-platform-bot`.
3. Homepage URL: your platform's URL, or the repo URL if you don't have one
   yet.
4. **Webhook**: uncheck "Active" unless you're wiring one up now — this app
   is used for its installation-token API, not webhooks, at this stage.
5. **Permissions** (repository):
   - Contents: **Read and write**
   - Pull requests: **Read and write**
   - Issues: **Read and write**
   - Leave everything else as "No access."
6. **Where can this GitHub App be installed?** → "Only on this account."
7. Click **Create GitHub App**.
8. On the app's settings page, scroll to **Private keys** → **Generate a
   private key**. This downloads a `.pem` file **once** — if you lose it
   you generate a new one, the old one doesn't come back.
9. Click **Install App** (left sidebar) → install it, choosing **"Only
   select repositories"** → pick `vibe-platform` only (it's a monorepo
   containing `platform/infra`, `platform/governance`, `platform/knowledge`).
   Do not install it account-wide.
10. Note the **App ID** (top of the app's settings page) and the
    **Installation ID** (visible in the URL after installing, e.g.
    `github.com/settings/installations/12345678` → `12345678`).

## Store the key where agents can reach it

```bash
aws ssm put-parameter \
  --name /platform/github-app/private-key \
  --type SecureString \
  --value "file:///path/to/downloaded-key.pem"

aws ssm put-parameter --name /platform/github-app/app-id --type String --value "<App ID>"
aws ssm put-parameter --name /platform/github-app/installation-id --type String --value "<Installation ID>"
```

Delete the local `.pem` file after it's in SSM — don't leave it sitting on
disk or committed anywhere.

## App #2 — cross-app suggestions (Phase 9.10, do this later)

Same steps, different scope: `issues:write` on **all** repos it's installed
on, but `contents:write` **only** on the repos it's meant to own (its own
platform repos, not peer app repos) — it opens issues/forks-and-PRs on peer
app repos without ever holding direct write access to them. Store its
credentials under `/platform/github-app-cross-app/*` in SSM, same pattern
as above.
