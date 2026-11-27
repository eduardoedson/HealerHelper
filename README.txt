HealerHelper 0.1.0
==================

HealerHelper is a World of Warcraft Forever addon for healers. It posts short
chat announcements to your group when something important happens to you:
low mana, low health, aggro, drinking, death and resurrection. Every message
can be customized, and settings can be shared between characters through
profiles.

Author: Eduardo Alves
Game version: World of Warcraft Forever (Interface 16001)


CONTENTS
--------
1. Installation
2. Getting started
3. The settings window
4. Chat channels
5. Only in dungeons and raids
6. Announcements
7. Custom messages
8. Message prefix
9. Profiles
10. Minimap button
11. Slash commands
12. How announcements are timed
13. Status messages and troubleshooting
14. Saved settings
15. Files
16. Changelog


1. INSTALLATION
---------------
1. Close World of Warcraft, or be ready to reload the interface.
2. Copy the HealerHelper folder into:
       World of Warcraft/_classic_/Interface/AddOns/
   (use the Interface/AddOns folder of the client you play Forever with).
   The folder must be named exactly "HealerHelper" and contain
   HealerHelper.toc directly inside it.
3. Start the game. On the character select screen, click AddOns and make
   sure HealerHelper is checked.
4. If you also have the older "Sit and Drink" or "Stand and Announce"
   addon installed, disable it so you do not get duplicate messages.


2. GETTING STARTED
------------------
1. Log in and open the settings with /hh or by clicking the minimap button.
2. Everything is turned on by default: messages go to Party chat in a
   party and Raid chat in a raid. Nothing is posted while you are solo.
3. Uncheck the announcements you do not want.
4. Adjust the percentages and messages if you like.
5. That's it. Settings are saved in the "Default" profile, which all your
   characters use unless you choose another profile.


3. THE SETTINGS WINDOW
----------------------
Header
    Shows the addon name and version. Drag the header to move the window.
    Press Escape or click X to close it.

General settings
    Announcements               Master switch. When OFF nothing is posted.
    Only in dungeons and raids  Nothing is posted in the open world
                                (see section 5).
    Prefix                      Text placed before every message
                                (see section 8).
    In a party / In a raid /    Chat channel for each situation
    Solo                        (see section 4).
    Profile, New, Delete        Choose, create or delete a profile
                                (see section 9).

Announcement cards
    One card per announcement. Each card has:
    - A checkbox to turn the announcement on or off. Active cards show a
      teal stripe on the left.
    - A percentage box for mana and health alerts.
    - A Message box with Save, Reset and Test buttons (see section 7).
    - A line describing which tokens the message supports.

Footer
    Health and mana bars with the values HealerHelper is currently reading,
    a status line, and a second line with extra details (aggro, drinking or
    resurrection state).

Number and text boxes save when you press Enter or click outside the box.
Press Escape inside a box to cancel the edit. Invalid values are rejected
and the reason is shown in red in the status line.


4. CHAT CHANNELS
----------------
HealerHelper picks the channel based on your current situation. Each
situation has its own setting:

    Situation    Choices                       Default
    In a party   Party, Say, Yell              Party
    In a raid    Raid, Party, Say, Yell        Raid
    Solo         Off, Say, Yell                Off

Party in a raid posts to your raid subgroup.
Off means nothing is posted in that situation.

Say and Yell only work inside dungeons and raids: WoW blocks addons from
sending automatic Say and Yell messages in the open world. Outside an
instance, HealerHelper waits and the status line explains why, instead of
trying and getting blocked.

If the chosen channel cannot be used right now, announcements wait until
it can. Changing a channel clears any announcement that was waiting to be
sent.


5. ONLY IN DUNGEONS AND RAIDS
----------------------------
When this box is checked, HealerHelper posts nothing in the open world, in
any channel. Inside a dungeon or raid the normal channel rules apply.
Off by default.


6. ANNOUNCEMENTS
----------------
All announcements are on by default. Default messages are shown below
without the prefix.

Healer has aggro
    Default message: I have aggro!
    Posts when an enemy has aggro on you, based on your own threat status.
    Your selected target and enemy nameplates do not matter, and the enemy
    is not named. Posts once per aggro episode, with at least 30 seconds
    between warnings.

Mana alert 1, 2 and 3
    Default thresholds: 50%, 25% and 5%.
    Default message: Mana at {pct}%.
    Posts your current mana when it drops to or below a threshold. Each
    alert has its own threshold and its own message. If your mana drops past
    several thresholds at once, only the lowest one is announced.

Low health
    Default threshold: 25%.
    Default message: Health at {pct}%!
    Posts your current health when it drops to or below the threshold.

Drinking
    Default message: Drinking, please wait.
    Posts when a drinking effect starts on you, out of combat only. Any item
    whose buff is called "Drink" is recognized (the game's own translated
    name is used). Posts once per drink.

Healer died
    Default message: I am dead.
    Posts once when you die. Does not repeat until you are alive again.
    While you are dead, all other announcements are paused.

Resurrecting
    Default message: Resurrecting {name}.
    Posts the name of the player you start resurrecting, even if you change
    target afterwards. If the game hides who you are resurrecting,
    HealerHelper does not guess and nothing is posted.

Percentages are whole numbers and are rounded down.


7. CUSTOM MESSAGES
------------------
Every announcement has its own Message box.

    Save    Saves the text in the box. Pressing Enter also saves.
    Reset   Restores the default message. Only active when the message
            has been changed.
    Test    Shows a preview in your own chat window, with the prefix and
            sample values. Nothing is sent to your group. Test previews
            the text currently in the box, even if it is not saved yet.

Tokens are replaced when the message is sent:

    {pct}   Current mana or health percentage.
            Works in: Mana alerts 1 to 3, Low health.
    {name}  Name of the player you are resurrecting.
            Works in: Resurrecting.

