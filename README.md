# Consuming Shadows

A top-down hack and slay: cut back the living dark that drinks the colour from the land.

**Play:** https://stewie-steward.github.io/consuming-shadows/

Three looks in Settings > Video: painted, retro (plain shapes) and Retro 2 (the first painted look, kept as it was).

## Rules
- Pick the samurai (katana) or the archer (long bow).
- Every province is laid out new in one of eight lands: autumn forest, bamboo grove, snow pass, burnt village, black marsh, lantern village, rice fields, blossom shrine. Every fifth is the Void, with its own creatures and the Eclipse at its lantern.
- Kills give experience. Each level is a point for the skill tree: longer whirlwind, armour thorns, magic reflection, bigger volley and more.
- A trader waits at the start of the province after each Void. He sells gear, unseen pieces and tea for gold.
- Find the lantern, cut down its guards and stand beside it: it lights again and the colour returns.
- The Unlit leave gold and gear. Gear in four ranks changes your damage, life, speed, critical hits and skills; thirteen named pieces change how you fight. Armour thorns hurt whoever hits you up close; magic reflection hurts whoever hits you from afar (it comes from the skill; gear adds only a few percent). Creatures that lost life show a violet life bar.
- Side chambers off the path hold more of the Unlit.
- A creature that swells and glows red is about to strike.
- If you fall you try the province again. You lose a fifth of your gold and keep your gear.
- Your run is kept at the start of every province.

## Controls
| | Keyboard and mouse | Touch | Gamepad |
|---|---|---|---|
| Walk | WASD or left click | left thumb | left stick |
| Attack (hold to draw the bow) | click an enemy, or Shift + click | ATTACK | X or right trigger |
| Block / volley | right click | BLOCK / VOLLEY | LB |
| Dash / arrow rain | 1 | DASH / RAIN | Y |
| Whirl / snare | 2 | WHIRL / SNARE | RB |
| Dodge | Space | DODGE | B |
| Tea (healing) | Q | TEA | cross up |
| Bag | I | BAG | Back |
| Skills | T | SKILLS | cross left |
| Trade (near the trader) | E | TRADE | cross down |
| Pause | Esc or P | pause button | Start |

F1: tuning sliders. F3: frames per second.

## Multiplayer
Two to four players go through the same provinces together, over the [play hub](https://github.com/stewie-steward/play-server). Everybody picks a hero there, the samurai or the archer.
- Everybody gets the experience, gold on the ground counts for everybody, and gear is rolled for each hero.
- There are more creatures, and they are tougher, the more heroes there are.
- A fallen hero gets up again when a friend stands beside them for 3 seconds, or when the lantern is lit. When all have fallen, the province begins again and a fifth of the gold is gone.
- Nothing pauses. Whoever loses the connection comes back into the running match; after 20 seconds the others go on without that hero until then.

## Leaderboard and replays
Every lantern you light puts your run into the leaderboard. A finished province can be copied as a replay code and watched from Settings > Replay or from the leaderboard.

## Build
Open the folder with Godot 4.8 (standard edition).

## Licence
Code and art of this game: all rights reserved. Made with the Godot Engine (MIT licence, see THIRD-PARTY.txt).

## Development

This repository is a mirror: the game is developed elsewhere and published here as full source, so changes made directly here are not kept.

Godot 4.8, standard edition (GDScript). The browser version on the `gh-pages` branch is the `Web` export preset:

```sh
godot --headless --export-release Web build/web/index.html
```
