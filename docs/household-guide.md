# Household setup guide

[Project home](../README.md) · [Quick start](quick-start.md) · [Full user guide](user-guide.md)

## What household mode does

A household lets you and the people you live with use one shopping list, plan occasions and see which gifts or tasks are already handled. Each phone keeps a local copy for offline use. Sync sends shared changes to a private GitHub data repository and brings changes from other phones back down.

Each person uses their own GitHub account. One person owns the private data repository and invites the others. Create a dedicated repository for the household and keep it separate from the Remember You source project.

## 1. Create the household on the owner’s phone

The simplest setup uses a private repository you make on GitHub and a token that can only reach that one repository.

1. On GitHub, [create a private repository](https://github.com/new?name=remember-you-household&visibility=private) for the household. Tick **Add a README**.
2. Make a fine-grained token for it. In the app, expand **How do I get an access token?** and tap **Open GitHub with the token filled in**. The name, a year’s expiry and **Contents: Read and write** are already set. Under **Repository access**, choose **Only select repositories** and pick the household repository. Tap **Generate token** and copy it.
3. In Remember You, tap **Get started**, then **Got a code in a message, or starting a new household?**. The app shows these steps with a button for each GitHub page. Already set up on your own? Go to **Settings → Personal mode → Open household** instead, and choose **Copy them in** to bring your people, occasions, gifts, Life Admin, tasks and shopping list into the household. Enter the repository’s address, such as `your-name/remember-you-household`, and choose **Set up a new household**.
4. When the app asks for a token, paste it and leave **Remember this token on this phone** ticked. The token is saved encrypted on the phone, and never synced or put in a backup. From then on the household syncs when you open it and keeps syncing while it’s open, without asking.

You can also tap **Create a private repository** in the app. That needs a classic token with the **repo** box ticked, because a fine-grained token for one repository can’t make new ones. A classic token can reach every repository your account can, so keep it private and revoke it on GitHub when you’re done.

To stop the phone remembering the token, open **Household settings** and tap **Forget** next to **GitHub token saved**, or use **Forget saved token** in **Sync & backup**. If GitHub stops accepting a saved token, for example when it expires, the app forgets it and asks for a new one.

| Choose a household | Create a private repository | Check the last sync |
| :---: | :---: | :---: |
| <img src="screenshots/household-setup.png" width="220" alt="Household setup with options to create a private repository or join one"> | <img src="screenshots/household-create.png" width="220" alt="Repository creation for the fictional family-plans repository with the token field blank"> | <img src="screenshots/household-sync.png" width="220" alt="Sync and backup status after a successful household sync"> |

## 2. Invite your partner

### With a household code (easiest)

Your partner doesn’t need a GitHub account.

1. Go to **Settings → Household → Invite a household member**. If this phone doesn’t have a fine-grained token saved, the app asks for one and checks it can open the household repository first. A classic token is never put in a code.
2. Sitting together? Tap **Show QR code**. On their phone, they tap **Get started → Scan their household code** and point the camera at it. Already using the app? **Settings → Personal mode → Open household → Scan a household code**.
3. Not together? Tap **Copy household code** and send it in a private message. They tap **Get started → Got a code in a message**, paste the whole message and tap **Join an existing household**.
4. They pick the name the household should call them, such as when a task is assigned to them. The code is saved encrypted on their phone, and the household syncs straight away.

The code holds your token, so anyone with it can see and change your shared household data. Only send it to people in your household. To stop access, delete the token on GitHub under **Settings → Developer settings → Fine-grained tokens**. That stops every phone using it, including yours, so make a new token and send a new code to the people who should keep access.

### With their own GitHub account

1. Go to **Settings → Household → Invite a household member** and tap **Invite with GitHub username**. Enter their username and a token that can manage access to the repository. GitHub gives them write access when they accept.
2. Tap **Copy joining instructions** and send the text. It has the GitHub acceptance link and the household address.
3. They accept the invitation on GitHub, then in Remember You paste the link or address and tap **Join an existing household**.
4. They need a **classic** token with **repo** ticked. GitHub doesn’t let fine-grained tokens reach a repository someone else owns.

<img src="screenshots/household-invite.png" width="238" alt="Invite dialog for fictional member jordan-demo with an empty access token field">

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
| GitHub access token or household code | Encrypted on the phone when you tick **Remember this token on this phone**, otherwise only in memory while you sync. Never synced or put in a backup |
| Household member names | `remember-you-members.json` in the private repository, so tasks can be assigned to people who joined with a code |

Remember You checks that a household repository is private before syncing. People with repository access can read the shared records and their earlier versions on GitHub. The app sends shared records over HTTPS and stores them in readable form in the private repository. Tokens are excluded from sync and backup files.

Set **Private surprise** before saving a gift for someone who has household access. Switching a previously shared gift to private removes it from the active shared list at the next sync. Earlier repository history may still contain it.

### Shared tasks and wishes

Turn on **Task List** or **Wish List** in **Lists** (tap the gear) on each phone that should show the list. Sync to bring over shared records. If you assign a task, other members can see the task. The assignee gets assignment and due-date alerts after syncing on Android with phone reminders on. Shared wishes appear alongside your own wishes.

| Assigned tasks | Shared wish list |
| :---: | :---: |
| <img src="screenshots/household-tasks.png" width="238" alt="Fictional household members assigned to sample tasks"> | <img src="screenshots/household-wishes.png" width="238" alt="Fictional household member’s shared gift wish"> |

## Sync day to day

Tap **Settings → Sync & backup → Sync now** for an immediate update. With a saved token, the household syncs when you open it and every minute while it’s open and the app is in the foreground. Without one, the token prompt offers **Keep syncing while this household is open** for that session. Leaving the workspace ends that session. You can still make changes while offline and sync them when you reconnect.

**Leave household** switches workspaces. You can reopen the same household on that device and access its offline records. On a new phone, use **Restore from GitHub** or join the same household again for synced data. Private records remain on the device where you added them.

## If something goes wrong

- **Can’t open the repository.** For a fine-grained token, check that the household repository is picked under **Repository access** and that **Contents** is **Read and write**. If you joined someone else’s repository with your own account, use a classic token instead. Check the token’s expiry and the household address.
- **A household code doesn’t work.** Ask for a new code. The token inside it may have expired or been deleted.
- **Repository rejected.** Check that it’s private and active. If you created it manually, initialise it with a README and confirm it’s the dedicated household data repository.
- **A record is missing.** Check both phones use the same address, the record is shared and the list is enabled. Sync the sending phone before the receiving phone.
- **Someone leaves the household.** Remove their access in GitHub Collaborators to stop future GitHub sync. Records already synced to their phone can remain there.

The household walkthrough uses fictional accounts and example records.
