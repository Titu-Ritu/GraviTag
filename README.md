# GraviTag

A multiplayer tag game for Roblox where players walk on walls and ceilings. It's built in Luau, with about 12,800 lines across 42 scripts.

Players queue for 1v1, 4, 6 or 8-player lobbies. One random player becomes the tagger, and tagging someone passes it on. The player who spends the least total time as the tagger wins. Every surface in the arena can be climbed, so chases go up walls, across ceilings and around corners.

[![Watch the GraviTag gameplay video](https://img.youtube.com/vi/aU_YTc41_88/maxresdefault.jpg)](https://www.youtube.com/watch?v=aU_YTc41_88)

*Click the image to watch the gameplay video on YouTube.*

## Features

- **Surface-walking gravity system:** the game's signature mechanic. A spring holds the player at hover height above the current surface, and world gravity is cancelled with a VectorForce. Concave corners are detected with forward probes, and on convex edges the player wraps around. Momentum carries through every transition.
- **Server-authoritative matches:** queues, a role-spin intro, a separate arena instance per match, distance-based tag detection (nothing is trusted from the client), no instant tag-backs, and tagger speed that scales with lobby size
- **Cross-platform input:** PC, gamepad and touch controls, with buffered actions (sprint, jump, slide, toggle gravity)
- **Progression and economy:** currency (GraviCoins) and XP rewards based on placement and tags, level-ups, rank-locked exclusive cosmetics, and a season pass
- **Cosmetics:** trails, titles, emotes and gravity or tag effects, with a shop, inventory and live previews
- **Reliable player data:** session-locked DataStore saves using UpdateAsync, so two servers never write the same profile. If a load fails, the player gets a temporary profile that is never saved, which prevents data loss.
- **Safe monetization:** Robux purchases are granted only from Roblox's own receipt and game-pass signals. Receipt processing is idempotent.

## Architecture

| Area | Location |
|---|---|
| Match flow and tagging | `ServerScriptService/Services/MatchService.luau` |
| Player data and saving | `ServerScriptService/Services/PlayerDataService.luau` |
| Rewards and levelling | `ServerScriptService/Services/ProgressionService.luau` |
| Purchases | `ServerScriptService/Services/MonetizationService.luau` |
| Surface walking | `StarterPlayer/StarterPlayerScripts/Controllers/GravityController.luau` |
| Movement, input and camera | `StarterPlayer/StarterPlayerScripts/Controllers/` |
| Menus, shop and match UI | `StarterPlayer/StarterPlayerScripts/Controllers/UI/` |
| Shared configuration | `ReplicatedStorage/GraviTag/Config/` |

## Repository Structure

The `src/` folder mirrors the game's Explorer hierarchy in Roblox Studio. File suffixes show where each script runs:

| Suffix | Roblox class | Runs on |
|---|---|---|
| `.server.luau` | Script | Server |
| `.client.luau` | LocalScript | Each player's client |
| `.luau` | ModuleScript | Wherever it is required |

When a folder has the same name as a script (for example `Renderer25D/` next to `Renderer25D.client.luau`), it holds that script's child modules.

**Technologies:** Luau, Roblox Studio, DataStoreService, MarketplaceService, physics constraints
