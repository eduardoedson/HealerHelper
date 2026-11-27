<p align="center">
  <img src="images/logo.png" alt="HealerHelper logo" width="128">
</p>

<h1 align="center">HealerHelper</h1>

<p align="center">
  <b>Automatic chat announcements for healers in World of Warcraft Forever.</b><br>
  Low mana, low health, aggro, drinking, death and resurrection, with your own messages.
</p>

<p align="center">
  <img alt="Game" src="https://img.shields.io/badge/WoW-Forever%201.60.1-2b6cb0">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-green">
</p>

---

## Contents

- [Features](#features)
- [Installation](#installation)
- [Getting started](#getting-started)
- [The settings window](#the-settings-window)
- [Chat channels](#chat-channels)
- [Announcements](#announcements)
- [Custom messages](#custom-messages)
- [Message prefix](#message-prefix)
- [Profiles](#profiles)
- [Minimap button](#minimap-button)
- [Slash commands](#slash-commands)
- [How announcements are timed](#how-announcements-are-timed)
- [Troubleshooting](#troubleshooting)
- [Saved settings](#saved-settings)
- [Project structure](#project-structure)
- [Building a release](#building-a-release)
- [Changelog](#changelog)
- [License](#license)

---

## Features

| | |
|---|---|
| 📢 **Six announcements** | Aggro, three mana alerts, low health, drinking, death and resurrection |
| 💬 **Channel per situation** | Different chat channel in a party, in a raid and solo |
| ✏️ **Custom messages** | Your own text for every announcement, with `{pct}` and `{name}` tokens |
| 🧪 **Test button** | Preview any message in your own chat, without sending it |
| 🏰 **Instances only** | Optionally stay silent in the open world |
| 👥 **Profiles** | Account-wide profiles shared between your characters |
| 🛡️ **Anti-spam** | At least 3 seconds between messages, and each alert posts once |
| 🗺️ **Minimap button** | Works with round and square minimaps |

Example message:

```
Healer Helper: Mana at 25%.
```

---

## Installation

### With the CurseForge app

1. Open World of Warcraft in the CurseForge app and select your **Forever** installation.
2. Search for **HealerHelper Announcer** and install it.

### Manually

1. Download the latest zip.
2. Extract the `HealerHelper` folder into:
   ```
   World of Warcraft\_forever_\Interface\AddOns\
   ```
   Create the `Interface` and `AddOns` folders if they do not exist yet.
3. The folder must be named exactly `HealerHelper` and contain `HealerHelper.toc` directly inside it.
4. Start the game and make sure **HealerHelper** is checked in the AddOns list on the character select screen.

> [!NOTE]
> If you also have the older *Sit and Drink* or *Stand and Announce* addon installed, disable it to avoid duplicate messages.

---

## Getting started

1. Log in and open the settings with `/hh` or by clicking the minimap button.
2. Everything is turned on by default: messages go to **Party** chat in a party and **Raid** chat in a raid. Nothing is posted while you are solo.
3. Uncheck the announcements you do not want.
4. Adjust the percentages and messages if you like.

Settings are saved in the **Default** profile, which all your characters use unless you choose another one.

---

## The settings window

**Header**: addon name and version. Drag it to move the window. Press <kbd>Esc</kbd> or click **X** to close.

**General settings**

| Setting | What it does |
|---|---|
| **Announcements** | Master switch. When OFF nothing is posted. |
| **Only in dungeons and raids** | Nothing is posted in the open world. |
| **Prefix** | Text placed before every message. |
| **In a party / In a raid / Solo** | Chat channel for each situation. |
| **Profile, New, Delete** | Choose, create or delete a profile. |

**Announcement cards**: one card per announcement, with an on/off checkbox (active cards show a teal stripe), a percentage box for mana and health alerts, and a message box with **Save**, **Reset** and **Test**.

**Footer**: health and mana bars with the values HealerHelper is reading, plus a status line.

> [!TIP]
> Number and text boxes save when you press <kbd>Enter</kbd> or click outside the box. Press <kbd>Esc</kbd> inside a box to cancel the edit.

---

## Chat channels

HealerHelper picks the channel based on your current situation:

| Situation | Choices | Default |
|---|---|---|
| **In a party** | Party, Say, Yell | Party |
| **In a raid** | Raid, Party, Say, Yell | Raid |
| **Solo** | Off, Say, Yell | Off |

- **Party** in a raid posts to your raid subgroup.
- **Off** means nothing is posted in that situation.
- If the chosen channel cannot be used right now, announcements wait until it can.

> [!IMPORTANT]
> **Say** and **Yell** only work inside dungeons and raids. WoW blocks automatic Say and Yell messages from addons in the open world, so HealerHelper waits there instead of getting blocked.

### Only in dungeons and raids

When checked, HealerHelper posts nothing in the open world, in any channel. Off by default.

---

## Announcements

All announcements are on by default. Messages below are shown without the prefix.

| Announcement | Default message | When it posts |
|---|---|---|
| **Healer has aggro** | `I have aggro!` | An enemy has aggro on you, based on your own threat status. Once per aggro episode, at least 30 s apart. |
| **Mana alert 1, 2, 3** | `Mana at {pct}%.` | Your mana drops to 50%, 25% or 5% (editable). Only the lowest crossed alert is posted. |
| **Low health** | `Health at {pct}%!` | Your health drops to 25% (editable). |
| **Drinking** | `Drinking, please wait.` | You start drinking out of combat. Once per drink. |
| **Healer died** | `I am dead.` | You die. Once, until you are alive again. |
| **Resurrecting** | `Resurrecting {name}.` | You start resurrecting someone. Nothing is posted if the game hides the target. |

<details>
<summary><b>More details</b></summary>

- **Aggro** does not depend on your target or nameplates, and the enemy is not named.
- **Drinking** recognizes any item whose buff is called *Drink*, using the game's own translated name.
- While you are **dead**, all other announcements are paused.
- Percentages are whole numbers, rounded down.

</details>

---

## Custom messages

Every announcement has its own message box.

| Button | Action |
|---|---|
| **Save** | Saves the text. <kbd>Enter</kbd> also saves. |
| **Reset** | Restores the default message. Only active when the message was changed. |
| **Test** | Shows a preview in your own chat window, with the prefix and sample values. Nothing is sent to the group. |

### Tokens

| Token | Replaced by | Works in |
|---|---|---|
| `{pct}` | Current mana or health percentage | Mana alerts, Low health |
| `{name}` | Player you are resurrecting | Resurrecting |

Tokens that do not apply to a message are left as typed.

### Rules

- Up to 200 characters per message.
- The `|` character cannot be sent in chat and is replaced by a space.
- Line breaks and tabs are replaced by spaces.
- Saving an empty message restores the default.

### Examples

```
OOM soon! {pct}% mana left.
Low HP ({pct}%), please help!
Drinking, give me a moment.
Rezzing {name}, don't release!
```

---

## Message prefix

The prefix goes before every message, followed by a space. Default: **`Healer Helper:`**

```
Healer Helper: Mana at 25%.
```

Change it to anything up to 24 characters, for example `[Heal]` or `HH:`. Leave it empty to send messages without a prefix.

---

## Profiles

A profile holds all settings: master switch, channels, *Only in dungeons and raids*, prefix, announcements, thresholds and messages. Profiles are **shared by all characters** on your account, and each character remembers which one it uses.

| Action | Result |
|---|---|
| **Default** | Every character starts here. Changes apply to all characters using it. |
| **New** | Creates a copy of the current profile and switches to it. |
| **Select** | Switches to another profile. |
| **Delete** | Removes the current profile and switches to Default. Other characters that used it switch to Default at their next login. Default cannot be deleted. |

> [!NOTE]
> The minimap button position is saved per character, not per profile.

---

## Minimap button

- **Click** to open or close the settings.
- **Shift + drag** to move it around the minimap.
- Position is saved per character.
- Works with round and square minimaps and follows the minimap when other addons resize it.

---

## Slash commands

| Command | Action |
|---|---|
| `/hh` | Open or close the settings window |
| `/healerhelper` | Same as `/hh` |

---

## How announcements are timed

- Checks run twice per second while announcements are on.
- At least **3 seconds** between any two messages.
- Mana and health alerts post once, then wait until you recover **5 points** above the threshold. At least **30 seconds** between two warnings for the same alert.
- Aggro posts once per episode, at least 30 seconds apart.
- When several messages are waiting, the most important goes first:
  **death → low health → aggro → resurrection → mana → drinking**
- A waiting message is checked again right before sending. If it no longer applies, it is dropped.
- If WoW blocks a chat message, announcements pause for **60 seconds** and then resume automatically.

---

## Troubleshooting

| Status message | Meaning |
|---|---|
| *Announcements are turned off.* | The master switch is OFF. |
| *You are not in a group; solo announcements are off.* | You are solo and the Solo channel is Off. |
| *Waiting for a dungeon or raid; Only in dungeons and raids is on.* | You are in the open world with that option checked. |
| *Say and Yell only work from addons inside dungeons and raids.* | Your channel is Say or Yell and you are outside an instance. |
| *Announcement waiting for the 3-second chat interval.* | Normal. The message is sent a moment later. |
| *Mana unavailable* / *Health unavailable* | The game returned no readable value. Retries after combat. |
| *... Retrying in N seconds.* | WoW blocked a chat message. Resumes by itself, or turn Announcements off and on. |

**Nothing is posted?**

- [ ] Announcements is ON and the announcement's checkbox is on.
- [ ] The channel for your situation (party, raid or solo) is correct.
- [ ] *Only in dungeons and raids* is not stopping it.
- [ ] The character uses the profile you expect.
- [ ] Only one copy of the addon is installed and enabled.
- [ ] You ran `/reload` after updating the files.

If WoW ever blocks an action from HealerHelper, a line like `HealerHelper: WoW blocked FunctionName.` appears in chat. Please include it when reporting a bug.

> [!TIP]
> The minimap icon did not change after updating? Fully restart the game. `/reload` does not always load new textures.

---

## Saved settings

| Saved variable | Scope | Contents |
|---|---|---|
| `HealerHelperProfiles` | Account | All profiles and their settings |
| `HealerHelperDB` | Character | Profile in use and minimap button position |

Settings from earlier test builds are moved into a profile automatically the first time each character logs in.

To reset everything, exit the game and delete `HealerHelper.lua` from:

```
WTF\Account\<account>\SavedVariables\
WTF\Account\<account>\<realm>\<character>\SavedVariables\
```

---

## Project structure

```
HealerHelper/
├── HealerHelper.toc    Addon manifest (version lives here)
├── Core.lua            Settings, profiles, message queue, timing and chat sending
├── UI.lua              Settings window and slash commands
├── Minimap.lua         Minimap button
├── Signals.lua         Drinking, death and resurrection detection
├── Targeting.lua       Aggro detection based on threat status
├── ManaReader.lua      Reads your mana percentage
├── HealthReader.lua    Reads your health percentage
├── Safe.lua            Helpers for safely reading game values
├── Media/              Minimap icon
└── script/             Release tools (zip and CurseForge description)
```

---

## Building a release

1. Update `## Version:` in `HealerHelper.toc`.
2. Add a section for the new version at the top of the [Changelog](#changelog).
3. Run `script\build-zip.cmd`.

This creates, in `dist\`:

| File | Use |
|---|---|
| `HealerHelper-<version>.zip` | Upload to CurseForge |
| `curseforge-description.html` | Project description, with the full changelog |
| `curseforge-changelog-<version>.html` | Changelog field of the file upload |

To build from the installed game folder instead:

```
script\build-zip.cmd -Source "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\HealerHelper"
```

> [!TIP]
> In the CurseForge editor, click the **&lt;/&gt;** (source code) button and paste the HTML there.

---

## Changelog

### 0.1.1

- Fixed "HealerHelper has been blocked from an action only available to the Blizzard UI" when pressing Escape (SpellStopCasting and SpellStopTargeting were blocked).
- If WoW ever blocks an action from HealerHelper, the blocked function is now shown in chat to help with bug reports.
- New default prefix: `Healer Helper:`. Profiles still using an older default prefix are updated automatically.

### 0.1.0

- First version, based on the Stand and Announce (Healer) example.
- New name, icon and settings window.
- Chat channel per situation: in a party, in a raid and solo, with Party, Raid, Say, Yell and Off choices.
- Only in dungeons and raids option.
- Customizable messages with `{pct}` and `{name}` tokens, plus Test preview.
- Customizable prefix, `HealerHelper:` by default.
- Account-wide profiles.
- Automatic retry 60 seconds after WoW blocks a chat message.
- All announcements on by default.
- Minimap button stays in place on hover and supports square minimaps.
- Removed from the example: Mana recovered, Loss of control, Cooldown used and Cooldown ready.

---

## License

Released under the [MIT License](LICENSE).
Made by **Eduardo Alves** for World of Warcraft Forever.
