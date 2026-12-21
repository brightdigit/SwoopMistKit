# CloudKit Access Setup: CI Account and `Syncer` Role

This runbook sets up who may write to the public database of `iCloud.com.brightdigit.Swoop`. Follow it once for Development, then once for Production.

## The model

| Role | Grant on every record type | Who has it |
| --- | --- | --- |
| `_world` | `READ` | Anyone, signed in or not |
| `_icloud` | `READ` | Any signed-in iCloud user |
| `_creator` | `READ, CREATE, WRITE` | The account that created a record |
| `Syncer` | `READ, CREATE, WRITE` | The CI account only, assigned by hand in each environment |

Requests signed with a Server-to-Server key act as the Apple ID that created the key. That Apple ID becomes the creator of every record the key saves.

Use a **dedicated CI Apple ID** for the keys, not a personal account. BrightDigit uses its `ci@` team address. Its effects:

- Ownership and the `Syncer` role don't depend on any one person.
- Keys can be rotated without touching anyone's personal account.

A record's creator never changes, so set this up before the first Production sync.

Role assignments are stored in the `roles` field of each `Users` record. They don't deploy with the schema, so assign the role separately in Development and in Production. User record names can differ between environments.

If a key's account doesn't have `Syncer`, then `swoopmist sync` and `delete-runtimes` print:

```text
🔒 CloudKit denied N save operation(s) with ACCESS_DENIED. The Server-to-Server key's account needs the "Syncer" security role in this environment.
```

## 1. Prepare the CI Apple ID (once)

1. Create the Apple ID for the CI address if it doesn't exist.
   - Turn on two-factor authentication.
   - Store the credentials in the team password manager.
2. In App Store Connect, go to **Users and Access** and invite the CI Apple ID to the developer team. Give it a role that can open the CloudKit Console and create keys (Admin, or a Developer role with CloudKit access).
3. Sign in to <https://icloud.developer.apple.com> as the CI Apple ID. Confirm that `iCloud.com.brightdigit.Swoop` is listed.

## 2. Create the Server-to-Server keys

Do these steps while signed in to the CloudKit Console as the CI Apple ID.

1. Create one key pair for Development and one for Production. Keeping them separate means a leaked Development key can't write to Production.

   ```bash
   openssl ecparam -name prime256v1 -genkey -noout -out swoop-ci-development.pem
   openssl ec -in swoop-ci-development.pem -pubout   # paste this public key
   openssl ecparam -name prime256v1 -genkey -noout -out swoop-ci-production.pem
   openssl ec -in swoop-ci-production.pem -pubout
   ```

2. Register each key:
   - Open the container's **Tokens & Keys** and choose **Server-to-Server Keys** → **+**.
   - Name them `swoopmist-ci-development` and `swoopmist-ci-production`.
   - Paste the public key and save.
   - Note each **Key ID**.
