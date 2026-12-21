# CloudKit Sync Workflow Setup

This document explains how to configure the scheduled CloudKit sync workflow.

## Prerequisites

1. Access to the CloudKit Dashboard: https://icloud.developer.apple.com/dashboard/
2. GitHub repository admin permissions (to add secrets)
3. Server-to-Server authentication key created in CloudKit

## Setup Steps

### 1. Create Server-to-Server Key (If Not Already Created)

1. Visit https://icloud.developer.apple.com/dashboard/
2. Select your container: `iCloud.com.brightdigit.Swoop`
3. Navigate to: **API Access → Server-to-Server Keys**
4. Click **+** to create a new key
5. Download the `.pem` file immediately (you can only download it once)
6. Save the file securely (e.g., `~/Downloads/AuthKey_XXXXXXXXXX.pem`)
7. Note the **Key ID** (32-character hex string)

### 2. Add GitHub Secrets

**Note**: A single S2S key works for both development and production environments. The environment is selected via the `CLOUDKIT_ENVIRONMENT` variable, not the key itself.

1. Go to your repository on GitHub
2. Navigate to: **Settings → Secrets and variables → Actions**
3. Click **New repository secret**

#### Add CLOUDKIT_KEY_ID

- **Name:** `CLOUDKIT_KEY_ID`
- **Value:** Your 32-character key ID from step 1.7
- Click **Add secret**

#### Add CLOUDKIT_PRIVATE_KEY

- **Name:** `CLOUDKIT_PRIVATE_KEY`
- **Value:** Full contents of your `.pem` file

  To get the content:
  ```bash
  cat ~/Downloads/AuthKey_XXXXXXXXXX.pem | pbcopy
  ```

  Or open in a text editor and copy all lines including:
  ```
  -----BEGIN PRIVATE KEY-----
  [base64 encoded key data]
  -----END PRIVATE KEY-----
  ```

- Click **Add secret**

#### Production Keys and the `production` GitHub Environment

The Production sync (`cloudkit-sync-prod.yml`) uses a separate S2S key and reads its secrets from a restricted GitHub Environment named `production`.

**Setup:**
- Create a second S2S key in the CloudKit Dashboard for the Production environment
- In **Settings > Environments**, create an environment named `production` (optionally add required reviewers or branch restrictions)
- Add these secrets to the `production` environment (not as repository secrets):
  - `CLOUDKIT_KEY_ID_PROD`
  - `CLOUDKIT_PRIVATE_KEY_PROD`
- `VIRTUALBUDDY_API_KEY` remains a repository secret shared with the development workflow

The Production job declares `environment: production`, which is what makes these secrets available to it.

#### Container ID

The CloudKit container ID defaults to `iCloud.com.brightdigit.Swoop`, set once as the default of the `container-id` input in `.github/actions/cloudkit-sync/action.yml`. Workflows do not need to pass it; override it with `container-id:` only for a different container.

#### Production Schedule