Tokens that do not apply to a message are left as typed.

Rules:
- Maximum 200 characters per message.
- The | character cannot be sent in chat and is replaced by a space.
- Line breaks and tabs are replaced by spaces.
- Saving an empty message restores the default.

Examples:
    OOM soon! {pct}% mana left.
    Low HP ({pct}%), please help!
    Drinking, give me a moment.
    Rezzing {name}, don't release!


8. MESSAGE PREFIX
-----------------
The prefix is added before every message, followed by a space.
Default: HealerHelper:

    Example: HealerHelper: Mana at 25%.

You can change it to anything up to 24 characters, for example [Heal] or
HH:. Leave the box empty to send messages without a prefix.


9. PROFILES
-----------
A profile holds all settings: master switch, channels, Only in dungeons
and raids, prefix, announcements, thresholds and messages. Profiles are
shared by all characters on your account. Each character remembers which
profile it uses.

- Every character starts with the "Default" profile, so changes made on
  one character apply to all characters that use Default.
- New creates a profile as a copy of the current one and switches to it.
  Use it for a character that needs different settings, for example a
  raid healer and a dungeon healer.
- Choose a profile in the Profile list to switch to it.
- Delete removes the current profile and switches to Default. Other
  characters that used the deleted profile switch to Default the next time
  they log in. The Default profile cannot be deleted.

The minimap button position is not part of a profile; it is saved per
character.


10. MINIMAP BUTTON
------------------
- Click the button to open or close the settings window.
- Hold Shift and drag the button to move it around the minimap.
- Its position is saved per character.
- Works with round and square minimaps, and follows the minimap when other
  addons resize it.


11. SLASH COMMANDS
------------------
    /hh             Open or close the settings window.
    /healerhelper   Same as /hh.


12. HOW ANNOUNCEMENTS ARE TIMED
-------------------------------
HealerHelper is careful not to spam your group:

- Checks run twice per second while announcements are on.
- There are at least 3 seconds between any two messages.
- Mana and health alerts post once, then wait until you recover at least
  5 points above the threshold before they can post again. There are also
  at least 30 seconds between two warnings for the same alert.
- Aggro posts once per aggro episode, with at least 30 seconds between
  warnings.
- Drinking posts once per drink. Death posts once per death.
- When several messages are waiting, the most important one goes first:
  death, then low health, aggro, resurrection, mana, and drinking.
- A waiting message is checked again right before it is sent. If it no
  longer applies (for example, you already recovered), it is dropped.
- If WoW blocks or rejects a chat message, announcements pause for 60
  seconds and then resume automatically.


13. STATUS MESSAGES AND TROUBLESHOOTING
---------------------------------------
The status line at the bottom of the window tells you what HealerHelper is
doing. Common messages:

"Announcements are turned off."
    The master switch is OFF. Check Announcements at the top.

"You are not in a group; solo announcements are off."
    You are solo and the Solo channel is Off. Join a group or choose Say
    or Yell for Solo.

"Waiting for a dungeon or raid; Only in dungeons and raids is on."
    You are in the open world and Only in dungeons and raids is checked.

"Say and Yell only work from addons inside dungeons and raids."
    The channel for your situation is Say or Yell and you are in the open
    world.

"Announcement waiting for the 3-second chat interval."
    Normal. The message is sent a moment later.

"Mana unavailable" / "Health unavailable"
    The game did not return a readable value. HealerHelper tries again
    after combat.

"... Retrying in N seconds."
    WoW blocked or rejected a chat message. Announcements resume by
    themselves when the countdown ends. Turning Announcements off and on
    resumes them right away.

Nothing is posted at all?
- Check that Announcements is ON and the announcement's checkbox is on.
- Check the channel for your situation (party, raid or solo).
- Check whether Only in dungeons and raids is on.
- Check which profile the character is using.
- Make sure only one copy of the addon is installed and enabled.
- Type /reload after updating the addon files.

The minimap icon did not change after updating?
- Fully restart the game. /reload does not always load new textures.


14. SAVED SETTINGS
------------------
HealerHelperProfiles (account-wide)
    All profiles and their settings.
HealerHelperDB (per character)
    The profile this character uses and the minimap button position.

Settings saved by earlier test builds of HealerHelper are moved into a
profile automatically the first time each character logs in.

To reset everything, exit the game and delete HealerHelper.lua from:
    WTF/Account/<account>/SavedVariables/
and, for each character, from:
    WTF/Account/<account>/<realm>/<character>/SavedVariables/


15. FILES
---------
HealerHelper.toc    Addon manifest.
Safe.lua            Helpers for safely reading game values.
ManaReader.lua      Reads your mana percentage.
HealthReader.lua    Reads your health percentage.
Signals.lua         Drinking, death and resurrection detection.
Targeting.lua       Aggro detection based on your threat status.
Minimap.lua         Minimap button.
Core.lua            Settings, profiles, message queue, timing and chat
                    sending.
UI.lua              Settings window and slash commands.
Media/              Minimap icon.


16. CHANGELOG
-------------
0.1.0
- First version, based on the Stand and Announce (Healer) example.
- New name, icon and settings window.
- Chat channel per situation: in a party, in a raid and solo, with Party,
  Raid, Say, Yell and Off choices.
- Only in dungeons and raids option.
- Customizable messages with {pct} and {name} tokens, plus Test preview.
- Customizable prefix, "HealerHelper:" by default.
- Account-wide profiles.
- Automatic retry 60 seconds after WoW blocks a chat message.
- All announcements on by default.
- Minimap button stays in place on hover and supports square minimaps.
- Removed from the example: Mana recovered, Loss of control, Cooldown used
  and Cooldown ready.