3. Add the GitHub secrets:
   - **Repository secrets** `CLOUDKIT_KEY_ID` and `CLOUDKIT_PRIVATE_KEY`: the Development key ID and the full PEM contents (#53).
   - **`production` environment secrets** `CLOUDKIT_KEY_ID_PROD` and `CLOUDKIT_PRIVATE_KEY_PROD`: the Production key ID and PEM contents (#66).
4. Delete the local `.pem` files after the secrets are saved, or move them into the password manager.

## 3. Development

1. **Import the schema.** This creates the `Syncer` role, makes `_icloud` read-only, and adds the `Users` index:

   ```bash
   xcrun cktool save-token --type management    # once
   CLOUDKIT_TEAM_ID=MLT7M394S7 CLOUDKIT_ENVIRONMENT=development Scripts/setup-cloudkit-schema.sh
   ```

2. **Make the CI account show up.** Run one sync with the Development CI key. Without the role, every write is denied, so this sync changes no data.

   ```bash
   export CLOUDKIT_KEY_ID=<development key id>
   export CLOUDKIT_PRIVATE_KEY_PATH=swoop-ci-development.pem
   export CLOUDKIT_ENVIRONMENT=development
   .build/debug/swoopmist sync --xcode-only --verbose   # expect the 🔒 ACCESS_DENIED hint
   ```

   You can also dispatch **Scheduled CloudKit Sync (Development)** once the secrets are set.
3. **Find the CI account's user record.**
   - In the CloudKit Console, go to **Development** → **Records** → **Public Database** → record type **Users**.
   - Query, sorted by **Created**, newest first.
   - The CI account's record is the newest one, created around the time of step 2. It is not the record of whoever made the earlier personal-key syncs.
   - Note its record name (`_…`).
   - If no new `Users` record appeared, stop. Report it on brightdigit/Stewed#111 before going further, because the role model doesn't apply to this key.
4. **Assign the role.**
   - Open that `Users` record.
   - Add `Syncer` to its roles, either by editing the `roles` field or under **Security Roles**, depending on the Console version.
   - Save.
5. **Confirm writes work.** Run `swoopmist sync --verbose` again with the CI key.
   - Expect no 🔒 hint and no failed operations.
   - Open an updated record. **Modified … by** should show the CI account's record name.
6. **Confirm CREATE specifically.** Existing records are updated, so this step is what proves the role grants `CREATE`:

   ```bash
   .build/debug/swoopmist delete-runtimes --confirm-delete
   .build/debug/swoopmist sync --runtimes-only --verbose
   ```

   The recreated `SimulatorRuntime` records should show **Created … by** the CI account. This also resets the runtimes for the `sdkBuildNumbers` list field (#58).
7. **Control test.**
   - Remove `Syncer` from the CI account and repeat step 6. It must fail with the 🔒 hint.
   - Restore the role and run step 6 again.
   - If step 6 succeeds without the role, stop and report on brightdigit/Stewed#111.
8. **Confirm other users can only read.**
   - Choose **Act As iCloud User** and sign in with an Apple ID that is *not* on the team and doesn't have `Syncer`.
   - Try to create an `XcodeVersion` record. It must be refused.
   - Queries must still return records.
9. Dispatch **Scheduled CloudKit Sync (Development)** and confirm it's green. This closes #53.
10. Revoke any personal Server-to-Server keys on the container. Records they created stay owned by that account, which is harmless, because `Syncer` can still update them.

## 4. Production (#54)

1. **Deploy the schema.** In the CloudKit Console, use **Deploy Schema Changes…** from Development to Production. Check that the Production schema shows the `Syncer` role and the `Users` indexes.
2. **Make the CI account show up in Production.** Dispatch **Scheduled CloudKit Sync (Production)**, or run locally with the Production key and `CLOUDKIT_ENVIRONMENT=production`. Expect the 🔒 hint; nothing is written.
3. **Find and assign.**
   - In **Production** → **Records** → **Public Database** → **Users**, sorted by **Created**, find the newest record.
   - Add `Syncer` to it.
   - Don't reuse the Development record name.
4. **First Production sync.** Dispatch the Production sync again. Confirm:
   - It's green, with no 🔒 hint.
   - Records exist for `RestoreImage`, `XcodeVersion`, `SwiftVersion`, `SDKVersion` and `SimulatorRuntime`.
   - A sample record shows **Created … by** the CI account.
5. **Repeat the read-only check (3.8) in Production.**
6. **Turn on automation:**
   - Add the `CLOUDKIT_MANAGEMENT_TOKEN` secret and the `CLOUDKIT_TEAM_ID` variable, then dispatch the schema drift check (#56).
   - Merge the PR that enables the daily Production schedule (#55).

## Rotating a key

1. Signed in as the CI Apple ID, add a new key in **Tokens & Keys**.
2. Update the matching GitHub secrets.
3. Dispatch the sync, then revoke the old key.

The role belongs to the account, not the key, so you don't need to assign it again.
