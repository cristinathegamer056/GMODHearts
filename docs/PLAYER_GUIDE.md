# GMODHearts player guide

Play as Sora from Kingdom Hearts II Final Mix in Garry's Mod. This guide is for you if you have never installed a mod.

GMODHearts is a free fan project. It is not affiliated with or endorsed by Square Enix or Disney. It comes with **no
Kingdom Hearts files**: your PC builds Sora from your own copy of the game.

## 1. What you need
- A **Windows** PC (64-bit) with 29.0 GB of free space for the PC game, or 10.4 GB for the PS2 disc. Setup needs that much while it works; about 21 GB
  (disc: 8 GB) stay in use afterwards, until you delete the `build` folder (section 2).
- **Garry's Mod** on Steam.
- **Your own copy of Kingdom Hearts II Final Mix**, one of these two:
  - the PC game, part of *KINGDOM HEARTS -HD 1.5+2.5 ReMIX-* on Steam or the Epic Games Store. It must be installed and unmodified;
  - an image (`.iso`) of your own Japanese PS2 disc, *KINGDOM HEARTS II FINAL MIX*, SLPM-66675 v1.01.
- Optional: a controller. A PS5 pad (DualSense) has been tested. **Xbox pads have never been tested** (see section 4).

Start Garry's Mod once before you install, so that its folders exist.

## 2. Install

1. Download two files from the **Releases** page of GMODHearts: **GMODHearts** and the **GMODHearts kit**.
2. Unzip both into one folder, best `C:\Games\GMODHearts`: right-click each zip > **Extract All...**
   You should now see `Setup.cmd` and a folder named `kit` next to each other. If Windows asks about the folder `kit`
   that is there already, let it merge the two.
   Do not use a folder inside **OneDrive** (often `Documents` and the desktop): it would upload up to 24 GB. Setup asks
   first if you do.
3. Close Garry's Mod.
4. Double-click **`Setup.cmd`**. If Windows shows a blue warning, click **More info**, then **Run anyway**.
5. A blue window opens and shows which games it found. Press **Make my Sora!** It took 90 to 130 minutes on our PC.
   Leave the window open: it shows what it is making. You can use the PC meanwhile, but keep Garry's Mod closed.
   (The small black window in the taskbar belongs to it. Leave it there too.)
6. When it says **Sora is ready!**, start Garry's Mod.

**If Setup does not find one of your games**, it asks for it: press **Choose its folder...** and pick the file it names in the game's folder. In Steam, right-click the game > **Manage > Browse local files** shows its folder.

**With the PS2 disc**, press **My PS2 disc image...** and pick your `.iso` file. For an update Setup takes the same image again, and leaves the music out again if you did.
If you also have *KINGDOM HEARTS II* on this PC, Setup finds it by itself and takes Sora's portrait from there in HD. Everything else
comes from your disc.

**If Setup stops**, it says why and what to do. You can start it again at any time; finished parts are kept. **Stop** or closing the window is safe too: Setup asks
first, and only the copy at the very end, a few seconds, is always finished.
Only one thing can cut off that copy: a PC that is shut down or a log-off just then (and when Setup runs as text: closing its console, or Ctrl+C). Sora's files are then partly
old and partly new. Start `Setup.cmd` again: that repairs it. The PC does not fall asleep by itself while Setup builds (closing a laptop's lid still
does that; Setup goes on when it wakes up).

**The sounds** of the window are Kingdom Hearts II's own, taken from your game. **Sound on / off** is at the top right.

**No window, only text?** Then Windows could not open it, and Setup goes on as text by itself. `Setup.cmd -Console` always does that. For an update it takes the same game as last time, and asks when it does not know it any more.

**To free space** after that, you may delete the `build` folder next to `Setup.cmd` (about 21 GB, from the PS2 disc 8 GB). The next Setup then
starts from the beginning. Keep the folder `your-files-kept` if there is one: it holds your own versions of files that Setup
replaced.

**Your own files** in `addons\kh2sora` stay when you start Setup again. If you changed one of Setup's files, Setup puts its
own back and keeps a copy of yours in `your-files-kept`, next to `Setup.cmd`.

**To update**, close Garry's Mod, unzip the new version over the old one and start `Setup.cmd` again.
**For 2.2.0 everybody runs Setup again,** with the PC game and with the PS2 disc. The new bosses, the gestures and Trinity Limit are made from your own Kingdom Hearts II, so they are not there before.
**You also need the new kit this time,** `GMODHearts-kit-1.2.0`: unzip it into the same folder before you start Setup, and let Windows replace the files. With an older kit Setup stops. (On a Steam Deck
without a Windows PC the new download has its kit in it already.)

> **Do you use other addons?** For your first start with GMODHearts, switch them off. Some addons change the player's character, movement, camera or animations too, and then Sora can have the wrong body or jump around.
> 1. In Garry's Mod's main menu open **Addons** and press **Disable All**.
> 2. Look into the folder `GarrysMod\garrysmod\addons` too: addons in there stay on. Move them somewhere else for now, but keep `kh2sora`.
> 3. Start Garry's Mod again and become Sora.
> 4. Everything fine? Switch your addons on again, a few at a time. If something goes wrong, the last ones you switched on are the reason. Please tell us which addon it was!

When Setup is done, the addon is here inside your Garry's Mod folder:

    garrysmod\addons\kh2sora

To find your Garry's Mod folder: in Steam, right-click **Garry's Mod > Manage > Browse local files**.

**Controller (optional).** Setup installs the controller file for you (`gmcl_kh2pad_win64.dll` in `garrysmod\lua\bin`).
It needs the 64-bit Garry's Mod. If Setup says **A controller needs the 64-bit Garry's Mod**: in Steam, right-click
**Garry's Mod > Properties > Betas**, choose the **x86-64** branch and let Steam update.
Without that file (Linux, and a Steam Deck without Proton) GMODHearts reads an Xbox-type pad through Garry's Mod itself. **We have not tested that on a Deck or on Linux**: see the row
**I play on a Steam Deck** near the end of this guide.

**To remove GMODHearts:** close Garry's Mod, then delete the `kh2sora` folder in `addons` and
`gmcl_kh2pad_win64.dll` in `garrysmod\lua\bin` (leave other files there alone: they belong to other mods). Your Kingdom Hearts install is never changed.

## 3. Become Sora
1. Start Garry's Mod, choose **Start New Game**, pick a map (`gm_construct` is a good first one) and the **Sandbox** mode.
2. Hold **Q** to open the spawn menu. At the top right, open the **Utilities** tab.
3. Click **GMODHearts** in the list, then tick **Become Sora**.

You are Sora, with the Kingdom Key in your hand. You stay Sora after you die. Untick the box to be yourself again.

**The first time**, once you stand still and all is quiet, three cards welcome you: the buttons (with the choice whether Circle or Cross attacks, Xbox: B or A), where the settings,
abilities, items and Keyblades are, and what to try first. They show the buttons of what you play with, and change when you take the controller or go back to the keyboard. To
skip them all, press Esc, or hold the button at the bottom left on a controller for half a second. The game goes on behind them, so they close when an enemy comes near or somebody hits you, and come back when it is quiet. To see them again: GMODHearts settings,
page **Sora**, **Show the welcome**, or type `kh2sora_welcome` in the console. If you have been Sora on this PC before, they do not come by themselves. Without your own build of Sora they wait until you have run Setup.

To try a fight, open the spawn menu, go to **NPCs** and spawn an enemy such as a Zombie.

### Boss battles: Data Roxas, Axel, Saix, Xaldin, Xigbar and Larxene, and Sephiroth
1. Become Sora and go to a large, flat, open place (gm_flatgrass, for example). Look at the ground where he should appear. In Twilight Town any place will do (see below).
2. Open the GMODHearts settings (on a controller: hold OPTIONS, Xbox: Menu), go one page to the right to **Boss battles**, and choose
   one of the seven: **Data Roxas**, **Data Axel**, **Sephiroth**, **Data Saix**, **Data Xaldin**, **Data Xigbar** or **Data Larxene**. The menu closes and the boss appears. Or use the spawn menu: **Utilities** > **GMODHearts** > **Bosses**.

A ring forms around him. Every Sora and Roxas player inside it fights, up to eight; more fighters give him more health. Fighters
cannot leave the ring. Everyone else is put outside and can join the next fight. There is one fight at a time on a server. At the
start all of them are as hard as in Kingdom Hearts II.

The fight begins with Kingdom Hearts II's own camera shots; any action button skips them. You see the boss's health bar during the whole
fight. It is hidden only while Axel is inside the wall of fire, and in the short scenes in which a boss holds you.

**You want to stop?** Open the settings again: the first row of **Boss battles** is now **Leave the fight**. The screen goes dark for a
moment and you are out: not beaten, but it is no win either. Your friends fight on, and you can join the next fight. If you were the
last one, the boss goes away.

**Beaten, and your friends fight on?** Against Data Saix, Xaldin, Xigbar and Larxene your view follows a friend. Press any button (keyboard: click or press Space) to go back.

On a dedicated server only admins can call a boss, unless the owner allows everyone (section 7).
The host's game or server needs the boss in its build. If your own build is from an older version, run Setup again, or you see a stand-in
instead of him.

**Too hard, or too easy?** The host can choose a **Boss difficulty** on the page **Boss battles**, under the bosses: Beginner, Standard, Proud or
Critical, for every boss, from the next fight on. Standard is Kingdom Hearts II's normal one. The host can also give every Sora up to 100 **Power Boosts**, Kingdom Hearts II's item for more strength (settings, page
**Gameplay**). They count only in boss fights. About 25 already give all they can. If your **Dodge Roll** does not work, see section 8.

**Data Roxas.** Watch for **Reversal** (E, Triangle or Y): Sora swings around him. Choose **The End** in the command menu when he has you. With
friends, both go to the fighter he attacks, and count for the one who pressed. As in Kingdom Hearts II, you stop a little before the edge of the glass.

**Data Axel** fights in a small round room with a wall of fire around it.

> **Flashing lights:** this fight fills the whole picture with bright, flickering fire, and sometimes the screen turns fully white (at Clear Light). If that is
> unpleasant for you, lower **Brightness of the light effects** (GMODHearts settings, page **Screen and controls**) before you call him. It
> makes the fire softer, but it still flickers. If you are sensitive to flashing lights, please leave this fight out.
> The settings and the spawn menu remind you of this before you call him, and the chat once in your first fight against him.

*The floor burns.* Soon after the start the whole floor catches fire. While it burns, every fighter slowly loses health. The floor alone
never takes your last bit of health, but any hit then defeats you. **And while it burns, Axel cannot be beaten**, even when his health bar
is empty. So the fire has to go out first. That takes three button presses, all with the same button (E, Triangle or Y):
1. **Burst Frontier.** Axel hides in the wall of fire and dives out at you. Press when this name lights up in the command menu: Sora jumps
   aside and throws his Keyblade at him. **How to make him dive:** once he has lost a quarter of his health and the floor burns, he only
   does it after you have hit him with a combo or two. So keep hitting him, and when he vanishes into the flames, **run to the middle**: at the edge the
   name often does not come at all. While it is dark you cannot use it yet, because you are in the air.
2. **Overtaker.** It comes right after that. Press again at once: Sora runs up the wall of fire.
3. **Clear Light.** It comes about two seconds later. Press once more: the fire goes out for everyone, and Axel stands there dazed.

Now attack with all you have. After a while he sets the floor on fire again, and you do the same once more. When his health bar is empty and
the floor does not burn, a finisher (the last blow of a combo) beats him. If your hits no longer beat him, a message says once in the fight
what to do (**Hints in a boss fight**, page **Screen and controls**).

Good to know:
- **Stay near the middle**, less than about 3.8 m from it: that is half of the way to the wall of fire. Farther out, columns of fire shoot up
  next to you, also when the floor does not burn. Only when small flames appear in the very middle, step away from there, more than 3 m: that
  is where the big fire starts. So a good place is a little less than half of the way to the wall.
- The three commands go to the fighter Axel attacks. The others can keep hitting him meanwhile.
- If you miss one of the three, wait for his next dive. When the floor does not burn, only Burst Frontier comes.
- When his health gets low he turns into a storm of fire. Nothing hurts him then: keep away or use Reflect until it is over.
- Heal with Cure or an item when he is away in the wall. At the usual level of a boss fight, Cure, Cura and Curaga all fill up your health, and that of the friends near you who fight with you. On the burning floor your health goes down again at once.
- Axel's ring always has the size it has in Kingdom Hearts II, whatever the host has set.

**Sephiroth** waits in The Dark Depths. Kingdom Hearts II has only one Sephiroth, so there is one button and no Data fight. He always has his level from there, 80, and
the host's **Boss difficulty** counts for him too. His place is about 30 metres across, so he needs a large flat place.

> **Flashing lights:** this fight has bright, flashing light. His pillars of fire and his meteors can make the whole screen white for some seconds, and his first attack
> flashes white too. Lowering **Brightness of the light effects** (GMODHearts settings, page **Screen and controls**) makes only part of it softer. If you are sensitive to
> flashing lights, please leave this fight out. The settings remind you of this before you call him, and the chat once in your first fight against him.

What he does, and what helps:
1. **Flash.** It is his first attack, and it comes back again and again. The screen gets dark and a big green sign appears on him: press **Block** (E, Triangle or Y) at once.
   You have half a second. **Stay on the ground:** in the air you cannot use it. If you block, he stands open for a moment: attack. With friends, everyone near him gets their
   own Block and must press it themselves.
2. **Sword combo.** Seven blows. Guard or use Reflect, and hit back when he stops.
3. **He vanishes and comes up right beside you.** Guard. If he throws you into the air, use Aerial Recovery.
4. **Dark orbs** (from 70 % of his health). They circle you and then fly in. **Hit them back:** strike them, guard or use Reflect. They fly away from you and can hurt him.
5. **Pillars of fire** (from 70 %). They stand around him and pull you in. Run straight away from him, or use Reflect.
6. **Heartless Angel** (from 70 %). He flies far off and lifts his hand. **Run to him and hit him before the halo is over your head:** you have about three seconds. One good
   hit by anyone stops it for all. If you are too late, everyone has 1 health and no magic left. Use a Potion at once, not Cure, and get ready for Block: the Flash comes next.
