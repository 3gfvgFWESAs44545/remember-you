# Household setup guide

[Project home](../README.md) · [Quick start](quick-start.md) · [Full user guide](user-guide.md)

## Why use household mode?

Use it when you and a partner or family member want to plan on separate phones. You can share a shopping list, check the same occasion checklist and see which gifts have already been bought. Each device keeps a local copy, so you can work offline. Sync brings shared changes from each phone together through a private GitHub data repository.

Each member needs their own GitHub account. One person owns the household repository and invites everyone else. Keep it separate from the Remember You source repository and from personal projects.

<img src="screenshots/household-setup.png" width="290" alt="Household setup explains syncing and repository privacy">

## 1. Create the household on the owner’s phone

1. Open Remember You and choose **Get started → With my household**. If you’ve already set up personal mode, open **More → Settings → Personal mode → Open household**.
2. Tap **Create a private repository**. Name it something you’ll recognise, such as remember-you-household.
3. Enter your own GitHub access token. Expand **How do I get an access token?** for a direct link and instructions.
4. During onboarding, leave **Use this token for the first sync** selected if you want Remember You to reuse your token for that one sync. Tap **Create private repository**. The app fills in the household address.
5. Choose **Set up a new household**, add any people and occasions you want, and go to Home. If you started from Settings, open the household and use **Sync now**. You can also sync manually later from **More → Settings → Sync & backup**.
6. In **Household settings**, look for **Private at last sync** and the last sync time. If the automatic first sync needs a different token, use the sync prompt to enter one with access to the repository’s contents.

<img src="screenshots/household-create.png" width="290" alt="Create a private repository and optionally reuse the token for first sync">

### Create your own GitHub token

The app directs you to GitHub’s token form. Sign in to your own GitHub account, name the classic token, choose an expiry, select **repo**, and generate it. Copy it when GitHub displays it and paste it into Remember You when prompted. Keep it private.

A classic token with **repo** scope can access other repositories your account can access. GitHub documents limits on fine-grained tokens for repository collaborators. GitHub also lets you revoke tokens in your own account settings. [GitHub’s token instructions](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)

## 2. Invite a member from the app

1. On the owner’s phone, open **More → Settings → Household settings → Invite a household member**.
2. Tap **Invite with GitHub username**. Enter the other person’s username and your GitHub access token, then tap **Send invitation**. The recipient gets write access after accepting, so they can sync their own changes.
3. Tap **Copy joining instructions** and send the copied text to your partner. It includes the GitHub acceptance link and the household address. **Copy address only** copies the short address.
4. If the app’s invitation request fails, use **Open GitHub Collaborators** on the same screen to manage access on GitHub.

<img src="screenshots/household-invite.png" width="290" alt="Invite someone in Remember You with their GitHub username">

## 3. Join from the second phone

1. Sign in to GitHub as the invited account and open the invitation link. Tap **Accept invitation**.
2. Open Remember You and choose **Get started → With my household**. Paste the GitHub invitation link or the short owner/repository address.
3. Tap **Join an existing household**, paste your own access token, and tap **Sync now**.
4. Look for the shared records on Home or Shopping. If they’re missing, have the owner sync first, then sync again on the second phone.

| Paste the invitation link | After the first sync |
| :---: | :---: |
| <img src="screenshots/household-join.png" width="270" alt="Paste the GitHub invitation link in setup"> | <img src="screenshots/household-synced.png" width="270" alt="The invited member sees a shared Christmas plan"> |

## What syncs and who can read it

| Data | Where it goes |
| --- | --- |
| Household shopping, people, occasions and shared planning records | Local household workspace and the private GitHub data repository |
| Gifts marked **Private surprise** and private Life Admin records | The device where they were added |
| Personal records | The separate personal workspace |
| Access token | Held in memory for the operation or active auto-sync session. The app does not save it to disk or include it in the sync file. |

Remember You checks that the repository is private before sync. The owner and other people with GitHub repository access can read shared records and their history on GitHub. Shared records are not end-to-end encrypted by Remember You. If you change a previously shared gift to private, the next sync removes it from the active shared list, but earlier GitHub history may still show it. Set **Private surprise** before saving gifts you want to keep secret.

## Sync day to day

Use **Sync now** for an immediate update. Select **Keep syncing while this household is open** at the token prompt if you want the app to check for updates while that workspace remains open and the app is in the foreground. Leaving the workspace ends the session. If the phone has no connection, work locally and sync when you reconnect.

**Leave household** switches you out of the workspace. The offline records remain available if you reopen it on the same device. On a new phone, **Restore from GitHub** or joining the same household reconnects shared data. Private local records do not travel with GitHub sync.

## Troubleshooting

- **GitHub can’t open the repository.** Confirm the invite was accepted while signed in to the invited account and the token came from that same account. Check the address and token expiry.
- **The repository is rejected.** Keep it private and active. If you created it manually, initialise it with a README. Use a separate data repository.
- **Another person’s changes haven’t appeared.** Check the address on both devices, confirm the record is shared, then sync the sending phone followed by the receiving phone.
- **A member leaves the household.** The owner can remove repository access in GitHub Collaborators. This stops future access through GitHub. Copies already synced to a device may remain there.
