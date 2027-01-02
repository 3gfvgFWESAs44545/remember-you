# Household setup guide

[Project home](../README.md) · [Quick start](quick-start.md) · [Full user guide](user-guide.md)

## What household mode does

A household lets you and the people you live with use one shopping list, plan occasions and see which gifts or tasks are already handled. Each phone keeps a local copy for offline use. Sync sends shared changes to a private GitHub data repository and brings changes from other phones back down.

Only the person starting the household needs a GitHub account. They make a private repository and a token that opens just that repository. Everyone else joins with a household code, so they don’t need GitHub at all.

## 1. Start the household on the owner’s phone

In Remember You, tap **Get started**, then **Got a code in a message, or starting a new household?**, then **Start a new household**. Already set up on your own? Go to **Settings → Personal mode → Open household → Start a new household** instead, and choose **Move them in** afterwards to bring your people, occasions, gifts, Life Admin, tasks and shopping list with you. **Decide later** leaves them until Home asks you.

The app then goes one step per screen. Do each one, then tap the button at the bottom:

1. **Start a household.** What a household is and what you’ll do.
2. **Sign in to GitHub.** Buttons open GitHub’s sign-in and sign-up pages in your browser. You don’t need the GitHub app.
3. **Make a private repository.** The button opens GitHub with the name `remember-you-household` filled in and **Private** chosen. Turn on **Add README**, then tap **Create repository**. GitHub can’t save into a completely empty repository. If you forget the README, the app adds one when it checks your token, or tells you how.
4. **What’s its address?** Type it as `your-name/remember-you-household`, or paste the page’s link.
5. **Make a token for it.** The button opens GitHub’s token form with the name, a one-year expiry and **Contents: Read and write** filled in. Under **Repository access**, choose **Only select repositories** and pick your household repository. Tap **Generate token**, confirm, and copy it. GitHub only shows it once.
6. **Paste your token**, and the name your household should call you. The app checks the token opens the repository, then saves it encrypted on this phone. It’s never synced or put in a backup.
7. **Your household is ready.**

From then on the household syncs when you open it and keeps syncing while it’s open. A cloud next to the gear on Home shows how it’s going: a tick when it’s up to date, and a crossed-out cloud if something went wrong. Tap it to sync straight away and see the details of any problem.

To stop the phone remembering the token, go to **Settings → Household** and tap **Forget** next to **GitHub token saved**. If GitHub stops accepting a saved token, for example when it expires, the app forgets it and asks for a new one.

## 2. Invite your partner

1. Go to **Settings → Household → Invite a household member**.
2. Sitting together? Tap **Show QR code**. On their phone, they tap **Get started → Scan their household code** and point the camera at it. Already using the app? **Settings → Personal mode → Open household → Scan a household code**.
3. Not together? Tap **Copy household code** and send it in a private message. They tap **Get started → Got a code in a message**, paste the whole message and tap **Join**.
4. They pick the name the household should call them, such as when a task is assigned to them. The code is saved encrypted on their phone, and the household syncs straight away.

The code holds your token, so anyone with it can see and change your shared household data. Only send it to people in your household. To stop access, delete the token on GitHub under **Settings → Developer settings → Fine-grained tokens**. That stops every phone using it, including yours, so make a new token and send a new code to the people who should keep access.

## 3. Add yourselves

The first time a phone syncs, it asks for your name and birthday and puts you on the household’s **People** list. Everyone who joins does the same, so you each get reminded about the other’s birthday. If someone had already added you, tap your face at the top so you aren’t listed twice. Closed it by mistake? Home keeps a card, **Add yourself to your household**, until it’s done. Phones already in a household are asked too, after updating.