7. **Meteor** (from 30 %). It gets dark, and nothing hurts him for about 12 seconds. Do not stand still.

Good to know:
- **Fire, Blizzard and Thunder do nothing to him.** Use your Keyblade.
- When he vanishes, your lock-on ends, as in Kingdom Hearts II. Lock on again.
- When his health bar is empty, only a finisher (the last blow of a combo) beats him.
- Heartless Angel never beats you, but the next hit does.
- **Extras of our own,** all off at the start: another camera for his entrance, more black feathers, and a darker room with a louder song near his end (page **Screen and
  controls**). With **Sephiroth visits who hides** (host, page **Features on / off**), whoever stays more than 12 metres away from him for 10 seconds gets a visit; only with friends.
- You can hear a song of your own in his fight: see "Your own song in a boss fight" in section 5.

**Data Saix** fights in a great round hall under the moon.

**You played GMODHearts before? Run Setup again** (section 2).

> **Flashing lights:** this fight has bright, flashing light. His blasts flash, and the whole screen turns white several times, also at Magna Storm. Lowering **Brightness of the light
> effects** (GMODHearts settings, page **Screen and controls**) makes only part of it softer. If you are sensitive to flashing lights, please leave this fight out.
> The settings and the spawn menu remind you of this before you call him, and the chat once in your first fight against him.

*The gauge.* At the top left you see a claymore and a bar named **BERSERK**. Now and then he stops, spreads his arms and calls the moon: the room gets darker and the bar fills. Hit him then: he can
be hit all the time, and the last blow of a combo stops him. When the bar is full, he floats up, bursts and goes **berserk**. Then your hits do almost nothing.

*Turn his own claymore against him.* All three commands are on the same button: Triangle (Xbox: Y, keyboard: E).
1. **Berserk.** He throws or drops his claymore. Run to it, within 3 metres, and press when the name lights up in the command menu. Be quick: it lies there only for a moment.
2. **Eclipse.** Sora holds the claymore now. Walk up to Saix with the stick (keyboard: your walking keys) and press. You can strike up to three times. It has to reach him, so go close first.
3. **Magna Storm.** The big blow at the end. If Saix is berserk, this ends it and empties his bar.

Good to know:
- **While he is calm,** guard his swings or use Reflect: often he loses the claymore. The three commands take much more of his health then.
- His blasts: use Reflect. The rings of fire along the floor: jump over them or roll away. The pillars of blue fire: keep away.
- A blast can throw you out of Berserk. Try again with the next claymore.
- When his health is low, he stays berserk much longer. Then Magna Storm is the best way to end it.
- **With friends:** everyone near the claymore is offered Berserk, and the first to press has it. If that player goes down or leaves, it falls to the floor and the next one can take it. There is one bar for all.
- His hall is about 37 metres across. On a map with less room he comes with a smaller ring, about 22 metres across.

**Data Xaldin** fights on a long, narrow bridge at night, with six lances and the wind.

**You played GMODHearts before? Run Setup again** (section 2).

> **Flashing lights:** this fight has bright, flashing light. The whole screen turns white several times, many times in a row during his own Jump. Lowering **Brightness of the light effects**
> (GMODHearts settings, page **Screen and controls**) makes only part of it softer. If you are sensitive to flashing lights, please leave this fight out.
> The settings and the spawn menu remind you of this before you call him, and the chat once in your first fight against him.

*The wind.* It blows around him and takes almost all of your damage. So do not just keep hitting him. Break it:
1. **Learn.** Stand close to one of his lances. When **Learn** lights up in the command menu, press Triangle (Xbox: Y, keyboard: E), again and again. Each press gives you one Jump, up to nine.
   Good moments: right before and after he thrusts, and most of all after you have guarded a thrust.
2. **Jump.** It stands in Attack's place now, with the number you have. Press the attack button: Circle (Xbox: B, keyboard: left mouse button; with `kh2sora_layout west`: Cross, Xbox: A).
   Sora comes down on him from above. One Jump that hits breaks the wind.
3. **Jump again and again.** While you come down you can press for the next one. He can hardly answer, and this is where he loses his health.

What he does, and what helps:
- **A bolt of wind** from far away: guard or use Reflect.
- **His own Jump** (from 75 % of his health): he comes down on you with one lance after another. Keep moving. Learn lights up at the strikes, so you can collect Jumps.
- **The dance of the lances and the dragon** (when his health is low): he rides on his lances and blows a beam of wind along the bridge. Nothing hurts him then. Run, roll or use Reflect.
- After that he often vanishes and comes up right beside you. Guard.

Good to know:
- **At the very end only a Jump beats him.** Your other hits leave him his last bit of health.
- **With friends:** everyone near a lance can press Learn, and each of you has your own Jumps. One Jump that hits breaks the wind for all. If you go down or leave, your Jumps are gone.
- In Anti Form you lose your Jumps.
- Fight under the open sky: under a low roof a Jump can miss.
- The bridge needs a flat place about 54 metres across. With less room you fight in a round ring of the host's size.

**Data Xigbar** floats and shoots, and his room changes its shape while you fight.

**You played GMODHearts before? Run Setup again** (section 2).

> **Flashing lights:** this fight has bright, flashing light. The whole screen turns white each time the room changes, and there is flickering grey noise in his scope. Lowering **Brightness of the
> light effects** (GMODHearts settings, page **Screen and controls**) makes only part of it softer. If you are sensitive to flashing lights, please leave this fight out.
> The settings and the spawn menu remind you of this before you call him, and the chat once in your first fight against him.

1. **Send his shots back.** Guard his red shots or use Reflect. When one hits him, he hangs in the air, stunned: jump up and land a whole combo.
2. **The room changes.** The floor becomes a long strip, for example, or gets holes. Everyone is carried along, and nobody can fall: the holes are walls. **The last blow of a combo** on him brings the whole
   floor back.
3. **The big blue shot** (from 75 % of his health). It crosses the room for a while. Guard does not stop it, Reflect does. When it is close, **Warp Snipe** lights up in the command menu: press Triangle
   (Xbox: Y, keyboard: E), and again each time it lights up. Sora strikes it back at Xigbar.
4. **His scope.** He aims at one of you from far away, and that player looks through his scope: you see yourself. Keep moving, and use Reflect against the quick shots. When the scope flashes gold and
   **Break** lights up, press the same button at once: you have only a moment. Then press again for **Warp Snipe**, up to three times. If you miss Break, wait for the next one.
5. **The storm** (from 40 %). You stand on a small square, and shots come from all sides for almost 20 seconds. Nothing hurts him then. Keep running and rolling along the edge. Afterwards he hangs there, open: attack!

Good to know:
- **You do not like the view through the scope?** Switch **View through Xigbar's scope** off (GMODHearts settings, page **Screen and controls**). Your own camera stays then, and Break is offered to you all the same.
  You see the scope only with the KH2 camera.
- **With friends:** only the player he aims at sees the scope and gets Break. The others fight on, and their hits count, but they do not end the scope.
- His health bar is hidden while he aims through the scope.
- His room is about 36 metres across. On a map with less room he comes with a smaller ring, about 16 metres across.

**Data Larxene** is fast, throws lightning, and soon there are two of her. Her round room is the smallest of all.

**You played GMODHearts before? Run Setup again** (section 2).

> **Flashing lights:** this fight has bright, flashing light. Lightning strikes again and again, and the whole screen turns white at times. Lowering **Brightness of the light effects** (GMODHearts
> settings, page **Screen and controls**) makes only part of it softer. If you are sensitive to flashing lights, please leave this fight out.
> The settings and the spawn menu remind you of this before you call her, and the chat once in your first fight against her.

*Two of her.* When yellow lightning rises around her, keep away: she splits in two. Neither of them is the false one. They share one health bar, so hit whichever you can reach.

**Merge** makes one of them again. Land a whole combo on one of the two. When its last blow throws her and **Merge** lights up in the command menu, press Triangle (Xbox: Y, keyboard: E). You must be
within 8 metres. Sora whirls her into the other one. After that there is only one Larxene, and she is open for a moment: attack!

What she does, and what helps:
- **Lightning:** Guard does not stop it. Use Reflect, or keep running.
- **Her knives and her dashes:** guard or use Reflect. In one dash there are five of her for a moment.
- **She vanishes, and lightning closes in around you:** use Reflect. Afterwards she is one again by herself.
- **Turning arms of lightning** (when her health is low): nothing hurts her then. Run with the arms, and use Reflect. A dash of five comes right after it, and then there are two of her again.

Good to know:
- **With friends:** each of the two picks her own target. Merge goes to the player whom the struck one is after, which is often not the one who struck her. Only one Merge runs at a time, and it counts for all of you.
  The others can go on hitting her meanwhile.
- When one of the two goes away, your lock-on goes over to the other.
- **PS2 version:** she speaks Japanese there, as on the Final Mix disc.
- Her room is about 17 metres across. If the host's ring is smaller and the map has no more room, she fights in that one.

**The arenas.** When the fight begins, the map around you turns dark and the boss's own place from Kingdom Hearts II appears around you: the
round stained-glass floor for Roxas, the room with the wall of fire for Axel, The Dark Depths with its rocks and the castle for Sephiroth, the hall under the moon for Saix, the bridge
for Xaldin, the room that changes its shape for Xigbar and the small round room for Larxene. Setup makes them from your own Kingdom Hearts II.
- Only the fighters see it, each on their own screen. Whoever watches sees the normal map. When the fight is over, or you are out of
  it, your map is back.
- Axel's wall of fire is part of his fight: it is there on the normal map too, and those who watch see it as well.
- The edge of Sephiroth's place is there on the normal map too, but you do not see it.
- It is only a picture: the ground, the ring and the hits stay the same, so one player can fight in the arena and another on the map.
- You would rather see the map? Open the GMODHearts settings, page **Screen and controls**, and set **Boss arena** to **Normal map**. It works at
  once, also in the middle of a fight. In Twilight Town's hidden arena you always see the boss's own arena.
- A build from the PC game has the sharp picture, one from the PS2 disc the disc's own, softer one.
- You fight on the map although **Boss's own arena** is chosen? Then the arena is not in your build. Run Setup again. If Setup says at its
  end that the arena **could not be made**, that fight stays on the map. Check your game's
  files (Epic: Manage > Verify; Steam: Properties > Installed Files) or your disc image, then run Setup once more.

### Heartless and Nobodies

The host can switch them off: GMODHearts settings, page **Features on / off**, **Heartless and Nobodies**. The host's game or
server needs them in its build.

There are twelve: eight Heartless (**Shadow**, **Soldier**, **Neoshadow**, **Large Body**, **Hook Bat**, **Aerial Knocker**, **Rapid Thruster**, **Armored Knight**) and four
Nobodies (**Dusk**, **Creeper**, **Samurai**, **Dancer**). **You played GMODHearts 2.0.0 before? Run Setup again** (section 2), or the eight new ones are missing.

1. Hold **Q** for the spawn menu and go to **Utilities** > **GMODHearts** > **Heartless and Nobodies**.
   With a controller: GMODHearts settings, page **Boss battles**, below the bosses.
2. Look at a free place on the ground and click one of the pictures. One click calls one, or as many as you set with **How many per click**. If you look at a wall, it stands on the floor in front of it.
   Hold the mouse over a button and it says what that one does. In the settings the line at the bottom says it.

- **Watch the command menu:** when a name lights up there, press E, Triangle or Y. The table below says who has which one. Every Sora near enough gets it, and the first press has it.
- **They leave orbs** for health and magic, a Large Body for your Drive gauge too. The nearest Sora gets them. Hitting them fills your Drive gauge as well.
- **They attack every player**, Sora or not, except those who fight a boss right now. They stay out of a boss's ring.
- **Props stop them.** Walls and crates keep them out, so you can build a fort. Leave only narrow gaps, or they get in. They can stand on what you build. Bosses walk through props.
  Build high or give it a roof: a Dusk jumps five meters, just like in Kingdom Hearts II! Hook Bats, Aerial Knockers and Rapid Thrusters fly over every wall, so against them only a roof helps.
- They are at level 1 at the start, a fair match for Sora outside boss fights. The host can choose a level up to 99, a difficulty, how many there can be at once and who can call them:
  page **Gameplay**.
- **It says that a limit is reached?** Kingdom Hearts II never has more than a few of them in one place, so neither have we at the start. Strong ones take more room than weak ones: the last
  column of the table says how many of one kind fit. The host can raise the limit. More of them can make the game slow.
- **To get rid of them**, press **Remove all** below the pictures: the host and admins send all of them away, everyone else those he called himself. Garry's Mod's undo key and
  remover work too.
- In a game that a player hosts everyone can call them, on a dedicated server only admins. The host changes that with **Who can call them** (section 5); bosses have a setting of their own.
- **You see a plain figure instead of a Heartless?** Then your own build has none yet: get the newest GMODHearts, run Setup and restart Garry's Mod.
- Guns and explosions hurt them too, so friends who are not Sora can help. Only a Large Body's belly stops bullets, from the front. Explosions go through.

> **Flashing lights:** some commands against these enemies flash brightly, above all **Rising Sun** and **Bat Cry**: the whole picture can turn white for a moment, and flash again right after it.
> Fights with many of them at once flash more. If you are sensitive to flashing lights, please do not press these commands, or leave Heartless and Nobodies out.

**Who does what**

