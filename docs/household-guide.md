# Household setup guide

[Project home](../README.md) · [Quick start](quick-start.md) · [Full user guide](user-guide.md)

## What household mode does

A household lets you and the people you live with use one shopping list, plan occasions and see which gifts or tasks are already handled. Each phone keeps a local copy for offline use. Sync sends shared changes to a private GitHub data repository and brings changes from other phones back down.

Each person uses their own GitHub account. One person owns the private data repository and invites the others. Create a dedicated repository for the household and keep it separate from the Remember You source project.

## 1. Create the household on the owner’s phone

1. Choose **Get started → With my household**. If you already use the app, go to **More → Settings → Personal mode → Open household**.
2. Tap **Create a private repository** and give it a name you’ll recognise, such as `family-plans`.
3. Enter your GitHub access token and tap **Create private repository**. The app checks your account, creates the private repository and fills in the household address.
4. During onboarding, leave **Use this token for the first sync** selected to reuse it for that sync. Choose **Set up a new household**, add any starter people and occasions, and go to Home.
5. Open **More → Settings → Sync & backup** to check the last successful sync. If you switched from Settings or skipped the first sync, tap **Sync now** and enter a token that can access the repository.

| Choose a household | Create a private repository | Check the last sync |
| :---: | :---: | :---: |
| <img src="screenshots/household-setup.png" width="220" alt="Household setup with options to create a private repository or join one"> | <img src="screenshots/household-create.png" width="220" alt="Repository creation for the fictional family-plans repository with the token field blank"> | <img src="screenshots/household-sync.png" width="220" alt="Sync and backup status after a successful household sync"> |

### Get your own access token

Expand **How do I get an access token?** in the app for the link and prompts. On GitHub, sign in with your own account, name a classic personal access token, choose an expiry and select the **repo** scope. Generate it, copy it and paste it into the app when prompted. Keep it private. A classic token with **repo** scope can access other repositories that your GitHub account can access, and you can revoke it in GitHub settings. [GitHub’s personal access token instructions](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens).

## 2. Invite a member from the owner’s phone

1. Go to **More → Settings → Household settings → Invite a household member**.
2. Choose **Invite with GitHub username**. Enter the other person’s username and your own access token. Tap **Send invitation**. GitHub gives the other person write access when they accept, so their phone can sync edits.
3. Tap **Copy joining instructions** and send the copied text. It contains the GitHub acceptance link and the household address. **Copy address only** copies just the owner/repository address.
4. If the in-app invitation fails, tap **Open GitHub Collaborators** on the same screen to manage access on GitHub.

<img src="screenshots/household-invite.png" width="238" alt="Invite dialog for fictional member jordan-demo with an empty access token field">

## 3. Join from the second phone

1. Sign in to GitHub as the invited person and open the invitation link. Tap **Accept invitation**.
2. In Remember You, choose **Get started → With my household**, or switch from personal mode in Settings. Paste the invitation link or the owner/repository address.
3. Choose **Join an existing household**. Enter an access token from the invited person’s GitHub account and tap **Sync now**.
4. Open Home or Shopping. If shared records haven’t appeared, sync the owner’s phone first and then sync the second phone again.

| Enter the household address | See the shared plans |
| :---: | :---: |
| <img src="screenshots/household-join.png" width="238" alt="Setup with the example household invitation link"> | <img src="screenshots/household-synced.png" width="238" alt="Second phone showing the fictional household’s shared plans"> |

## What syncs

| Records | Where they go |
| --- | --- |
| Household people, occasions, shopping and shared gifts or Life Admin | Local household workspace and the private GitHub data repository |
| Household tasks and wishes with **Share with household** enabled | Local household workspace and the private GitHub data repository |
| Gifts marked **Private surprise**, private Life Admin, private wishes, Catch Up and Recommendations | The device where they were added |
| Personal mode records | Your separate personal workspace |
| GitHub access token | Device memory for the current operation or active auto-sync session |

Remember You checks that a household repository is private before syncing. People with repository access can read the shared records and their earlier versions on GitHub. The app sends shared records over HTTPS and stores them in readable form in the private repository. Tokens stay in memory and are excluded from sync and backup files.

Set **Private surprise** before saving a gift for someone who has household access. Switching a previously shared gift to private removes it from the active shared list at the next sync. Earlier repository history may still contain it.

### Shared tasks and wishes

Turn on **Task List** or **Wish List** in **More → Optional lists** on each phone that should show the list. Sync to bring over shared records. If you assign a task, other members can see the task. The assignee gets assignment and due-date alerts after syncing on Android with phone reminders on. Shared wishes appear alongside your own wishes.

| Assigned tasks | Shared wish list |
| :---: | :---: |
| <img src="screenshots/household-tasks.png" width="238" alt="Fictional household members assigned to sample tasks"> | <img src="screenshots/household-wishes.png" width="238" alt="Fictional household member’s shared gift wish"> |

## Sync day to day

Tap **More → Settings → Sync & backup → Sync now** for an immediate update. At the token prompt, select **Keep syncing while this household is open** to check for changes while the workspace is open and the app is in the foreground. Leaving the workspace ends that session. You can still make changes while offline and sync them when you reconnect.

**Leave household** switches workspaces. You can reopen the same household on that device and access its offline records. On a new phone, use **Restore from GitHub** or join the same household again for synced data. Private records remain on the device where you added them.

## If something goes wrong

- **Can’t open the repository.** Check that the invitation was accepted by the same account that created the token. Check the token’s expiry and the household address.
- **Repository rejected.** Check that it’s private and active. If you created it manually, initialise it with a README and confirm it’s the dedicated household data repository.
- **A record is missing.** Check both phones use the same address, the record is shared and the list is enabled. Sync the sending phone before the receiving phone.
- **Someone leaves the household.** Remove their access in GitHub Collaborators to stop future GitHub sync. Records already synced to their phone can remain there.

The household walkthrough uses fictional accounts and example records.