Open yourself in **People** to say what you’re into. Put what you’d like on your **[Wish List](user-guide.md#wish-list)**, from your page or from **More**. The others see your wishes on your page and on their own Wish List, and can tap **+** to add one to their gifts. You won’t know they have. When there’s still a present to buy you for Christmas, your birthday or another occasion, its plan has a **Check out … Wish List** box that opens your wishes and adds one straight to that plan.

| About you | Your page | What your partner sees | On an occasion |
| :---: | :---: | :---: | :---: |
| <img src="screenshots/about-you.png" width="176" alt="A name, birthday and interests for a fictional household member"> | <img src="screenshots/your-page.png" width="176" alt="Your own page, with your birthday, interests and Wish List, and a note that plans for you are hidden"> | <img src="screenshots/member-ideas.png" width="176" alt="A partner’s Wish List, with one wish already in your gifts"> | <img src="screenshots/occasion-wish-list.png" width="176" alt="A sample Christmas plan with a box pointing to a partner’s Wish List"> |

**Surprises stay secret.** Gifts, birthday plans and automatic gift tasks for someone in the household stay on the phone that added them. They’re never synced, and can’t be shared by mistake. A task about someone in the household has a **Keep it from…** switch, which starts on. As they’re only on one phone, two people buying for the same person can’t see each other’s plans.

Anything you shared about someone before they added themselves is hidden on their phone. Earlier copies stay in the private repository’s history on GitHub.

## What syncs

| Records | Where they go |
| --- | --- |
| Household people, including members’ birthdays and interests, occasions, shopping and shared gifts or Life Admin | Local household workspace and the private GitHub data repository |
| Household tasks and wishes with **Share with household** enabled | Local household workspace and the private GitHub data repository |
| Gifts marked **Private surprise**, anything planned for a household member, private Life Admin, private wishes, catch-ups and Recommendations | The device where they were added |
| Personal mode records | Your separate personal workspace |
| GitHub access token or household code | Encrypted on the phone when you tick **Remember this token on this phone**, otherwise only in memory while you sync. Never synced or put in a backup |
| Household member names | `remember-you-members.json` in the private repository, so tasks can be assigned to people who joined with a code |
| The app version each member uses | `remember-you-versions.json` in the private repository, so everyone can see who still needs to update |

Remember You checks that a household repository is private before syncing. People with repository access can read the shared records and their earlier versions on GitHub. The app sends shared records over HTTPS and stores them in readable form in the private repository. Tokens are excluded from sync and backup files.

Set **Private surprise** before saving a gift for someone who has household access. Switching a previously shared gift to private removes it from the active shared list at the next sync. Earlier repository history may still contain it.

### Shared tasks and wishes

Open **More**, tap **⋯ → Choose lists** and turn on **Tasks** on each phone that should show the list. **Wish List** is already on in a household. Sync to bring over shared records. If you assign a task, other members can see the task. The assignee gets assignment and due-date alerts after syncing on Android with phone reminders on. You’re only told about tasks other people give you, not ones you give yourself. Shared wishes appear below your own, under each person’s name.

The checklists on occasions, birthdays and Life Admin can be shared out too. Tap **Anyone** under a task and choose who’s doing it. They get an alert that opens the plan, and the task stays theirs when the occasion or renewal comes round again. A Life Admin item needs its **Visibility** set to **Household** first. A household member’s own birthday plan can’t be shared out, because it stays on your phone as a surprise for them.

| Assigned tasks | Shared wish list |
| :---: | :---: |
| <img src="screenshots/household-tasks.png" width="238" alt="Fictional household members assigned to sample tasks"> | <img src="screenshots/household-wishes.png" width="238" alt="Fictional household member’s shared gift wish"> |

## Sync day to day

Tap **Settings → Household → Sync now** for an immediate update. With a saved token, the household syncs when you open it and every minute while it’s open and the app is in the foreground. Without one, the token prompt offers **Keep syncing while this household is open** for that session. Leaving the workspace ends that session. You can still make changes while offline and sync them when you reconnect.

**Leave household** switches workspaces. You can reopen the same household on that device and access its offline records. On a new phone, use **Restore from GitHub** or join the same household again for synced data. Private records remain on the device where you added them.

## Keep everyone on the same version

The shared data has its own version number, called the data version. It only goes up when an app update changes what a household shares, so most updates lock nobody out. When it does go up, the owner, the members and the shared data all have to be on the same one:

- **The owner updates first.** The shared data moves up the next time the owner’s phone syncs. Anyone behind sees **Time to update** and can’t open the household until they do.
- **A member updates first.** They see **Your household needs to update**, with who to ask. Their phone leaves the shared data alone until the owner has updated and opened the app. Then they tap **Check again**.

Anything already on a locked phone stays there and syncs once everyone matches. Personal mode is never locked.

| A member who’s behind | Who’s up to date |
| :---: | :---: |
| <img src="screenshots/household-locked.png" width="238" alt="Time to update, with a button to get the update"> | <img src="screenshots/household-settings.png" width="238" alt="Household settings with a tick beside each member on the right version"> |

The owner is whoever started the household. If the app doesn’t recognise you, for example because you rejoined under another name, tap **I started this household**.

**Settings → Household** shows the household’s data version under **Who’s up to date**, with a tick next to each member whose app is on the right one. It updates when the household syncs. Someone who hasn’t opened the household since this was added shows a clock.

## Lists from before the household

If you used the app on your own first, your personal lists are separate from the household and the rest of the app doesn’t show them. So that nothing is left behind, Home says **You still have old lists on this phone** once the household has synced. Tap it to see what the household doesn’t have:

- **Move into the household** adds what’s ticked and clears the old lists. Anything the household already has isn’t added twice. The app checks with you before deleting what you didn’t tick.
- **Delete them all** clears the old lists and leaves the household as it is.
- **Keep them separate** leaves them alone and stops Home asking. You’re still reminded about anything only they have. Find them again in **Settings → Household → Your personal lists**.

Private things you move in, such as gifts marked **Private surprise**, stay on this phone. They aren’t synced, and phone backups only cover personal lists.

## If something goes wrong

- **Can’t open the repository.** For a fine-grained token, check that the household repository is picked under **Repository access** and that **Contents** is **Read and write**. Check the token’s expiry and the household address.
- **This repository is empty.** On GitHub, open the repository, tap **Add a README**, then **Commit changes**, and tap the cloud on Home to try again.
- **A household code doesn’t work.** Ask for a new code. The token inside it may have expired or been deleted.
- **Repository rejected.** Check that it’s private and active. If you created it manually, initialise it with a README and confirm it’s the dedicated household data repository.
- **This household uses a different data format.** The household has moved to a newer data version. Builds up to 1.0.3 dev.4 show this message instead of **Time to update**. Install the latest version.
- **A record is missing.** Check both phones use the same address, the record is shared and the list is enabled. Sync the sending phone before the receiving phone.
- **Someone leaves the household.** Delete the token on GitHub, make a new one and send a new code to the people who are staying, as in [Invite your partner](#2-invite-your-partner). If they use their own GitHub account, remove them under **Settings → Collaborators** in the household repository. Records already synced to their phone can stay there.

The household walkthrough uses fictional accounts and example records.
