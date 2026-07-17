# Bootstrap tooling — reusable per new AWS account

Commands actually run to get this machine ready to bootstrap a dark-factory
account, kept here so the next account's bootstrap doesn't require
rediscovering any of it.

## One-time machine setup (not per-account — skip if already done)

```powershell
winget install --id Hashicorp.Terraform -e --accept-package-agreements --accept-source-agreements
winget install --id Amazon.AWSCLI -e --accept-package-agreements --accept-source-agreements
```

Verify:
```powershell
terraform version
aws --version
```

PATH note (Windows): winget updates the machine/user PATH but an
already-open PowerShell session won't see it until you either restart the
shell or refresh it in-session:
```powershell
$env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
```

## Per-new-account steps

1. **Find the GitHub org/repo values** — don't hand-type these, read them
   from the repo itself:
   ```bash
   git remote -v
   ```
   Feeds `github_org` and `github_repos` in `terraform.tfvars`.

2. **Get temporary admin AWS credentials** — sign in to the console
   yourself, human-in-the-loop (there's no standard `aws login` CLI
   subcommand; that phrase just means your own manual console sign-in, not
   a scripted step). Once in, **prefer creating a throwaway IAM user over
   using root**: IAM → Users → Create user → attach `AdministratorAccess`
   → tag it `Project=dark-factory` → Security credentials tab → Create
   access key (use case: Command Line Interface). This is what was
   actually done for the `506715795629` bootstrap (user
   `dark-factory-bootstrap`) — root sign-in works too per the original
   design doc, but a scoped, nameable, deletable IAM user is strictly
   easier to clean up afterward and doesn't require ever minting a root
   key. Store the resulting key as a named profile rather than the
   default one, so it can't be picked up accidentally later:
   ```powershell
   aws configure --profile dark-factory-bootstrap
   ```
   Confirm it without ever echoing the secret:
   ```powershell
   $env:AWS_PROFILE = "dark-factory-bootstrap"
   aws configure list --profile dark-factory-bootstrap   # masked key suffixes only
   aws sts get-caller-identity                            # confirms Account ID + which identity
   ```

3. **Fill `terraform.tfvars`** (gitignored, never committed) from the
   above — `aws_region` from `aws configure list`'s `region` row,
   `github_org`/`github_repos` from step 1.

4. **Run the bootstrap apply** per `platform/infra/bootstrap/README.md`,
   e.g. `AWS_PROFILE=dark-factory-bootstrap terraform apply`. Note the
   `ci_role_arn` and `oidc_provider_arn` outputs.

5. **Immediately forget the temporary admin credentials** — this is the
   part that must not be skipped:
   - Delete the access key (and the IAM user itself, if you made one):
     AWS Console → IAM → Users → the bootstrap user → Security
     credentials tab → deactivate/delete the key → Delete user. (Root
     access keys, if you went that route instead, are inherently
     long-lived until deleted — AWS doesn't expire them on its own.)
   - Clear the local credential file/cache so nothing on disk still holds
     it: `aws configure list --profile dark-factory-bootstrap` should go
     back to showing everything `<not set>` afterward, or just remove the
     `[dark-factory-bootstrap]` block from `~/.aws/credentials` /
     `~/.aws/config` by hand.
   - From this point on, every apply in this repo uses the `dark-factory-ci`
     OIDC role the bootstrap apply just created — never re-enter admin/root
     credentials for routine work. If you need elevated access again
     later, that's a deliberate, logged, human decision, not a standing
     credential.

## What this machine currently has configured (as of last check)

- Terraform v1.15.8
- AWS CLI v2.35.24
- Account `506715795629`, region `ap-southeast-2`. Bootstrap apply
  **succeeded** — `dark-factory-ci` role:
  `arn:aws:iam::506715795629:role/dark-factory-ci`.
- **Cleanup done**: the `dark-factory-bootstrap` IAM user and its access
  key have been deleted (deactivated → deleted key → deleted user, via
  console), and the local `[dark-factory-bootstrap]` blocks in
  `~/.aws/credentials` / `~/.aws/config` were removed. No standing
  credential remains on this machine for this account — only the
  `dark-factory-ci` OIDC role, assumable solely from GitHub Actions on
  `FrancisTremain/vibe-platform`.