| Who | What it does | How to beat it | Command | At once |
|---|---|---|---|---|
| **Shadow** | Small and quick. It can lie flat on the floor, and nothing hurts it then | Wait until it comes up again | none | 6 |
| **Soldier** | Jumps about and kicks | Call it near others: its command hits everything around you | **Cyclone** | 4 |
| **Neoshadow** | Leaps at you with its claws, often together with others | Keep moving, and hit it when it lands | **Wind Dance** | 5 |
| **Large Body** | Its belly throws your swings back. It swings its arms, jumps so that the floor shakes, and slides at you on its belly. When it has lost more than half of its health it gets angry and slides again and again | Go round it: hit it from the side or from behind. Magic, Guard Break and Explosion go through the belly. More about it below | **Guard**, **Kickback**, **Full Swing** | 3 |
| **Hook Bat** | Flies above you and swings its hook. When you hit it, it dives at you with rings of sound around it | Jump and hit it. Its command whirls it around you, and that hits the others | **Bat Cry** | 6 |
| **Aerial Knocker** | Flies and boxes. Its charge throws you | Keep away while it winds up. While it rests after the charge, jump and hit it | none | 7 |
| **Rapid Thruster** | Fast, never lands, comes in groups. It bites while it spins | One combo is mostly enough. Its first command pulls it in, and the second, right after it, hits all that are near | **Speed Trap**, then **Aero Blade** | 7 |
| **Armored Knight** | They walk around you in a ring, then strike together | Do not stay in the middle of the ring. Press its command again each time it lights up: Sora flies from one enemy to the next | **Rising Sun** | 7 |
| **Dusk** | Slips around you and jumps high | Its command swings you around it | **Reversal** | 3 |
| **Creeper** | Changes its shape: as a sword it swings three times, as a spear it falls on you from above | Step aside, then strike. When it is gone, do not stand still | none | 5 |
| **Samurai** | Waits with its swords, then cuts very fast. It can vanish and come back beside you | Meet its blow with your guard: it kneels for about four seconds. Then hit it, or take the duel below | **Duel Stance**, then **The End** | 2 |
| **Dancer** | Dances around you, spins and kicks. She runs at you, grabs you, whirls you around and throws you | Hit her while she runs, or guard: then she misses. Once she holds you there is no way out | none | 3 |

"At once" is how many of this kind fit into Kingdom Hearts II's own limit, the one at the start.

*Large Body.* When it slides at you, **Guard** lights up: press it, and Sora stops the slide. Press again for **Kickback**, and again for **Full Swing**. There is a second way: a finisher (the last blow
of a combo) from the side or from behind throws it, and while it flies you can press **Full Swing** at once.

*The Samurai's duel.* When it kneels, press **Duel Stance**. It gets dark and the two of you stand face to face. The command menu shows four times "?". After one to three seconds one of them turns into
**The End**: go to that row and press Attack. You have about two thirds of a second. A "?" does nothing. If you are quick enough, Sora strikes with all his strength, and it hits enemies close by too.
If you are too late, the Samurai strikes you. The enemies that are after you stand still meanwhile. Your friends can go on fighting, and so can those who fight them.

*The Aerial Knocker* has a command in Kingdom Hearts II, but only for Sora as a lion. So there is none here. *The Dancer* can only grab Sora and Roxas.

**In Twilight Town.** The host can also switch on **Enemies in Twilight Town**, right below the first switch. Then Kingdom Hearts II's own groups of them wait where they are
in the game: in the Sandlot (on a normal day, not on the day of the Struggle), the Back Alley, Station Heights, Station Plaza, Tram Common, The Woods, Sunset Terrace, Sunset Hill, The Old Mansion and many of its
rooms, the Tunnelway, the Underground Concourse and the Mysterious Tower.
- A group appears when somebody walks into its place. Go there again another time, and it can be a different one.
- The Armored Knights are in the Tunnelway and on the Tower's stairs. Creepers wait in the Mansion's Foyer and Dining Room. Samurai and Dancers belong to the end of the story: on some of your visits they are
  there, the Samurai at Station Heights, at the Old Mansion and in its basement for example, the Dancers in Tram Common and in the Sandlot.
- Large Bodies, Hook Bats, Aerial Knockers and Rapid Thrusters are not in Kingdom Hearts II's Twilight Town, so they do not come by themselves. You can still call them there.
- Beaten ones stay away until three other places in the town have been entered. Those you left standing are there again the next time.
- They do not follow you into another place.

### The skateboard

**You played GMODHearts before? Run Setup again for the skateboard** (section 2): it comes from your own Kingdom Hearts II.

1. Hold OPTIONS (Xbox: Menu) for the settings. On the page **Sora**, under **Skateboard**, choose **Get on**. That works on every map.
2. Roll with the left stick (W A S D), jump, and do tricks. The command menu shows which button does what.
3. Press Square (Xbox: X, keyboard: Shift) on the ground to get off. The board stays there for a minute, and anybody can take it. Choose **Put it away** in
   the settings and it is gone at once.

| | Circle (Xbox: B, left mouse button) | Cross (Xbox: A, Space) | Square (Xbox: X, Shift) | Triangle (Xbox: Y, E) |
|---|---|---|---|---|
| On the ground | Heelflip | Jump, higher than on foot | Get Off | Grind, near a rail |
| In the air | 360° Spin | Air Walk | Method Grab | Grind, near a rail |
| On a rail | 360° Spin, and off the rail | Pop-Jump | Handstand | |

(With `kh2sora_layout west`, swap Circle and Cross, B and A.)

- **No fighting on the board**, as in Kingdom Hearts II: no attack, magic, item, lock-on or Drive. Get off first. Garry's Mod weapons stay quiet too.
- It is not for Drive Forms, boss fights and duels. Then the row is grey, and the line at the bottom says why. A hit throws you off.
- **Eight boards.** Until you choose one yourself under **Deck**, you get the one that fits your costume. Your friends see it if their build has the skateboard.
- **In Twilight Town** Kingdom Hearts II's own boards are parked where they are in the game: in the Sandlot, the Back Alley, Station Heights, Tram Common, Station Plaza,
  Central Station and the Underground Concourse. Walk up and press Triangle (Xbox: Y, keyboard: E) for **Hop On**. A board you have taken is back at its place after a minute.
- **Rails to grind on** are Kingdom Hearts II's own too, the benches in the Sandlot for example. There are some in the Sandlot, Station Heights, Tram Common,
  Central Station and the Underground Concourse, and none on other maps.

### Gestures
**You played GMODHearts before? Run Setup again** (section 2): the
motions come from your own Kingdom Hearts II, from its cutscenes. Sora and Roxas can do them, and everyone sees it.

- **Controller:** press D-pad Left while no list of the command menu is open. As in Kingdom Hearts II, the menu turns to its second page. Go down to **Gestures** and
  press Circle (Xbox: B). D-pad Up / Down moves, Circle (Xbox: B) chooses, D-pad Left goes back one step each time, at last to the first page.
  (With `kh2sora_layout west`: Cross, Xbox: A.) The one you used last is on top.
- **Keyboard:** give the list a key, for example with `bind n kh2sora_gestures` in the console. It opens the list at once, and closes it again. The mouse wheel moves, the left mouse button chooses, Space goes back.
  Or play one at once: `kh2sora_gesture wave`, also as `bind m "kh2sora_gesture wave"`.
- **Mouse:** in the settings, on the page **Sora**, under **Gestures**.

| Gesture | Name for the console | Gesture | Name for the console |
|---|---|---|---|
| Wave | `wave` | Think | `think` |
| Say hi | `hi` | Shrug | `shrug` |
| Cheer | `cheer` | Look far | `look` |
| Victory | `victory` | Catch breath | `breath` |
| Relax | `relax` | Crouch | `crouch` |
| Cross arms | `arms` | Sit down | `sit` |

- **It ends** when you move, jump, attack, block, roll or use magic, or choose the same one again. Short ones end by themselves.
- **It protects from nothing:** any hit ends it.
- Your character stays on his spot and his Keyblade is away for as long as it lasts. You can look around freely.
- Not while you walk or run, in the air, in water, on a ladder, on the skateboard or the tram, in a seat, in a duel, in a boss's ring or in a Drive Form. Then the row is grey. Choose it, and a message says why.
- A friend whose build has no gestures sees you just standing there.

### Trinity Limit
**You played GMODHearts before? Run Setup again** (section 2).
It is the Limit Sora has when no friend is with him: he is at the enemy at once, wherever it floats, and hits ten times. Roxas has it too.

- **First switch on the ability Trinity Limit** on the ability screen. It costs 5 AP. At the start all your points are used: switch another ability off first.
- **Controller:** in battle, with the Keyblade in your hand, press D-pad Left while no list of the command menu is open. On the second page go down to **Limit**, press
  Circle (Xbox: B), then Circle again on **Trinity**. (With `kh2sora_layout west`: Cross, Xbox: A.) The menu stays on that page afterwards: D-pad Left turns it back.
- **Keyboard:** give the list a key, for example with `bind l kh2sora_limit` in the console. The mouse wheel moves, the left mouse button chooses, Space goes back.
- **Break** (green, over the menu): press Triangle (Xbox: Y, keyboard: E) near the end, and he does it all again. Once, or twice with the ability **Combination Boost**.
- **Stop** stands in Limit's place meanwhile: choose it, and this round is the last one. (Keyboard: your key for `kh2sora_limit` puts the cursor on it, then the left mouse button.)
- The yellow **gauge** at the top right is the time that is left for a Break.
- **It takes all your MP**, however much you have, and MP Charge begins. The charge waits until the Limit is over. During MP Charge you cannot start it.
- **Nothing can hurt you** from the first moment to the last.
- It takes the enemy you lock on to, else the one Sora faces, else the nearest one within 10 metres. Without any he does it on the spot. Walls stop him.
- Not outside a battle, in a Drive Form or in a duel. Then the row is grey, and choosing it tells you why. Is **Limit** itself grey? Switch on the ability **Trinity Limit** on the ability screen (5 AP).

### Twilight Town

**You played GMODHearts before? Run Setup again for Twilight Town.** Unzip this version over the old one and start `Setup.cmd` (section 2).
Setup builds the town from your own Kingdom Hearts II. The map that comes with GMODHearts is empty: there is nothing of the game in the download.

1. Choose **Start New Game** and pick the map **gm_twilight_town**.
2. Become Sora as on any other map. You begin in the Sandlot, at sunset, and from there you can go everywhere in the town.

**The places.** There are 32: 14 in and around the town, 8 rooms in the mansion, 9 at the Mysterious Tower, and Roxas's Room. They have the names and the ways of Kingdom Hearts II.

| You are in | From there you get to |
|---|---|
| **Sandlot** | Back Alley, Station Heights, Tram Common |
| **Back Alley** | The Usual Spot, Sandlot, Station Heights, Underground Concourse |
| **The Usual Spot** | Back Alley |
| **Market Street: Station Heights** | Station Plaza, Sandlot, Back Alley, Tram Common, **Roxas's Room** (see below) |
| **Market Street: Tram Common** | The Woods, Sandlot, Station Heights, Underground Concourse |
| **Station Plaza** | Central Station, Station Heights, Underground Concourse |
| **Central Station** | Station Plaza, and by train to Sunset Station or The Tower |
| **Underground Concourse** | Back Alley, Tram Common, Station Plaza, Tunnelway |
| **Tunnelway** | Sunset Terrace, Underground Concourse |
| **Sunset Terrace** | Sunset Station, Sunset Hill, Tunnelway |
| **Sunset Station** | Sunset Terrace, and by train to Central Station |
| **Sunset Hill** | Sunset Terrace |
| **The Woods** | The Old Mansion, Tram Common |
| **The Old Mansion** | its rooms, The Woods |

- **In the mansion** you come into the **Foyer**. Its doors lead to the **Dining Room**, the **Library** and **The White Room**. From the Library, stairs go down to
  the **Computer Room**, and behind it lie the **Basement Hall**, the **Basement Corridor** and the **Pod Room**.
- **The Tower** has one way, from the bottom to the top: the **Entryway**, the **Wayward Stairs**, the **Star Chamber**, more stairs, the **Moon Chamber**, the last
  stairs, the **Sorcerer's Loft** and the **Wardrobe**.
- **Roxas's Room:** in Station Heights, close to the way to the Back Alley, stand right before the wooden door with the purple letter box, in the sun. **Enter** lights up: press E
  (Triangle, Xbox: Y). Normal Garry's Mod players can go in too, with their Use key. To get out, press the same at the door with the moon and the stars.
  In Kingdom Hearts II you see this room only in the story; the way in is ours.
- **From place to place:** walk up to a way out. The screen goes dark for a moment, and you are there. Only between these places you just walk, both ways, without the dark:
  Back Alley - The Usual Spot, Tram Common - The Woods, Station Heights - Station Plaza, Sunset Terrace - Sunset Station, Sunset Terrace - Sunset Hill.
- **Its name** shows on the screen for about 2 seconds when you come into a place. You can choose the look or switch it off: page **Screen and controls**, **Names of places in
  Twilight Town**.
- **The trains** wait at the platforms. Walk up to one, and you arrive at its other station. You do not see the ride.
- **The tram** drives its round through Tram Common. It stops when you stand in front of it. As Sora, go to its front or back end: **Jump** lights up. Press E
  (Triangle, Xbox: Y), and in the air, when **Jump on** lights up, press again. You land on its roof, and it takes you along. Anti Form cannot do this.

What you can do there:
- Everything Sora can do elsewhere: run, climb, glide, cast spells, change into a Drive Form. Normal Garry's Mod players can walk around too.
- **Fight.** Duel a friend, or call a boss, anywhere in the town. The host can also let Heartless and Nobodies stand there (see above). You see the boss's own arena as always; to see the fight in the town, set **Boss arena**
  to **Normal map** (page **Screen and controls**).
- **No room for a boss?** Then the screen goes dark, and you fight in a hidden arena. Friends who are Sora or Roxas and stand near you come along. After the fight, or when you are
  beaten, you are back where you were. In the hidden arena you always see the boss's own arena.
- **Build.** Put down props, enemies and friendly characters, and use your tools. The town itself stays as it is: nobody can move or remove it.
- **The day of the Struggle.** The host can put up the stage in the middle of the Sandlot: settings, page **Gameplay**, **The Sandlot**. The rest of the town
  stays the same.
- **Listen.** While you are Sora, the town plays its own music, and the Mysterious Tower has its own song. Videos and streams with it can be claimed or muted. You can
  switch it off: page **Music and sound**, **Twilight Town plays its music**.

