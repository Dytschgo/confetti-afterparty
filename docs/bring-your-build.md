# Bring Your Build

Your three active skills become Ultras against the Proprietor. Choose up to two boss passives separately. You can fight with empty slots and still use Curtain Call, Rift Tear, rolls, Sun Tonics and ripostes.

## Before the duel

Press **B** at the **Before the Fight** counter in Confetti Works or beside the armed Master Detonator. At the counter, **E** opens fight supplies for an **Extra Sun Tonic** or a **Second try**.

- In **Skill tree**, press **V** or controller **Y** to switch between cleaning and combat details. Spend skill points on levels. On a fresh save, unlock Find for 1 SP before choosing an active. Find keeps its own key in the rooms.
- In **Loadout**, drag actives onto **Q**, **C** and **X** and boss passives onto **I** and **II**. Select a slot with the keyboard or controller to fill, swap or empty it. The same five slots appear below the skill tree in the rooms.
- During the fight, press **Esc** and choose **Prepare next attempt**. After a loss or a win, choose **Change fight kit**. **Resume** keeps your current attempt intact. A restart, retry or second-half start uses the new kit.

## Ultras

Land hits with the gun or blade to fill the shared meter. **C** selects the next equipped Ultra and **X** casts it. An interruption before release leaves your charge intact. You need at least 30 seconds between releases. With no Ultra equipped, the meter stays hidden.

Each active has six levels. The displayed power rises from 60% through 68%, 76%, 84% and 92% to 100%. Levels 3 and 6 also improve the skill's special effect.

| Ultra | When to use it | Levels 1 and 2 | Levels 3 to 5 | Level 6 |
| --- | --- | --- | --- | --- |
| Annihilator | Hit during recovery for double stagger. | 10 stagger total | 15 | 20 |
| Solar Guillotine | Time the last hit for recovery or stagger. | +10% finisher damage | +25% | +40% |
| Chrono Singularity | Slow the Proprietor to make room for a dodge or shot. | 0.85 s | 1.10 s | 1.40 s |
| Typhoon Servitors | Recover stamina during the cast. | 18 stamina | 30 | 42 |
| Prism Ricochet | Shoot the core or exposed armor during the cast. | +40% weak-point damage | +70% | +100% |
| Juggernaut Express | Clear floor hazards and build damage with successive hits. | +4% per hit, 1 clear | +7%, 2 clears | +10%, 3 clears |

## Boss passives

Raise two [neighbouring active skills](progression-economy.md#skill-points) to level 3 to unlock their shared passive for free. All unlocked passives can trigger while cleaning. Only those in **I** and **II** can trigger in combat. Each starts ready and has its own cooldown. At levels 1, 2 and 3, the wait is 45, 35 and 25 seconds respectively.

| Passive | How to trigger it in the arena |
| --- | --- |
| Overdrive | Drop below 25% stamina to recover twice as fast for five seconds. |
| Shockwave | Land Rift Tear during recovery for 12 extra stagger. |
| Supernova | Riposte to detonate the exposed core for up to 40 extra damage. |
| Disco Ball | Destroy a crane to reflect beams into the swarm. |
| Magnet | Hit with the blade while low on ammunition to recover up to four extra tickets. |
| Time Warp | Jump a ground wave for extra Ultra charge. |

Try **Chrono Singularity** and **Juggernaut Express** at level 3. Together they unlock **Time Warp**. Equip it in a boss slot and jump over the [Proprietor's waves](proprietor-fight.md#reading-the-clock) to recharge faster.

## Verification and tuning

[Boss build](../game/campaign/boss_build.gd) reads the equipped skills for each attempt. [Skill ring](../game/campaign/skill_ring.gd) defines level costs, pairs and cooldowns. The [build checks](../verify/focused/boss_build.gd) cover cast effects, [passive checks](../verify/focused/skill_passives.gd) cover triggers, and [factory host checks](../verify/focused/factory_host.gd) cover the campaign handoff.

From a Windows checkout with Godot set up, run

```powershell
./scripts/verify-focused.ps1 -Case boss-build,skill-passives,factory-host,boss-entry,boss-fairness
```

The [practice save generator](../scripts/make_fight_pretest.gd) is a separate developer tool. Its `--check` mode spends SP and saves a scripted win, so use a disposable copy. The old practice ZIP and its launchers belonged to a separate playtest. Use [the Windows game](../README.md) for the campaign.