`cloudkit-sync-prod.yml` runs daily at 06:37 UTC (`37 6 * * *`) and can also be run manually (`workflow_dispatch`). The schedule was enabled after the initial Production deploy and sync (#54, #55); deploy any `schema.ckdb` change to Production before merging code that writes the new fields.

### 3. Verify Setup

#### Option 1: Manual Trigger (Recommended)

1. Go to: **Actions → Scheduled CloudKit Sync**
2. Click **Run workflow**
3. Select branch: `main`
4. Click **Run workflow**
5. Monitor the run for errors

#### Option 2: Wait for Scheduled Run

The workflow runs automatically every 12 hours at:
- 00:00 UTC (midnight)
- 12:00 UTC (noon)

### 4. Monitor Sync Status

- **Actions tab:** View workflow run history and logs
- **Email notifications:** GitHub sends emails on workflow failures (configure in Settings → Notifications)
- **Status badge (optional):** Add to README.md:
  ```markdown
  ![CloudKit Sync](https://github.com/brightdigit/SwoopMistKit/actions/workflows/cloudkit-sync-dev.yml/badge.svg)
  ```

## Schema Deploy Order and Drift Check

CloudKit Production schemas can only be added to, and deploying them is a manual step. To keep code and sync jobs from relying on fields Production does not have, always change the schema in this order:

1. Edit `schema.ckdb`.
2. Import to Development: `xcrun cktool import-schema --environment development ...` (or `Scripts/setup-cloudkit-schema.sh`).
3. Test against Development (e.g. `swoopmist sync`).
4. Deploy to Production: CloudKit Dashboard "Deploy Schema Changes", or `CLOUDKIT_ENVIRONMENT=production Scripts/setup-cloudkit-schema.sh`.
5. Only then ship code, or run a sync, that uses the new fields.

### Drift check (`cloudkit-schema-drift.yml`)

The workflow exports the Production schema with `cktool export-schema`, normalizes it and `schema.ckdb` with `Scripts/normalize-ckdb.sh`, and fails with a diff if they differ. It runs on pull requests that touch `schema.ckdb` (or the workflow, script, or fixtures), weekly (Mondays 07:00 UTC), and on demand.

- **A PR that changes `schema.ckdb` is expected to fail this check until the change is deployed to Production** (step 4). That is intentional: merge after deploying, or re-run the check once deployed. In the diff, `+` lines are committed but not deployed, `-` lines are deployed but missing from `schema.ckdb`.
- The normalizer drops what `cktool export-schema` emits but the committed file omits (the `Users` system record type and `___createTime`/`___createdBy`/`___etag`/`___modTime`/`___modifiedBy`), and ignores comments, whitespace, ordering, and quoting. `___recordID` only counts when `QUERYABLE`.
- If Production has no schema deployed yet, the export contains only system types, so the check fails showing every record type as undeployed until the first deploy (#54).
- The fixture tests (`Scripts/test-normalize-ckdb.sh`, fixtures in `Tests/fixtures/ckdb/`) always run and need no secrets.
- When the token is unavailable (pull requests from forks), the drift job skips with a `::notice::`.

### CLOUDKIT_MANAGEMENT_TOKEN secret and CLOUDKIT_TEAM_ID variable

1. In the CloudKit Dashboard, open **Settings → Tokens & Keys → CloudKit Web Services Management Tokens** (or Xcode's account settings), and create a management token for the team. It is account-scoped; use a dedicated account or a read-capable token where possible.
2. In GitHub, go to **Settings → Secrets and variables → Actions → Secrets**, and add the repository secret `CLOUDKIT_MANAGEMENT_TOKEN` with the token value.
3. Under the **Variables** tab, add the repository variable `CLOUDKIT_TEAM_ID` (your 10-character Apple Developer Team ID, e.g. `MLT7M394S7`). It is not sensitive; a secret of the same name is used as a fallback.

The workflow only runs read-only `cktool` commands (`save-token`, `export-schema`); it never imports or deploys. Locally, `xcrun cktool save-token` stores the same token for `xcrun cktool export-schema --environment production`.

## Troubleshooting

### Authentication Failed

**Error:** `AUTHENTICATION_FAILED` or credential errors

**Solution:**
- Verify `CLOUDKIT_KEY_ID` matches the key in CloudKit Dashboard
- Ensure `CLOUDKIT_PRIVATE_KEY` includes header/footer lines
- Check for extra whitespace or newlines in secret values
- Confirm the PEM format is correct (use `-----BEGIN PRIVATE KEY-----`, not `-----BEGIN EC PRIVATE KEY-----`)

### Container Not Found

**Error:** `Cannot find container`

**Solution:**
- Verify container ID: `iCloud.com.brightdigit.Swoop`
- Ensure your Apple Developer account has access to this container
- Check that the S2S key has permissions for this container

### Quota Exceeded

**Error:** `QUOTA_EXCEEDED`

**Solution:**
- This is expected if the workflow runs too frequently
- The workflow respects default fetch intervals to prevent this
- Do not use manual triggers more than once per hour

### Build Failures

**Error:** Swift build errors

**Solution:**
- Check if dependencies are accessible (MistKit, SwoopKit)
- Verify Package.resolved is committed to repository
- Review workflow logs for specific compilation errors
- The build runs in the **Get swoopmist** job, before the sync starts

### Network Timeout

**Error:** Timeout during data fetch or sync

**Solution:**
- External data sources may be temporarily unavailable
- The workflow will retry on the next scheduled run
- Check status of data sources: ipsw.me, xcodereleases.com, etc.

## Security Best Practices

1. **Never commit `.pem` files to version control**
2. **Rotate keys every 90 days**
3. **Audit key usage in CloudKit Dashboard regularly**
4. **Revoke compromised keys immediately**
5. **Consider separate keys for production** (optional, for enhanced security when handling real user data)

## Updating Secrets

### Rotating Keys (Recommended Every 90 Days)

1. Create a new S2S key in CloudKit Dashboard
2. Update GitHub secrets with new values:
   - Go to Settings → Secrets and variables → Actions
   - Click on `CLOUDKIT_KEY_ID` → Update secret
   - Click on `CLOUDKIT_PRIVATE_KEY` → Update secret
3. Test with a manual workflow run
4. Revoke the old key in CloudKit Dashboard (only after confirming new key works)

**Tip**: The same key works for both development and production, so you only need to update it once.

## Performance & Cost

### Resource Usage

- **Sync job:** about 29 minutes, with a 45-minute limit. Most of it is VirtualBuddy's signing checks, which are rate limited.
- **Build job:** about 4 minutes, only when there's no binary for the commit yet
- **Frequency:** Development syncs 3 times a day, about 90 runs and 2,600 Linux minutes per month

### Binary Reuse

Each sync first runs the **Get swoopmist** job (`swoopmist-build.yml`):
- It looks for a `swoopmist-binary` artifact built from the exact commit being synced, and reuses it.
- If there isn't one, or it has expired (after 90 days), it builds one in a separate job. Later syncs of the same commit reuse it.

To force a new build, run **Build swoopmist Binary** manually on the branch. The next sync uses the newest one.

## CloudKit Considerations

### Development vs Production

This workflow currently uses the **development** CloudKit environment:
- Changes don't affect production data
- Free API calls for public database
- Ideal for testing and demos
- Uses the same S2S key as production (environment is selected via `CLOUDKIT_ENVIRONMENT`)

**Switching to Production** (when ready):

Simply change the environment variable in `.github/workflows/cloudkit-sync-dev.yml`:

```yaml
- name: Run CloudKit sync
  env:
    CLOUDKIT_KEY_ID: ${{ secrets.CLOUDKIT_KEY_ID }}
    CLOUDKIT_PRIVATE_KEY: ${{ secrets.CLOUDKIT_PRIVATE_KEY }}
    CLOUDKIT_ENVIRONMENT: production  # ← Change from 'development' to 'production'
    CLOUDKIT_CONTAINER_ID: iCloud.com.brightdigit.Swoop
```

**Important**: The same key works for both environments. The environment parameter tells CloudKit which database to use.

**Recommended Approach**: Create a separate workflow file (e.g., `cloudkit-sync-production.yml`) for production syncs with manual trigger only (`workflow_dispatch`). This prevents accidental production changes and allows you to test workflow modifications in development first.

### Data Sources

The sync fetches from these sources (with default fetch intervals):
- **ipsw.me** (12 hours) - macOS restore images
- **TheAppleWiki** (12 hours) - macOS restore images
- **Apple MESU** (1 hour) - macOS restore images signing status
- **Mr. Macintosh** (12 hours) - macOS restore images
- **xcodereleases.com** (12 hours) - Xcode versions
- **swiftversion.net** (12 hours) - Swift versions

The workflow respects these intervals to avoid overwhelming data sources.

## Advanced Configuration

### Changing Sync Frequency

Edit `.github/workflows/cloudkit-sync-dev.yml`:

```yaml
schedule:
  - cron: '0 0 * * *'  # Once daily at midnight UTC
  - cron: '0 */6 * * *'  # Every 6 hours
  - cron: '0 0 * * 0'  # Weekly on Sundays
```

### Changing CloudKit Environment

The workflow uses the `CLOUDKIT_ENVIRONMENT` environment variable:

```yaml
env:
  CLOUDKIT_ENVIRONMENT: development  # or 'production'
```

Or override with environment variable:

```yaml
export CLOUDKIT_ENVIRONMENT=production
BIN_PATH=$(swift build -c release --show-bin-path)
"$BIN_PATH/swoopmist" sync --verbose
```

**Valid values**: `development`, `production` (case-insensitive)

### Sync Specific Record Types Only

Add flags to the sync command in the workflow:

```yaml
BIN_PATH=$(swift build -c release --show-bin-path)
"$BIN_PATH/swoopmist" sync \
  --verbose \
  --restore-images-only  # Or --xcode-only, --swift-only, --runtimes-only
```

### Force Fetch (Ignore Intervals)

Add `--force` flag to bypass fetch throttling:

```yaml
BIN_PATH=$(swift build -c release --show-bin-path)
"$BIN_PATH/swoopmist" sync \
  --verbose \
  --force  # Fetch fresh data regardless of intervals
```

**Warning:** This increases load on external data sources and may trigger rate limits.

## Questions or Issues?

- Review project documentation: [CLAUDE.md](../CLAUDE.md)
- Check S2S authentication details: [.claude/s2s-auth-details.md](../.claude/s2s-auth-details.md)
- File an issue: https://github.com/brightdigit/SwoopMistKit/issues