**With friends**
- Everyone needs **this version** of GMODHearts: the map comes with it. Other maps are not affected.
- Everyone builds the town from **their own** Kingdom Hearts II, the PC game or the PS2 disc. Both stand on the same ground.
- Everyone can go their own way. You see only those who are in the same place as you, or in the next one if you can just walk there.
- Has your friend the map, but not run Setup again? They can join. They stand on a plain floor and read **Run Setup to see Twilight Town**. If only some places are
  missing in their build, the ways there stay closed for them, and they read **Run Setup to see the rest of the town**.

**On a slower PC**
- Switch off **Shadows in Twilight Town** first, then **Soft glow in Twilight Town**, then **Sun and smoke in Twilight Town** (page **Screen and controls**). Each works at once,
  so you can see what helps. The tips in section 8 ("It lags") count here too.
- Your PC gets a place ready when you come near it. If it needs longer, the screen stays dark a little longer, or you see plain colours for a moment.

Good to know:
- A way with the dark takes you off the skateboard, and so does the hidden arena. Your Drive Form stays.
- In a duel or a boss fight, the ways out with the dark do not take you away. Near a boss fight, a way you can normally just walk through can be shut; then you
  read **This way is closed right now**.
- Props, enemies and characters stay in the place where you put them. Doors do not take you along in a car or while you fly with noclip.
- The town is quiet: its people, shops, treasure chests and jobs are not there. The light in the corner of the Basement Hall leads nowhere.
- In his Timeless River costume Sora stays black and white, in the orange evening light too.
- If you are beaten, you start again in the Sandlot; after a boss fight in the hidden arena, where you were before it. If you fall out of the town by some trick, you are put back to where you last stood.
- **PC game or PS2 disc?** The places, the ways, the ground, the tram and the skateboard are the same. A build from the PC game has the sharper pictures and the places' names in English;
  one from the PS2 disc has the disc's own, softer pictures and the names in Japanese with English below.
- Your flashlight does not light up the houses, and shots leave no holes in them.
- Half-Life 2's characters stand and fight there, but they do not find their way around corners. Cars do not drive well on this ground.

**About the console.** Some things below are typed in the console. To turn it on: **Options > Keyboard > Advanced >
Enable Developer Console**. Then press the **`** key (left of 1), type the line and press Enter. `kh2sora_become 1`
does the same as the checkbox.

Sora works in Sandbox and in game modes made from it.

## 4. Controls
The keyboard column uses Garry's Mod's normal keys. If you changed yours, use your own.

Pad buttons follow the Japanese game: Circle attacks, Cross jumps. For the American way (Cross attacks, Circle jumps),
set **Control scheme** to **American** on the page **Screen and controls** of the settings (section 5), or type `kh2sora_layout west` in
the console. `kh2sora_layout jp` goes back. Your choice is saved.

| What | Keyboard and mouse | PS5 pad | Xbox pad (**untested**) |
|---|---|---|---|
| Move | W A S D | Left stick | Left stick |
| Walk slowly | Hold Alt | Tilt the stick a little | Tilt the stick a little |
| Look around | Mouse | Right stick | Right stick |
| Camera closer / farther | Mouse up / down | Right stick up / down | Right stick up / down |
| Camera behind Sora | none | R3 (press the right stick) | Right stick press |
| Jump (hold for higher) | Space | Cross | A |
| Attack, combo | Left mouse button | Circle | B |
| Dodge Roll (while moving) | Shift | Square | X |
| Guard (standing still) | Shift | Square | X |
| Swim up / down (deep water) | Space / Ctrl | Cross / Square | A / X |
| Jump out of the water (head above it) | Space, pressed anew (hold for higher) | Cross, pressed anew | A, pressed anew |
| Climb a ladder / let go | Walk against it with W / Space | Left stick against it / Cross | Left stick against it / A |
| Recover in the air after a big hit | Space | Cross | A |
| Lock on / let go | Right mouse button | R1 | RB |
| Next target while locked on | Hold the right mouse button and flick the mouse sideways | Hold R2 and flick the right stick | Hold RT and flick the right stick |

With `kh2sora_layout west`, and on a Steam Deck or Linux from the start, swap Cross and Circle (Xbox: A and B) in this table. In deep water and on a ladder Sora cannot fight, use magic or change into a form. At the surface he floats while you press nothing. Once he has jumped out of the water he can do everything he does in any other jump.

The Xbox column is worked out from where the buttons are. **Nobody has tried it yet**, so it may not work as written.

Garry's Mod's own Use (E) and Reload (R) have no pad button yet: use the keyboard for the doors of other maps and for vehicles.

### Command menu, magic and forms
Everything here is on from the start, except Garry's Mod weapons.

| What | Keyboard and mouse | PS5 pad | Xbox pad (**untested**) |
|---|---|---|---|
| **Command menu:** move up / down | Mouse wheel | D-pad Up / Down | D-pad Up / Down |
| Do the chosen command | Left mouse button | Circle (`west`: Cross) | B (`west`: A) |
| Open the Magic or Drive page | Left mouse button on it | D-pad Right on it | D-pad Right on it |
| **Cast a spell at once** | Hold a key for `+kh2sora_shortcut` + 1, 2, 3 or 4 | Hold L1 + Triangle, Square, Cross or Circle | Hold LB + Y, X, A or B |
| **Start an attack of Limit Form at once** (only in Limit Form, in place of the spells) | Hold the same key + 1 Sonic Blade, 2 Ars Arcanum, 3 Strike Raid, 4 Ragnarok | Hold L1 + Circle Sonic Blade, Triangle Ars Arcanum, Square Strike Raid, Cross Ragnarok | Hold LB + B Sonic Blade, Y Ars Arcanum, X Strike Raid, A Ragnarok |
| Go back from a page | Space | D-pad Left, or Cross (`west`: Circle) | D-pad Left, or A (`west`: B) |
| Open the Items page | Left mouse button on Items | D-pad Right on Items | D-pad Right on Items |
| **Second page of the menu** (there only while the host has the gestures or Trinity Limit on, section 3): turn to it and back | No key needed: a key for the gestures opens their list at once | D-pad Left, with no list open | D-pad Left, with no list open |
| **Gestures** (section 3): open | No key yet, see below | D-pad Left, then Circle on Gestures (`west`: Cross) | D-pad Left, then B on Gestures (`west`: A) |
| **Trinity Limit** (section 3): open its list | No key yet, see below | D-pad Left, then Circle on Limit (`west`: Cross) | D-pad Left, then B on Limit (`west`: A) |
| **Items and Keyblades:** open / close (L1 / R1 changes the page) | No key yet, see below | Create | View |
| **GMODHearts settings:** open | No key yet, see below | Hold OPTIONS for half a second | Hold Menu for half a second |
| **Ability screen:** open / close | No key yet, see below | Press OPTIONS shortly | Press Menu shortly |
| Move, change the group | W / S or arrows, Q / E | D-pad or left stick, L1 / R1 | D-pad or left stick, LB / RB |
| Switch an ability on or off at once | R, or right click | Triangle | Y |

Circle and the left mouse button attack only while **Attack** is chosen in the command menu.

**Square (Xbox: X, keyboard: Shift) during a combo, in each form.** Your last swing must have hit.

| Who | What Square does | Ability needed |
|---|---|---|
| **Sora, Roxas** | On the ground **Upper Slash**, or **Finishing Leap** when the next hit would be the last of the combo. In the air **Horizontal Slash**. While you are sent flying: **Retaliating Slash** | Yes, each its own |
| **Valor Form** | An extra attack with both Keyblades, on the ground and in the air. While you are sent flying: an attack that ends it | No |
| **Wisdom Form** | Only while you are sent flying: three shots back | No |
| **Limit Form** | On the ground: Guard, also while you move. After Reflect has stopped a hit, **Attack** is a strong blow forward | No |
| **Anti Form** | On the ground: a whirl of many small hits and a strong last one | No |
| **Master Form, Final Form** | Nothing of their own, as in Kingdom Hearts II | - |

**Limit Form's four attacks** are on the page **Limit** of the command menu and on the shortcuts (L1 / LB, see above). Let go of L1 / LB before you press Triangle / Y for the next blow: while you hold it, Triangle / Y belongs to the shortcuts. They start on the ground only and not during MP Charge; then their names are grey.

**Combo Master** does not help here: after a swing that missed, none of the attacks in a combo comes, as in Kingdom Hearts II. When Upper Slash or Horizontal Slash was already in the place of the
combo's last hit, a second one does not follow it: go on with Attack.

**Horizontal Slash** has three hits, the last one is the strongest. When the enemy falls or moves away between them, Sora follows, so that they land. In Kingdom Hearts II he stays where he is.

**Other features**

| What | Keyboard and mouse | PS5 pad | Xbox pad (**untested**) |
|---|---|---|---|
| **Quick Run** | Hold Shift | Hold Square | Hold X |
| **Skateboard:** tricks, jump, get off (section 3) | Left mouse button, Space, Shift | Circle, Cross, Square | B, A, X |
| **Skateboard:** onto a parked board, grind on a rail | E | Triangle | Y |
| **Twilight Town:** the door of Roxas's Room, onto the tram (section 3) | E | Triangle | Y |
| **Glide** | Hold Shift in the air | Hold Square in the air | Hold X in the air |
| **Upper Slash, Horizontal Slash, Finishing Leap, Retaliating Slash** | Shift during a combo, or while sent flying | Square | X |
| **Limit:** follow-up attack | E | Triangle | Y |
| **Ledge:** climb up / let go | W / Space | Stick forward / Cross | Stick forward / A |
| **Keyblade away / out** | No key yet, see below | L3 (press the left stick) | Left stick press |
| **Aerial Dodge** | Space again in the air | Cross again in the air (`west`: Circle) | A again in the air (`west`: B) |
| **Drive menu**, with Kingdom Hearts II's screen off: open / close | No key yet, see below | D-pad Up | D-pad Up |
| Move down the list | Mouse wheel | D-pad Down | D-pad Down |
| Choose | E | Circle (`west`: Cross) | B (`west`: A) |
| Close | Same key as open | Triangle | Y |
| **Duel:** challenge or accept | E | Triangle | Y |
| Decline a duel | R | D-pad Down | D-pad Down |
| **Garry's Mod weapons** (off at the start): fire | Left mouse button | Circle (`west`: Cross) | B (`west`: A) |
| Second fire | Right mouse button | L2 | LT |
| Reload | R | L1 | LB |
| Lock on with a gun | Middle mouse button | R1 | RB |

To give these a key, for example O, G, J, K, H, V, N and L, type these once in the console:

    bind o kh2sora_settings
    bind g kh2sora_drive_menu
    bind j kh2sora_abilities
    bind k kh2sora_items_menu
    bind h kh2sora_sheath
    bind v +kh2sora_shortcut
    bind n kh2sora_gestures
    bind l kh2sora_limit

## 5. The GMODHearts settings
**The everyday options** are in the spawn menu (**Q**) > **Utilities** > **GMODHearts**: Become Sora, your Keyblade, your abilities
and items, the music, and a button that fills the Drive gauge.

**All options** are on their own screen. Open it with the big button **Open GMODHearts settings** there, by holding OPTIONS (Xbox:
Menu) for half a second, or with a key of your choice (`bind o kh2sora_settings`). The game goes on behind it.

| What | Keyboard and mouse | PS5 pad | Xbox pad (**untested**) |
|---|---|---|---|
| Change the page | Q / E, or click | L1 / R1 | LB / RB |
| Move, change a value | W A S D or arrows, or the mouse | D-pad or left stick | D-pad or left stick |
| Choose | Enter, Space, or click | Circle (`west`: Cross) | B (`west`: A) |
| Back | Backspace, Esc, or right click | Cross (`west`: Circle) | A (`west`: B) |
| Close | Esc | Triangle or OPTIONS | Y or Menu |
| Put this page back to the start values (asks first) | R, or click | Square | X |
| Search all options | Tab, or click the box | Use the keyboard | Use the keyboard |

The help for the chosen option is at the bottom. An option that does nothing right now is grey, and the help says why. The last three
pages are for the host: everyone else sees them grey. With your own build of Sora the screen looks like Kingdom Hearts II's pause menu;
without one it has a plain look.

**Sora**

| Option | What it does |
|---|---|
| **Become Sora** | Turns you into Sora, or back. |
| **Character** | Sora or Roxas. Roxas has his own look, face, portrait and voice; he fights with Sora's moves, and he stays Roxas in every Drive Form, in clothes made for it. Everyone with Roxas in their build sees him; the others see Sora. Grey if your build has no Roxas: run Setup again. |
| **Costume** (list) | What Sora wears: his normal clothes, or his look from **Halloween Town**, **Christmas Town**, **Space Paranoids** or **Timeless River**. Each has its own Drive Forms, Keyblade colours (Christmas Town has Halloween Town's, as in Kingdom Hearts II), portrait and face. Timeless River is black and white, his effects too, and his voice sounds like an old film. It is only a look: he fights the same. Everyone with the costumes in their build sees it; the others see normal Sora. Or wear a Drive Form's clothes in your normal state: **Valor Form's clothes** and the others down to **Anti Form's clothes**. They are only a look, without the form's powers or moves. When you really Drive, you change into the real form and come back in the clothes you chose. Roxas can wear the forms' clothes too, but not the four worlds'. Grey if your build has none: run Setup again. |
| **Roxas's Drive Form clothes** | Roxas has clothes of his own in each Drive Form, with signs that shine softly. In Anti Form he is all dark, with yellow eyes. They are GMODHearts' own idea: in Kingdom Hearts II he has no Drive Forms. Off: he keeps his normal clothes. Everyone sees it. It starts on. It needs a build made with this version: run Setup again. |
| **Keyblade** (list) | Your Keyblade, one of 24. Each has its own strength, reach, sounds and ability. |
| **Wear the crown** | The crown on Sora's head. It starts off. |
| **Feet on stairs and slopes** (list) | How every Sora and Roxas you see stands there: the foot on the higher step is raised and the knee bends. **Our softer way** (how it starts): gentler, and the whole shoe lies on the step or slope. **Exactly as in Kingdom Hearts II**: the shoe stays level, and its tip may go into the ground. Or **Off**. Only on your own screen. |
| **Sora floats when beaten** | When Sora is beaten he floats in the air where it happened, as on Kingdom Hearts II's Game Over screen. Everyone sees it. Off: he falls as a ragdoll. It needs a build made with this version: run Setup again. |
| **Faces move** | Sora, Roxas and Axel blink, and their mouths move when they speak. It starts on. A build from the PC game has the sharper faces, clothes and Keyblades of that version, one from the PS2 disc the disc's own, softer ones. |
| **Welcome** (button) | **Show the welcome**: the three cards for new players again (section 3). |
| **Skateboard** (button) | **Get on**: the menu closes and you stand on the board. While you ride, the button says **Put it away**. If you cannot get on right now, it is grey and the line at the bottom says why (section 3). |
| **Deck** (list) | How your board looks: **By your clothes**, or one of eight from Kingdom Hearts II's worlds. The picture shows it. Everyone sees it. A grey one is not in your build. |
| **Gestures** (list) | Choose one: the menu closes and your character does it (section 3). If you cannot right now, it is grey and the line at the bottom says why. The row is there only while the host has the gestures on. |

**Boss battles**

One row for each boss the server has. Choose one: the menu closes and the boss appears where you are looking (section 3). If you cannot
call one right now, the rows are grey and the line at the bottom says why: a fight is already on, only admins may call a boss on this
server, you are not Sora or Roxas, you are down or in a duel, or the host has switched the bosses off.

The Heartless and Nobodies have a button each on the same page. Left and right on a row pick how many come with one press, up to
what **How many at once** (page **Gameplay**) lets in. The menu stays open, so you can call more of them, or other kinds. **Remove all** sends
them away.

Under the bosses is **Boss difficulty**, for the host and admins: the same setting as on the page **Gameplay**.

While a fight is on, there is more above these rows: **Leave the fight**, if you are in it, and for the host and admins **End the fight for
everyone**, when others are in it. The search finds both, for example with "quit".

**Your own music**, below the fights when Sephiroth is in the host's build: **Song in Sephiroth's fight** is Kingdom Hearts II's own or a song
of yours, **Try your song** plays 15 seconds of it, and **The folder for your songs** tells you where to put them. Only you hear it. See "Your own
song in a boss fight" below.

**Abilities, items and magic**

| Option | What it does |
|---|---|
| **Abilities** (button) | Opens Kingdom Hearts II's ability screen. |
| **Items** (button) | What is in your eight item slots. You start with three Potions. A change counts from your next respawn. |
| **Magic shortcuts** (4 lists) | Which spell is on which shortcut button. Only for you. In Limit Form these buttons have its four attacks, always the same ones, as in Kingdom Hearts II; your spells are back after it. |
| **Choose Anti Form yourself** | Puts Anti Form last into your Drive list. It costs 3 bars, and when you chose it yourself **Revert** always works, in a fight too. In it nothing heals you, and you take more damage. It still comes by surprise as well, and then there is no way back during a fight. This is GMODHearts' own idea: in Kingdom Hearts II you cannot choose it. Only for you. It starts off. |

**Screen and controls**

| Option | What it does |
|---|---|
| **Look** (list) | The look of the command menu: 28 looks, from Twilight Town to Kingdom Hearts. Only you see it. A grey look is not in your build. |
| **Our messages in a box** | GMODHearts' own messages stand in a box above the command menu for a few seconds, not in Garry's Mod's chat, which lies on the menu. Where the box cannot be shown (you are not Sora, or a camera hides the HUD) they come in the chat. A duel invite also comes in the chat while a menu is open. Off: always in the chat. They are in the console too, so you can read them again. Other players' chat stays as it is. Only on your own screen. It starts on. |
| **Names over other players** | In multiplayer: everybody else's name, health and Drive Form over their head. The bar is green, yellow under a half, red under a quarter. From further away you see a small one, and past 50 metres none. A wall, a prop or a car in between hides it. In a boss fight you see only those who fight with you, small. Only on your own screen. It starts on. |
| **Look of the names** (list) | **Plain letters**, **Slanted plate** (how it starts), **Ring** or **Stained glass**. The picture below shows it, also when you play alone. Only on your own screen. |
| **Use own portraits**, **Reload own portraits**, **Show where it is** | Your own pictures of Sora and Roxas at the health bar, only on your screen. See "Your own portraits" below. Without pictures nothing changes. |
| **Garry's Mod screen effects as Sora** | The red flash when hurt, colour fades, and everything from Garry's Mod's own effects menu (bloom, blur and so on). It starts off; your own effect settings are kept and come back when you stop being Sora. |
| **Drive Forms hold against other addons** | Another addon can keep GMODHearts from drawing Sora, and then a Drive Form looks like normal Sora. This helps where it can. It starts on; turn it off if another addon does not work as it should. |
| **Smeared picture as in KH2** | At a Drive, a Quick Run and some of the fight's moves the picture smears for a moment. Turn it off if it makes you dizzy. Only on your own screen. |
| **Darker map during a Limit or Drive** | Kingdom Hearts II darkens the place while one of Limit Form's attacks runs and while you change into a form. Only on your own screen. |
| **Smoother KH2 effects** | Draws Kingdom Hearts II's effects between their own 30 steps a second. Off is how the game looks. |
| **Brightness of the light effects** | 100 is as in Kingdom Hearts II. Lower it, down to 40, if bright maps, Data Axel's fire or Sephiroth's pillars and meteors blind you: flashes and glows get softer, solid things like Curaga's flower stay. Only on your own screen. |
| **Enemies with effects at once** (0 to 60) | Only for you, and only there while Heartless and Nobodies are switched on. Of how many you see the effects, the nearest first. It starts at 24. Lower it if many of them make your PC slow. |
| **More room for fast code** | Makes Kingdom Hearts II's effects run much faster (on one PC, a boss fight went from 102 to 139 pictures a second). It gives Lua, the language addons are written in, more room for its fast code, so it counts for all your addons, uses a little more memory, and replaces what another addon has set for this earlier. It starts on. Switch it off if another addon has trouble; that counts at once. It does nothing in the 32-bit Garry's Mod. |
| **Model for Soras without a build** (list) | The model you see for Sora if you have no build of your own. |
| **Control scheme** (list) | **Japanese**: Circle (Xbox: B) attacks and chooses, Cross (Xbox: A) jumps and goes back. **American**: the two buttons change places, in the fight and in all menus. It starts on Japanese, on a Steam Deck or Linux on American. |
| **Camera follows by itself** | The camera turns behind Sora while you run. It starts on. |
| **Boss arena** (list) | Where you see a boss fight: **Boss's own arena** (Roxas: Kingdom Hearts II's stained glass in the dark; Axel: his room with the wall of fire; Sephiroth: The Dark Depths; Saix, Xaldin, Xigbar and Larxene: their own places too) or **Normal map**. In the hidden arena you always see the boss's own arena. Only on your own screen. It starts with the arena. |
| **Dark around Data Axel's fire** | When you fight Data Axel with **Boss arena** on **Normal map**: what lies behind his wall of fire gets dark, much like the black room behind it in Kingdom Hearts II. Off: your map stays as bright as it is. It works at once, also during a fight, and only on your own screen. It starts on. |
| **Shadows in the boss arena** | The shadows of Sora, his friends and the boss on the arena's floor. Off makes boss fights faster on a slow PC, most with many players. It works at once, also during a fight, and only on your own screen. It starts on. |
| **Shadows in Twilight Town** | Only on the map gm_twilight_town: the shadows of players, characters, bosses and things on its streets. Off makes the map faster on a slow PC, most with many players. It works at once, and only on your own screen. It starts on. |
| **Soft glow in Twilight Town** | On the map gm_twilight_town the sky and the street lamps shine softly over the roofs, and in some boss arenas what is bright does, as in Kingdom Hearts II. Off: the town's sky is only made brighter, which is faster on a slow PC. It works at once, and only on your own screen. It starts on. |
| **Sun and smoke in Twilight Town** | Only on the map gm_twilight_town: the bright sun, the smoke from the chimneys, the splashing water and the sparks in the mansion's cellar, as in Kingdom Hearts II. Off can help on a slow PC. It works at once, and only on your own screen. It starts on. |
| **Names of places in Twilight Town** (list) | Only on the map gm_twilight_town: when you come into a place, its name shows for about 2 seconds, also when you are not Sora. **KH2's own picture** (how it starts): the one from your game, in English from the PC game, in Japanese with English below from the PS2 disc. **Our Japanese picture**: drawn by us, Japanese with English below, for everybody. **Plain English text**, or **Off**. **KH2's own picture** needs a new Setup: until then you see the text. Not during a boss fight or a duel. Only on your own screen. |
| **Camera shot when a boss fight starts** | KH2's own camera shots before he attacks; every fighter is put in front of him for them, and nobody is hurt, the boss neither, until they are over (5 seconds). You cannot move while you watch; any action button skips the shots, then you can. With this off you are still put in front of him, and the boss takes no damage for the first 5 seconds. The HUD is hidden during it, also the HUD of other addons. It starts on. |
| **Sephiroth's entrance** (list) | The camera when his fight starts: **KH2's own** (how it starts) or **Along his sword**, ours, which goes up along the blade to his face. Only on your own screen. This row and the next two are only there while the host has Sephiroth switched on. |
| **More feathers for Sephiroth** | Black feathers also fall when his fight starts and when he is beaten. Our own idea. Only on your own screen. It starts off. |
| **Sephiroth's last moments** (list) | When he has little health left, his song gets a little louder, up to your own music volume, and the room a little darker: **Song and room**, **Only the song**, **Only the room** or **Off** (how it starts). Our own idea. Only on your own screen. |
| **View through Xigbar's scope** | When Data Xigbar aims at you from far away you see yourself through his scope, as in Kingdom Hearts II, only with the KH2 camera. Off: your own camera stays, and Break is offered to you as well. Only on your own screen. It starts on. The row is there only while the host has him switched on. |
| **Hints in a boss fight** | When your hits no longer beat the boss (Axel's floor burns, or only the last blow of a combo is missing), a message says once in the fight what to do. Only for you. It starts on. |

**Music and sound**

| Option | What it does |
|---|---|
| **KH2 music** (list) | Only for you: the music from your own Kingdom Hearts II while you are Sora. **Only in boss fights** (how it starts): you hear the boss's song in his fight and nothing else. **Always**: field and battle music too. **Off**: none. Videos and streams with this music can be claimed or muted, so switch it off when you record. If you played an older version, your choice from there stays: it was off unless you had turned it on, and one message in your first boss fight tells you where to switch the song on. Grey until the host turns the music on. |
| **Twilight Town plays its music** | Only for you, and only on the map gm_twilight_town: Twilight Town's own field and battle music while you are Sora, and the Mysterious Tower's own song in the Tower, although **KH2 music** stands on **Only in boss fights**. It starts on, and one message says so the first time. Videos and streams with it can be claimed or muted. Grey while **KH2 music** is **Off** (then the town is silent too) or **Always** (then you hear the songs you chose, there too). |
| **Music volume** (0 to 100) | Only for you. 100 is Kingdom Hearts II's own level. |
| **Battle music from** (3 to 50 m) | Only for you. How near an enemy must be for the battle music. 12 is Kingdom Hearts II's own distance. |
| **World** (list) | The world whose music you hear. Only the worlds in your build are there. |
| **Field song**, **Battle song** (lists) | Only for you. Any of Kingdom Hearts II's songs for walking around, and any for fights: boss themes, story songs and the rest too. A build made from the PS2 disc has fewer (no songs with singing, for example). "The world's own song" goes back to the world above. The same song in both plays on through a fight. |
| **Sora's voice**, **Volume of Sora's sounds** | Only for you. |

**Gameplay** and **Drive Forms** (for the host). The host or an admin can change these, and they count for every Sora.
The host's own changes are remembered (on a dedicated server: a superadmin's); another admin's count until the map changes.

| Option | What it does |
|---|---|
| **Battle stance and lock-on from** (3 to 50 m) | How near an enemy must be for Sora's fighting pose. It starts at 12, Kingdom Hearts II's own distance. Above 12, Sora can also lock on from that far. Drive Forms always keep to 12. |
| **Dodge Roll level** (0 to 4) | How good the roll is. 0 means no roll. It starts at 4, the best one. |
| **Health** (10 to 999) | 100 is normal. |
| **Magic Points** (10 to 999) | How much magic a player can use before MP Charge. It starts at 300. |
| **Ability Points** (0 to 999) | How many abilities a player can switch on at the ability screen. It starts at 68, as much as a level 99 Sora has. What does not fit is off; Dodge Roll, High Jump, Quick Run and Aerial Dodge go off last. |
| **Uses of an item slot per life** (1 to 9) | How often you can use each slot before you respawn. It starts at 1. |
| **Strength of the spells** (1 to 3) | 1 is Fire, 2 is Fira, 3 is Firaga, and so on. It starts at 3. |
| **Curaga heals fully** | Curaga fills up the health of everyone it heals. Off: Kingdom Hearts II's own amounts, and friends get half of what the caster gets. It starts on. |
| **First Keyblade** (list) | The Keyblade new Soras start with. It starts with the Kingdom Key. |
| **Everyone holds that Keyblade** | Nobody can pick their own. |
| **Who can call a boss** (list) | **Automatic**: everyone in a game that a player hosts, only admins on a dedicated server. Or **Everyone**, or **Only admins**. Whoever is in the ring fights, no matter who called him. It starts with Automatic. |
| **Boss difficulty** (list) | How hard every boss hits you, and how hard you hit him: Beginner (his 50 %, yours 150 %), Standard (100 %, 100 %), Proud (200 %, 100 %), Critical (400 %, 125 %). It starts with Standard. A change counts from the next fight on, never in the middle of one. The boss's health and moves stay the same. Kingdom Hearts II's own Critical is 200 %, but there Sora also has only about half the health. Also on the page **Boss battles** and in the spawn menu, under the bosses. |
| **Sora's level in Data fights** (1 to 99) | Sora's own strength, defense and health from Kingdom Hearts II for that level. It starts at 99. It counts against Sephiroth too. |
| **Power Boosts** (0 to 100) | Kingdom Hearts II's item that makes Sora stronger: +1 strength each, for every Sora, only in boss fights. It starts at 0, a Sora who used none. At level 99 the first few (5 with the Kingdom Key) change nothing against a Data boss, and more than about 25 do nothing more. |
| **Size of the boss ring** (200 to 3000) | Its radius. It starts at 500, as large as Roxas' place in Kingdom Hearts II. Data Axel's and Sephiroth's rings always have KH2's size. So have those of Data Saix, Xaldin, Xigbar and Larxene where the map has room. |
| **Most fighters in one ring** (1 to 8) | The player who calls the boss and those nearest the boss fight, the others watch. It starts at 8. |
| **Level of the enemies** (1 to 99) | The Heartless' and Nobodies' own health, strength and defense from Kingdom Hearts II for that level. It starts at 1. It counts for those who come from now on. This row and the next three are only there while they are switched on. |
| **Enemy difficulty** (list) | How hard Heartless and Nobodies hit you, and how hard you hit them: Beginner (theirs 50 %, yours 150 %), Standard (100 %, 100 %), Proud (200 %, 100 %), Critical (400 %, 125 %). It starts with Standard and works at once. Bosses, duels and guns stay as they are. Kingdom Hearts II's own Critical is 200 %, but there Sora also has only about half the health. Ours keeps all of his, so they hit harder instead. |
| **How many at once** (list) | **Like KH2 (50)**, **100** or **200**. Strong enemies take more room than weak ones, as in Kingdom Hearts II: 50 is 2 to 7 of them. There are never more than 60 enemies. More can make the game slow. |
| **Who can call them** (list) | **Automatic**: everyone in a game that a player hosts, only admins on a dedicated server. Or **Everyone**, or **Only admins**. It starts with Automatic. |
| **The Sandlot** (list) | Only on the map gm_twilight_town: **Normal day** or **Day of the Struggle**, with the stage in the middle. Only the Sandlot changes, not the rest of the town. For everyone on the server, after a short dark: whoever stands where the stage comes up is put on top of it. Not during a boss fight or a duel. What was welded or tied to the ground is loose afterwards. |
| **Bars of the Drive gauge** (3 to 9) | How much Drive you can save up. It starts at 9. |
| **Every Sora's gauge** (button) | Fills the Drive gauge of every Sora, once. |
| **Drive gauge always full** | Every Sora can change into a form at any time. The form itself still runs out. It starts off. |
| **Level of the forms** (1 to 7 each) | A higher level makes the form last longer, and makes what Sora learns from it better: High Jump, Quick Run, Dodge Roll, Aerial Dodge, Glide. They start at 7. |
| **Second Keyblade** (3 lists) | The Keyblade in Sora's other hand in Valor, Master and Final Form. |

**Features on / off** (for the host). One switch for each feature. Nearly all are on at the start. Only the
host of the game or a superadmin can change them. They count for everyone and work at once. The host's choices are remembered for
the next map and the next time; on a dedicated server, a superadmin's too. If a switch is also in `server.cfg` (section 6), `server.cfg` wins.
**Twilight Town map** (under **Screen and music**) puts up the town on the map gm_twilight_town; off, there is only a plain floor.
**Enemies in Twilight Town** is off at the start. It needs **Heartless and Nobodies** and puts Kingdom Hearts II's own
groups of them on the map gm_twilight_town (section 3).
**Sephiroth** and **Sephiroth visits who hides** are there too. The second one is our own idea and starts off.
**Data Saix**, **Data Xaldin**, **Data Xigbar**, **Data Larxene**, **Gestures** and **Trinity Limit** have a switch each too. All six start on.
The last one, **More room for fast code on the server**, does for the server what **More room for fast code** does for your own game: it
counts for all the server's addons, so switch it off if another addon has trouble there.

### Your own portraits

Put PNG pictures into `garrysmod\data\kh2sora\portrait` (made at the first start). To get there, open your Garry's Mod
folder (Steam: right-click Garry's Mod > **Manage > Browse local files**), then `garrysmod` > `data` > `kh2sora` > `portrait`. The setting
**Show where it is** tells you the same in a message.
`readme.txt` there lists all names, `template.png` shows where eyes, chin and hair should be. 512 x 512 with a see-through background is good.

- `sora.png` is enough: it is used in every state. `sora_hurt.png`, `sora_low.png` and `sora_beaten.png` are extra.
- Drive Forms: `sora_valor.png`, `sora_wisdom.png`, `sora_limit.png`, `sora_master.png`, `sora_final.png`, `sora_anti.png`, each also with
  `_hurt`, `_low`, `_beaten`. Roxas: `roxas.png` and the same endings. What has no picture keeps the built-in one.
- One picture with all four faces: `sora_all.png`, `roxas_all.png`, `sora_valor_all.png` and so on. It is cut into four equal boxes: top left
  normal, top right hurt, bottom left low HP, bottom right beaten (`template_all.png`). 1024 x 1024 is good. An empty box counts as a missing
  picture, and a single file such as `sora_hurt.png` goes before the box. Another order or number of faces has to be rearranged first.
- After a change press **Reload own portraits**. A message says when a file name does not fit (`sora.png.png`, `sora.jpg`); a broken or too big
  picture is named in the console, with the reason.
- Use only pictures you may use. Nothing is sent to other players.

### Your own song in a boss fight

You can hear a song of your own in Sephiroth's fight, in place of Kingdom Hearts II's.

1. In the settings, page **Boss battles**, press **Show where it is**. That makes the folder `garrysmod\data\kh2sora\music`.
2. Put an `.mp3`, `.ogg` or `.wav` file into it. Name it with plain letters and numbers (on Linux best small letters only). At most 30 minutes and 100 MB.
3. Pick it under **Song in Sephiroth's fight**. You can also change it during the fight.

- **Use music you own. Please don't share the files with the mod.**
- Only you hear it, on your own PC. Friends hear Kingdom Hearts II's song, or their own choice. Nothing is sent to other players.
- **Do you stream or upload videos?** Songs can be claimed, and the video muted or blocked. That counts for Kingdom Hearts II's music too.
- It starts, stops and gets quieter where Kingdom Hearts II's song does, and follows **Music volume**. **KH2 music** must not be **Off**.
- The whole file repeats. To repeat only a part, put a text file with the same name beside it (`mysong.ogg`: `mysong.txt`) with two lines, in
  seconds: `start 12.5` and `end 95.25`. An `.ogg` or `.wav` hits these places best; an `.mp3` can be a little off.
  The start must be in the first 3 minutes: the later it is, the more the game can stutter for a moment each time the song goes back (a `.wav` the least).
- If the file is missing or cannot be played, you hear Kingdom Hearts II's song, and one message says why.
- Setup and updates do not touch the folder.

## 6. Console settings
Type the name, a space and the number. The host types the server settings; a dedicated server can keep them in
`server.cfg`.

**A typed setting counts only until the map changes.** Then it goes back to the start, or to what the host chose in the GMODHearts
menu. Use the menu (section 5) for what should stay.

**Features.** All of these are on at the start, except the last two and those that say so. 0 after the name turns one off, 1 turns it on. The host can also
switch them in the GMODHearts settings (section 5).

| Type this | What you get |
|---|---|
| `kh2sora_feature_drive 1` | Drive: fill the gauge by hitting enemies and picking up orbs, then change into Valor Form (3 bars, on the ground). Every form but Limit Form glows for as long as it lasts, as in Kingdom Hearts II. |
| `kh2sora_feature_master 1` | Master Form (4 bars, on the ground): two Keyblades, long air combos and Aerial Dodge. Needs Drive on as well. |
| `kh2sora_feature_wisdom 1` | Wisdom Form (3 bars): Sora shoots magic and glides over the ground. Needs Drive on as well. |
| `kh2sora_feature_limit 1` | Limit Form (4 bars): Sonic Blade, Ars Arcanum, Strike Raid, Ragnarok and more. They cost MP. Needs Drive on as well. |
| `kh2sora_feature_final 1` | Final Form (5 bars): two floating Keyblades and Glide. Needs Drive on as well. |
| `kh2sora_feature_anti 1` | Anti Form. Sometimes it comes instead of the form you picked, as in Kingdom Hearts II. |
| `kh2sora_feature_antipick 1` | Players may also choose Anti Form themselves (**Choose Anti Form yourself**, section 5). `0`: it only comes by surprise. Needs Anti Form on as well. |
| `kh2sora_feature_magic 1` | Fire, Blizzard, Thunder and Cure. A spell costs MP. When the MP is gone, MP Charge fills it up again, and you cannot cast until it is full. |
| `kh2sora_feature_curefriends 1` | Cure, Cura and Curaga heal friends near you too, other players and friendly characters. `0`: only yourself. Needs magic on as well. |
| `kh2sora_feature_magic2 1` | Magnet and Reflect. Needs magic on as well. |
| `kh2sora_feature_reflectrepel 1` | Whoever hits Reflect's barrier from close by is thrown back, as with a Guard. |
| `kh2sora_feature_guardface 1` | Sora turns to his target when he guards: the locked enemy, else the one the game picks by itself. |
| `kh2sora_feature_easyguard 0` | "Easier guard": 1 = blocking works until the guard move is over. 0 = as in Kingdom Hearts II, where the end of the move no longer blocks. |
| `kh2sora_feature_mpabil 1` | Makes the magic abilities work: MP Rage, MP Haste, Leaf Bracer, Berserk Charge and the Fire, Blizzard and Thunder Boosts. |
| `kh2sora_feature_ledge 1` | Sora grabs ledges and climbs up. |
| `kh2sora_feature_aerialdodge 1` | Normal Sora can use Aerial Dodge too, once Master Form's level is 3 or higher. With Kingdom Hearts II's screen on, each player switches it on the ability screen. |
| `kh2sora_feature_keyblades 1` | Every player picks one of Kingdom Hearts II's 24 Keyblades in the GMODHearts settings. |
| `kh2sora_feature_hud 1` | Kingdom Hearts II's screen: HP gauge, Drive gauge, the HP bar of the enemy you lock on to, the command menu with its 28 looks, and the ability screen. A build made from the PS2 disc uses the disc's smaller pictures and letters; only Sora's portrait is in HD when you also have the PC game. |
| `kh2sora_feature_abilities_a 1` | Makes the ground abilities below work: Slapshot, Dodge Slash, Slide Dash, Guard Break, Flash Step and Combo Plus. |
| `kh2sora_feature_abilities_b 1` | Makes the finishers Explosion and Vicinity Break work. |
| `kh2sora_feature_abilities_c 1` | Makes six more attack abilities below work: Upper Slash, Horizontal Slash, Finishing Leap, Retaliating Slash, Counterguard and Magnet Burst. |
| `kh2sora_feature_support 1` | Makes the support abilities below work: Second Chance, Once More, Damage Control, Combo Boost, Air Combo Boost and Defender. |
| `kh2sora_feature_items 1` | Items: Potion, Hi-Potion, Ether, Elixir, Mega-Potion, Mega-Ether and Megalixir. Use them from the command menu, standing on the ground. Used slots are filled again when you respawn. |
| `kh2sora_feature_music 1` | Players can hear Kingdom Hearts II's music: the boss's song in a boss fight, and field and battle music for whoever sets **KH2 music** to **Always**. A build made from the PS2 disc has the disc's own songs. |
| `kh2sora_feature_town 1` | Twilight Town stands on the map gm_twilight_town (section 3). `0` leaves only a plain floor there. Other maps never change. |
| `kh2sora_feature_board 1` | Players can ride the skateboard (section 3). `0` switches it off, and whoever rides gets off. |
| `kh2sora_feature_gestures 1` | Players can play gestures (section 3). `0`: nobody can. |
| `kh2sora_feature_trinity 1` | Trinity Limit, Sora's Limit when he is alone (section 3). `0`: nobody has it. |
| `kh2sora_feature_duel 1` | Two Soras can agree to a duel. |
| `kh2sora_feature_costumes 1` | Players can choose a costume or a Drive Form's clothes. `0`: everybody sees the normal clothes. |
| `kh2sora_feature_formclothes 1` | Roxas has clothes of his own in each Drive Form. `0`: everybody sees his normal clothes. |
| `kh2sora_feature_nametags 1` | Players see each other's name and health. `0`: nobody does, for example for hide and seek. |
| `kh2sora_feature_bosses 1` | Players can call a boss and fight him (section 3). `0` switches the bosses off. |
| `kh2sora_feature_axel 1` | Data Axel can be called too. `0`: nobody can call him. |
| `kh2sora_feature_sephiroth 1` | Sephiroth can be called too; the host's build must have him. `0`: nobody can call him. His fight has bright, flashing light: if you are sensitive to that, please leave it out. |
| `kh2sora_feature_saix 1` | Data Saix can be called too (section 3); the host's build must have him. His fight has bright, flashing light: if you are sensitive to that, please leave it out. `0`: nobody can call him. |
| `kh2sora_feature_xaldin 1` | Data Xaldin can be called too (section 3); the host's build must have him. His fight has bright, flashing light: if you are sensitive to that, please leave it out. `0`: nobody can call him. |
| `kh2sora_feature_xigbar 1` | Data Xigbar can be called too (section 3); the host's build must have him. His fight has bright, flashing light: if you are sensitive to that, please leave it out. `0`: nobody can call him. |
| `kh2sora_feature_larxene 1` | Data Larxene can be called too (section 3); the host's build must have her. Her fight has bright, flashing light: if you are sensitive to that, please leave it out. `0`: nobody can call her. |
| `kh2sora_boss_visit 1` | Sephiroth visits whoever hides: with two or more fighters, a player who stays more than 12 metres away from him for 10 seconds is the target of his next move, the launcher. Our own idea, not Kingdom Hearts II's, so it is off at the start. |
| `kh2sora_boss_admins` -1, 0 or 1 | Who can call a boss. `-1` is normal: everyone in a game that a player hosts, only admins on a dedicated server. `0`: everyone. `1`: only admins. |
| `kh2sora_boss_difficulty` 0 to 3 | For every boss, from the next fight on. `0`: Beginner. `1` is normal: Standard. `2`: Proud. `3`: Critical. |
| `kh2sora_feature_enemies 1` | Players can call Heartless and Nobodies (section 3). `0` sends all of them away. |
| `kh2sora_town_enemies 1` | Kingdom Hearts II's own groups of them stand on the map gm_twilight_town. Off at the start. Needs the one above on as well. |
| `kh2sora_enemy_level` 1 to 99 | Their level. `1` is normal. |
| `kh2sora_enemy_difficulty` 0 to 3 | `0`: Beginner. `1` is normal: Standard. `2`: Proud. `3`: Critical. |
| `kh2sora_enemy_limit` 1 to 500 | How many of them at once. `50` is normal, as in Kingdom Hearts II, and room for 2 to 7 of them. |
| `kh2sora_enemy_admins` -1, 0 or 1 | Who can call them. `-1` is normal: everyone in a game that a player hosts, only admins on a dedicated server. `0`: everyone. `1`: only admins. |
| `kh2sora_feature_weapons 1` | Sora can hold and use Garry's Mod weapons. |
| `kh2sora_pvp 1` | Soras can hit other players without a duel. Players who fight a boss together never hurt each other. |

**Combat abilities** (server. With the ability screen all players change their own)

With Kingdom Hearts II's screen on, all players choose their own abilities on the ability screen, as long as they have Ability
Points left. The settings below are then only what a new player starts with: players who have already picked abilities keep their own saved picks, so what you turn on here does
not reach them until they pick it themselves. With the screen off, the settings count for every Sora.
A new player starts with what fits into 68 Ability Points: Dodge Roll, High Jump, Quick Run and Aerial Dodge, what keeps Sora alive, and most of the
finishers. The rest is off until the player picks it.

| Setting | What it does |
|---|---|
| `kh2sora_ability_comboplus` 0 to 3 | That many more hits in a ground combo. Needs `kh2sora_feature_abilities_a 1`, as do the next five. |
| `kh2sora_ability_slapshot` 0 or 1 | A quick hit at a locked enemy right in front of Sora. |
| `kh2sora_ability_dodgeslash` 0 or 1 | A slash for enemies at Sora's side, or a few steps ahead. |
| `kh2sora_ability_slidedash` 0 or 1 | Sora slides to an enemy that is farther away. |
| `kh2sora_ability_guardbreak` 0 or 1 | Ends a ground combo with a strong thrust instead of the normal last hit. |
| `kh2sora_ability_flashstep` 0 or 1 | A fast dash at an enemy a few steps ahead. |
| `kh2sora_ability_upperslash` 0 or 1 | In a ground combo, press the Guard / roll button after a hit: an upward slash that throws the enemy into the air. Needs `kh2sora_feature_abilities_c 1`, as do the next five. |
| `kh2sora_ability_horizontalslash` 0 or 1 | In an air combo, press the Guard / roll button after a hit: a wide sideways slash. |
| `kh2sora_ability_finishingleap` 0 or 1 | When a ground combo is ready for its last hit, press the Guard / roll button: Sora leaps and strikes every enemy around him. |
| `kh2sora_ability_retaliatingslash` 0 or 1 | While Sora is sent flying, press the Guard / roll button: he strikes back. |
| `kh2sora_ability_counterguard` 0 or 1 | Attack right after a block: a blow that hits every enemy around Sora. |
| `kh2sora_ability_magnetburst` 0 or 1 | Ends an air combo by pulling enemies in, then blasting them away. It needs an enemy at your side or behind you, or a locked enemy a few steps away; against one right in front you get the normal last hit. |
| `kh2sora_ability_explosion` 0 or 1 | Ends a ground combo with a blast around Sora. Needs `kh2sora_feature_abilities_b 1`, as does the next one. |
| `kh2sora_ability_vicinitybreak` 0 or 1 | A finisher that hits enemies all around Sora. |
| `kh2sora_ability_itemboost` 0 to 3 | Healing items heal half as much again, for each copy. Needs `kh2sora_feature_items 1`. |
| `kh2sora_ability_aircomboplus` 0 to 3 | That many more hits in an air combo. |
| `kh2sora_ability_finishingplus` 0 to 3 | That many more finishers in a row. |
| `kh2sora_ability_negativecombo` 0 to 3 | That many fewer hits before the finisher. |
| `kh2sora_ability_combomaster` 0 or 1 | Combos go on even if you miss. |
| `kh2sora_ability_aerialsweep` 0 or 1 | From the ground, Sora leaps at a locked enemy above him with a sweeping hit. |
| `kh2sora_ability_aerialspiral` 0 or 1 | In the air, Sora spins forward to reach an enemy that is far away. |
| `kh2sora_ability_aerialfinish` 0 or 1 | Ends an air combo with KH2's Aerial Finish instead of the normal last hit. |
| `kh2sora_ability_aerialdive` 0 or 1 | From the ground, Sora leaps at a locked enemy above him, from farther away. |
| `kh2sora_ability_secondchance` 0 or 1 | A deadly hit leaves Sora 1 health, if he had more than 1. Needs `kh2sora_feature_support 1`, as do the next five. |
| `kh2sora_ability_oncemore` 0 or 1 | The same for a deadly hit while Sora still reels from the last one. |
| `kh2sora_ability_damagecontrol` 0 to 2 | Half damage at a quarter of his health or less. With 2: at half of his health or less. |
| `kh2sora_ability_comboboost` 0 to 3 | The last hit of a ground combo is stronger the longer the combo was. |
| `kh2sora_ability_aircomboboost` 0 to 3 | The same for the last hit of an air combo. |
| `kh2sora_ability_defender` 0 to 3 | More defence at a quarter of his health or less, only against another Sora's Keyblade. |

**Only for you** (saved on your PC)

| Setting | What it does |
|---|---|
| `kh2sora_fast_code 0` | No extra room for fast code (section 5). `1` is normal. The host's own for the server: `kh2sora_fast_code_server 0`. |
| `kh2sora_layout jp` or `west` | The control scheme, Japanese or American (`west`): which of Circle and Cross attacks, and which jumps. |
| `kh2sora_camera_auto 0` | The camera stops turning by itself. `1` is normal. |
| `kh2sora_boss_arena 0` | You see boss fights on the normal map (in the hidden arena always the boss's own arena). `1` is normal: in the boss's own arena. |
| `kh2sora_boss_dark 0` | Your map stays bright behind Data Axel's wall of fire. `1` is normal: it gets dark there. |
| `kh2sora_boss_shadows 0` | No shadows in the boss's own arena, which is faster. `1` is normal. |
| `kh2sora_town_shadows 0` | No shadows on the streets of the map gm_twilight_town, which is faster. `1` is normal. |
| `kh2sora_town_glow 0` | No soft glow on the map gm_twilight_town: its sky is only made brighter, which is faster. `1` is normal. |
| `kh2sora_town_effects 0` | No sun, smoke, splashing water and sparks on the map gm_twilight_town. `1` is normal. |
| `kh2sora_town_music 0` | The map gm_twilight_town does not play its music by itself. `1` is normal. |
| `kh2sora_town_names` 0 to 3 | The names of the places on the map gm_twilight_town: `1` is normal, Kingdom Hearts II's own picture. `2`: our Japanese picture, `3`: plain English text, `0`: none. |
| `kh2sora_feet` 0 to 3 | How every Sora stands on stairs and slopes, only on your screen. The higher foot is raised and the knee bends. `1` is normal, our softer way: the whole shoe lies on the step or slope. `2`: exactly as in Kingdom Hearts II, where the shoe stays level and its tip may go into the ground. `3`: as `1`, and both feet on the ground when he stands still. `0`: off. |
| `kh2sora_board_tilt 0` | Riders on the skateboard stand level on a hill, as in Kingdom Hearts II. `1` is normal: they lie along the ground. |
| `kh2sora_boss_intro 0` | No camera shots at the start of a boss fight; you are still put in front of him, and he takes no damage for the first 5 seconds. `1` is normal. |
| `kh2sora_boss_entrance own` | Sephiroth's fight starts with our camera, which goes up along his sword to his face. `kh2` is normal: Kingdom Hearts II's own. |
| `kh2sora_boss_feathers 1` | Black feathers also fall when Sephiroth's fight starts and when he is beaten. `0` is normal, as in Kingdom Hearts II. |
| `kh2sora_boss_mood` 0 to 3 | When Sephiroth has little health left: `1`: his song gets a little louder and the room a little darker, `2`: only the song, `3`: only the room. `0` is normal, as in Kingdom Hearts II. |
| `kh2sora_boss_scope 0` | When Data Xigbar aims at you, your own camera stays. `1` is normal: you see yourself through his scope, as in Kingdom Hearts II. Break is offered either way. |
| `kh2sora_boss_hints 0` | No message in a boss fight about what to do when your hits no longer beat him. `1` is normal. |
| `kh2sora_snd_voice 0` | No voice for Sora. `1` is normal. |
| `kh2sora_snd_gain 0.5` | Volume of Sora's sounds, from 0 to 1. |

## 7. Play with friends
1. **Everyone installs GMODHearts and builds Sora from their own Kingdom Hearts II**, also the host. Use the same
   GMODHearts version.
2. The host starts a game with more than one player (the player count is at the right of the **Start New Game** screen),
   and friends join as for any Garry's Mod game.
3. Each player ticks **Become Sora** on their own PC. There can be several Soras, and others can play as normal players.

**Running a dedicated server?** The server needs a finished build too. Without one, Sora does not work there for anyone,
also not for players who have a build. Run Setup on your own PC with Kingdom Hearts II, copy your finished `kh2sora` folder
into the server's `garrysmod\addons` folder, and restart the server. (Setup can also build straight into a server's folder with
`Setup.cmd -GMod "<folder>"`, but only if that folder has Garry's Mod's model tools, `bin\win64\studiomdl.exe`. Most servers do
not have them, and we have not tested this.) If the build is missing or incomplete, the server's console says so at the start, and a player who picks Sora
gets a message.

**Twilight Town on a dedicated server:** the server needs a finished build of this version and the map. The `kh2sora` folder you copy has both. If your
server has an older one, run Setup again and copy the folder again: places that are missing in the server's build are closed for everyone. Then start the server with `+map gm_twilight_town`, or type `changelevel gm_twilight_town` into its
console. If its build has no Twilight Town, everyone stands on a plain floor, and the server's console says why.

**Bosses on a dedicated server:** only admins can call a boss there, because the ring puts everyone who does not fight outside. To
let every player call one, set **Who can call a boss** to **Everyone** (settings, page Gameplay; a superadmin's choice is remembered) or put
`kh2sora_boss_admins 0` into `server.cfg`. For no bosses at all: `kh2sora_feature_bosses 0`.

**Heartless and Nobodies on a dedicated server:** only admins can call them there too. To let every player, set **Who can call them** to **Everyone** (settings, page Gameplay) or put
`kh2sora_enemy_admins 0` into `server.cfg`.

**Bosses in a game you host:** everyone who joins can call a boss, and the ring puts everyone who does not fight outside. If you want
to decide that yourself, set **Who can call a boss** to **Only admins** (settings, page Gameplay). Everyone who joins can call Heartless and
Nobodies too: for those it is **Who can call them**.

**If you host (a game for friends or a dedicated server),** also switch off downloads straight from your PC or server: put
`sv_allowdownload 0` into `garrysmod\cfg\listenserver.cfg` (your own game) or `server.cfg` (dedicated server). GMODHearts never
sends your built files, but a player with a modified game may be able to ask the engine for files; we have not tested that.
Garry's Mod's own wiki also warns that such players can slow a server down this way.
What you lose: players cannot download custom maps or add-on files straight from you. If your server uses FastDL
(`sv_downloadurl`), it may stop too: Valve's instructions for FastDL ask for `sv_allowdownload 1`. We have not tested that either.
Steam Workshop downloads are a separate system.

Good to know:
- **Everyone uses their own build.** The server never sends anyone's built files. The server decides what is possible, for
  example which Keyblades can be picked; your own PC draws and plays it.
- A friend **without** a build can join, but sees a normal Garry's Mod character (Kleiner) instead of Sora.
- A friend with **another** build (another GMODHearts version, for example) can play. Their own swings show a little late. A
  message says so once per map. A build from the PC game and one from the PS2 disc play together.
- Soras cannot hurt friends or friendly NPCs unless the host turns on `kh2sora_pvp 1`, or two players agree to a duel.
- **Cure heals your friends too**, players who are not Sora and friendly characters as well. The stronger the spell, the farther it reaches: Cure
  about 3 metres, Cura 6, Curaga 12. Curaga fills up everyone's health. In a duel it heals only yourself, and with `kh2sora_pvp 1` only you and those who
  fight a boss with you. In a boss fight, Cure, Cura and Curaga all fill up the health at the usual levels, because Sora's magic is much stronger there; players
  outside the fight cannot heal the fighters with them. Nothing heals a Sora in Anti Form. The host can switch it off: **Cure heals friends too** (Features on / off).
- **Duels** (on at first; the host can turn them off: `kh2sora_feature_duel 0`): both are Sora with the Keyblade out, and stand close together. One presses
  E or Triangle, the other accepts. In chat, `!accept`, `!decline` and `!surrender` work too.
- **Names:** you see the others' names and health over their heads. Each player chooses the look, or switches them off, on the page **Screen and
  controls**. For hide and seek, the host switches **Names over players** off (Features on / off). With Spike for Garry's Mod installed too, its own names are shown and
  these stay off, until you type `spike_nametags 0`.
  They are there only in Sandbox and in game modes made from it. If such a mode draws names of its own (DarkRP, for example), the host switches **Names over players** off.
- **Costumes:** everyone can wear another one. A friend whose build is from before the costumes sees normal Sora. The same goes for a Drive Form's clothes.
- **In a boss fight** the fighters are always friends: no duels, and they cannot hurt, push away or lock on to each other with
  Sora's attacks, also with `kh2sora_pvp 1`. A Mega item heals all of them. After the fight everything is as before.

> **Please do not share your built files.** Do not send the finished `kh2sora` folder to friends or upload it to the
> Workshop, FastDL or a file host. Copying it to your own server is fine. It is made from the game's own data. Everyone builds their own.

## 8. Something is wrong
Messages from GMODHearts in the console start with `kh2sora:`. What GMODHearts tells you in the game stands in a box above the command menu, or in the chat
when that box cannot be shown. Missed one? Look for `kh2sora: MESSAGE` in the console.

| What you see | What to do |
|---|---|
| There is no GMODHearts in the Utilities tab | Check that the folder is exactly `garrysmod\addons\kh2sora`, not a folder inside another folder. Restart Garry's Mod. |
| I am Kleiner (a man in a lab coat), or the console says `model=kleiner fallback=1` | Sora is not built on this PC, or on the server. Close Garry's Mod, start `Setup.cmd` and wait for `Setup done`, then start Garry's Mod again. |
| A message says `This server has no GMODHearts build` or `build is incomplete` | The server's owner must run Setup on the server, or copy their own finished `kh2sora` folder to it, and restart it (section 7). Nothing is wrong on your PC. |
| A message says `Your GMODHearts build is not the same as this server's` | You and the server built from different versions. You can play; your own swings show a little late, and what is new in the server's version may be missing for you. To fix it, ask the owner which version they use and run Setup again with that one. |
| A message says `Your PC has no GMODHearts build`, `Your GMODHearts build has no Sora model` or `Your GMODHearts build is incomplete` | Run Setup on your PC (again), then restart Garry's Mod. |
| A message says `Your GMODHearts build has no Data Axel` | Your build is older than this boss, so you see a stand-in and cannot see or hear his attacks. Get the newest GMODHearts, run Setup and restart Garry's Mod. |
| A message says `The game may run slower this time` | Garry's Mod had bad luck at this start: it found no room for its fast code. If it lags, close Garry's Mod and start it again: that can help. |
| Other Soras look like Kleiner, or Sora is a red ERROR sign | Your PC has no build. Same fix. |
| Sora does not attack | Take the Keyblade in hand: scroll the mouse wheel to it, or click it under spawn menu > **Weapons > GMODHearts**. If the console says `no combo data`, build again. |
| No sound from Sora (`SOUND off`) | Build again. Do not move files out of the `kh2sora` folder. Check `kh2sora_snd_gain`. |
| No sparks or sword trail (`FX no data`) | Build again. |
| The console says `COSTUME no ... in this PC's build: drawn as normal Sora`, or **Costume** is grey | Your build has no costumes, or not this one. Get the newest GMODHearts, run Setup and restart Garry's Mod. If Setup says that a costume could not be made, a mod may have changed the game's files: let your launcher verify or repair the game first. For Roxas the four worlds are always grey; he can wear the Drive Forms' clothes. |
| There is no **Costume** on the page **Sora** | The host has switched the costumes off: settings, page **Features on / off**, **Costumes** (`kh2sora_feature_costumes 0`). |
| A friend does not see my costume | Their build has no costumes: they run Setup again. Or the host has switched the costumes off. |
| Roxas keeps his normal clothes in a Drive Form, or **Roxas's Drive Form clothes** is grey | Your build is from before them: get the newest GMODHearts, run Setup and restart Garry's Mod. The switch is only for Roxas: with Sora it is always grey. |
| I do not see the others' names | You are alone, or the host has switched **Names over players** off, or yours are off (GMODHearts settings > Screen and controls), or this is another game mode: they are there only in Sandbox and in modes made from it. In a boss fight you see only those who fight with you. |
| A boss is fought on the map, not in his own arena | See "The arenas" in section 3. |
| `gm_twilight_town` is not in the list of maps | Your GMODHearts is older than this map. Get the newest one, run Setup and restart Garry's Mod. |
| I stand on a plain floor and read `Run Setup to see Twilight Town` | Your build is from before the town, or could not make it. Run Setup again and restart Garry's Mod. If the message says that yours is not the same as the server's, ask the owner which version they use. |
| Everyone stands on a plain floor in Twilight Town | The host's or server's build has no town: the owner runs Setup again. Or the host has switched **Twilight Town map** off (Features on / off). |
| I read `Run Setup to see the rest of the town` | Your build does not have the place behind this way, or not the same one as the server. Run Setup again and restart Garry's Mod. Until then the way stays closed for you; the rest of the town works. |
| I read `This way is closed right now` | A boss fight is going on close by: it opens again after the fight. If there is no fight, the place is missing in the host's or server's build: the owner runs Setup again. |
| A message says `There is no room at the other side of this door just now` | Other players or props stand where you would arrive. Wait a moment, or ask them to step aside. |
| A message says `The hidden arena is still in use` | A boss fight there has only just ended. Call him again in a moment. |
| I came through a door and I am off the skateboard | That is how it works in Twilight Town: a way with the dark ends the ride. Get on again. |
| **Get on** (skateboard) is grey | The line at the bottom says why: you are in a Drive Form, a fight, a seat, the water or the air, for example. If it says **Not in your build**, run Setup again. |
| A gesture is grey, or nothing happens | Choose it, and a message says why: you are in the air, the water, a fight or a Drive Form, for example. If it says **Not in your build**, run Setup again. If it says **Not in the host's build**, the host runs Setup again. |
| Twilight Town has only plain colours | For a moment after you come into a place: your PC is still loading its pictures. If they stay plain, its pictures are missing in your build. Run Setup again; if it says at its end that something of Twilight Town is missing, follow that line. |
| Data Axel is not on the page **Boss battles** | The host's build is from an older version: the host runs Setup again. Or the host has switched **Data Axel** off (Features on / off). |
| Data Saix, Xaldin, Xigbar or Larxene is not on the page **Boss battles** | The host's build is from an older version: the host runs Setup again, with the new kit (section 2). Or the host has switched this boss off (Features on / off). |
| Data Axel's health bar is empty, but he does not fall | The floor still burns. Put the fire out first (section 3): keep hitting him, and when he vanishes into the flames, wait in the middle for **Burst Frontier**. |
| The fire in Data Axel's fight is too bright | Lower **Brightness of the light effects** (GMODHearts settings > Screen and controls). |
| Sora does not roll | Roll while moving; standing still he guards. If you played an older version, Dodge Roll may be off in your saved abilities: open the ability screen (press OPTIONS shortly, or **Abilities** in the GMODHearts settings), go to **Dodge Roll** and switch it on. If there are not enough Ability Points left, switch another ability off first. Also check that the host's **Dodge Roll level** is not 0. |
| The pad does nothing | See **Controller** in section 2. If the console says `kh2pad module not installed`, start `Setup.cmd` again and read its line about the controller file. |
| My PlayStation controller's buttons are mixed up, or it acts like a keyboard | On Windows, **Steam Input** must be **off** for a PlayStation controller. When it is on, Steam sends Garry's Mod keys and mouse, and the Kingdom Hearts II buttons get mixed up. Switch it off in **Steam > Settings > Controller**, then start Garry's Mod again. (This is not for the Steam Deck: see its own row.) |
| The camera or buttons react twice, or a message about `joystick` appears | Garry's Mod reads your pad too. Type `joystick 0` (not on a Steam Deck or Linux). To use a pad in Garry's Mod without Sora later, type `joystick 1`. |
| A setting in the GMODHearts settings is grey | The help at the bottom says why. The host switches features on and off on the page **Features on / off**. |
| Another addon behaves strangely, or Garry's Mod got unstable, since GMODHearts is installed | Switch off **More room for fast code** (GMODHearts settings > Screen and controls); the host also **More room for fast code on the server** (Features on / off). If that helps, please tell us which addon it was. |
| It lags, or boss fights and big effects stutter | First switch your other addons off to test (main menu > **Addons**); if it runs well then, switch them on again a few at a time. Next, use the 64-bit Garry's Mod (Steam > Garry's Mod > Properties > Betas > `x86-64`), and check that **More room for fast code** is on (settings, page **Screen and controls**). In boss fights, switch off **Shadows in the boss arena** (same page); it helps most with many players. Then close Garry's Mod and start it again: now and then one start is slower than the next. |
| I play on a Steam Deck | Nobody has tested it on a real one for us yet. **Make your Sora on the Deck itself:** download `GMODHearts-...-SteamDeck.tar.gz` from the release page, extract it in Desktop Mode, open the folder `GMODHearts` and double-click **GMODHearts Setup**; `READ-ME-FIRST.txt` in it has each step. **Or take him there from a Windows PC:** run Setup on the PC, then press **Copy for my Steam Deck** in its window and choose a USB stick or SD card (as text: `Setup.cmd -Deck "E:\"`). On the Deck, in Desktop Mode, open the folder `GMODHearts-for-my-Steam-Deck` and double-click **Copy GMODHearts to this Deck**. It finds Garry's Mod, copies, and checks every file; `READ-ME-FIRST.txt` there has each step. The copy is made from your own game, for your own Deck: please do not share it. One player told us that GMODHearts runs there, sometimes well and sometimes slowly. Try the tips for lag in the row above, first of all a new start of the game. **Controls** (also not tested by us): in Steam's controller settings for Garry's Mod choose a **Gamepad** layout; with **Keyboard and Mouse** the Deck sends keys, and this cannot work. If the controller still does nothing, type `joystick 1`. A attacks and B jumps; for the other way round set **Control scheme** to **Japanese** (settings, page **Screen and controls**) or type `kh2sora_layout_gmod jp`. While you are Sora, Garry's Mod's own controller buttons (weapon switch, spawn menu) rest; put those keys on the back buttons in Steam. The Menu button always opens Garry's Mod's menu. For the GMODHearts settings hold **L1** and press **View**; **Abilities** is in there too. View alone is the item menu. (Elsewhere in this guide that is "hold OPTIONS".) **With Proton** (your choice, not tested by us; one player told us that the controls feel better): the copy brings our controller file along if your PC has it. In Steam, for Garry's Mod: **Properties > Compatibility**, choose a Proton version; **Properties > Betas**, choose **x86-64**; and a **Gamepad** layout. Then B attacks and A jumps at first (**Control scheme** changes it). Without Proton that file does nothing. If a button is wrong: type `kh2sora_debug_pad 1`, hold it for a second and send us the lines with `PAD raw`. |
| A Potion was used up at full health | That is how it works in Kingdom Hearts II. |
| I cannot cast a spell | Wait until MP Charge is over, and hold the Keyblade. |
| I change into a Drive Form, but Sora keeps his normal clothes | Another addon can stop GMODHearts from drawing the form. Switch your other addons off to test (main menu > **Addons** > **Disable All**) and start the game again. If the form looks right then, switch them on again a few at a time to find the one. If it still looks wrong, run Setup again. |
| I picked a form and became a black Sora | That is Anti Form. In it nothing heals you, and you take more damage. |
| Anti Form is not in the Drive list | That is how it starts, as in Kingdom Hearts II. Switch on **Choose Anti Form yourself** (settings, page **Abilities, items and magic**). If that is grey, the line at the bottom says why. |
| There is no **Heartless and Nobodies** in the spawn menu | The host's or the server's build does not have them: run Setup there again. Or the host has switched them off (page **Features on / off**). |
| A message says `This enemy is not in the server's build` | The host's or the server's build is older than this enemy. Run Setup there again. |
| Sephiroth is not on the page **Boss battles** | The host's build is from an older version: the host runs Setup again. Or the host has switched **Sephiroth** off (Features on / off). |
| I cannot press **Block** in Sephiroth's fight | It works only on the ground, and only for half a second. Press E, Triangle or Y when the green sign appears on him. |
| My magic does nothing to Sephiroth | Fire, Blizzard and Thunder never hurt him, as in Kingdom Hearts II. |
| My health was suddenly gone in Sephiroth's fight | That is Heartless Angel. Hit him before the halo is over your head (section 3). |
| Sephiroth's fight is too bright | Lower **Brightness of the light effects** (GMODHearts settings > Screen and controls). The white of his Flash stays. If flashing light can harm you, please leave this fight out. |
| I hear Kingdom Hearts II's song in Sephiroth's fight, not mine | One message says why: the file is missing, has a name with special letters, or is too long. See "Your own song in a boss fight" (section 5). |
| **Upper Slash** does not come | Your last swing must have hit, also with **Combo Master**. When the next hit would be the last of the combo, **Finishing Leap** comes instead, if you have it on (section 4). |
| No enemies stand in Twilight Town | They are off at the start: the host switches on **Enemies in Twilight Town** (page **Features on / off**; **Heartless and Nobodies** must be on too). Beaten ones come back only after you have been in three other places. |
| A setting says `refused` or `admin only` | Only the host or an admin can change it; the switches for the features only the host or a superadmin. |
| Valor Form or Master Form has no Keyblades in his hands | Your build is older than the addon, or you and the server have different GMODHearts versions. Run Setup again; everyone on a server should use the same version. |
| Master Form is not in the Drive list | The host switches on **Drive Forms** and **Master Form** in the GMODHearts settings (section 5). |
| I pick a Keyblade, but still hold the Kingdom Key | The host switches on **Choose a Keyblade** in the GMODHearts settings (section 5). If it is on, **Everyone holds that Keyblade** may be ticked, or the server's build has no Keyblades. |
| A look in the **Look** list is grey | It is not in your build. Run Setup again. |
| The ability screen does not open | The host switches on **Kingdom Hearts II's screen** in the GMODHearts settings (section 5). You must be Sora and alive, with no other menu open. |
| Left mouse button or Circle does not attack | With Kingdom Hearts II's screen on, choose **Attack** in the command menu first (mouse wheel or D-pad). |
| The Kingdom Hearts gauges do not show | The host switches on **Kingdom Hearts II's screen** in the GMODHearts settings (section 5). If the console says `no hud bake`, build again. |

**Not in GMODHearts yet:** summons, Kingdom Hearts II's other bosses, and most of the enemies from Kingdom Hearts II.

**Not supported yet:** riding lifts and moving platforms (the tram in Twilight Town works), conveyor belts, crawling under low openings, and pushing
loose objects by walking into them.

To ask for help, add `-condebug` to Garry's Mod's launch options (Steam > Properties > General), play until it happens,
and send the lines that start with `kh2sora:` from `garrysmod\console.log`. Do not send built files.

## Credits
*Kingdom Hearts II Final Mix* is by Square Enix and Disney. Garry's Mod is by Facepunch Studios. The full credits are in
the release's credits file.
