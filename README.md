# 🎁 Unwrap 1,000,000 Gifts (Roblox / Luau)

A cozy 1–4 player co-op finite incremental & toy-factory automation game built for **Roblox** using strict **Luau** — the direct sequel to [*Wrap 1,000,000 Gifts*](https://github.com/HakanY33/wrap-1000000-gifts).

It's Christmas morning! Santa shrunk your squad to toy-size inside a giant cozy living room and spilled **1,000,000 presents** under the Christmas tree. Work solo or with up to 3 friends to unwrap every single gift, build a shared wooden toy-factory conveyor, and fill the Giant Toy Chest!

> **Live Experience:** `Place ID: 132251131771076` · **Universe ID:** `10790833059` · **Version:** `v2.0`

![icon](https://github.com/HakanY33/unwrap-1000000-gifts/blob/main/icon.png?raw=true)

## ✨ Key Features
- **Giant Toy-Sized Living Room (`880×880`):** Honey parquet floor, Scandinavian rug, glowing PBR Christmas tree, giant red velvet Santa sack, roaring stone fireplace with progressive 4-stage PBR Toy Chest, frosted North Pole windows with non-blooming aurora beams, and a floating Timber Attic Lobby.
- **Carvable 1,000,000-Gift Mountain:** 695 physically carvable gift blocks around the giant tree that melt away from `1,000,000` down to `0`, plus 17 generated PBR 3D toy, prop, and tool meshes.
- **Shared Co-op Toy-Factory & Role-Typed Ghost Placement:** Build a live wooden gear-driven conveyor (`Oak → Brass → Candy-Cane → Starlight`) with interactive Green/Red ghost placement locked to 4 clear pipeline stages:
  - **Stage 1 — Slicer Zone (Sockets 1–2):** Ribbon Slicer Arch (pre-cuts ribbons so Elves unwrap `3x` faster + Bonus Cash)
  - **Stage 2 — Elf Zone (Sockets 3–8):** 6 Parallel Elf Workbenches turning closed gifts into 3D toys
  - **Stage 3 — Golden Polish (Socket 9):** Golden Polisher Arch (`3x` Golden Toys)
  - **Stage 4 — Starlight (Socket 10):** Starlight Crystalizer (`10x` Cosmic Crystal Toys)
  - **Late-Game Sinks:** Christmas Express Toy Train circling the tree + repeatable `3x` Factory Overdrive Lever.
- **7 Sequential 3D Unwrap Tools & 5 Personal Skills:** From Bare Hands to Starlight Mega Beam; balanced via `economy_sim.py` for **2–4 hours** free-to-beat (~1 hour with time-saver passes).
- **PEAK "Scout Handbook" UI:** Clean high-contrast Navy (`#122E48`) & Cream (`#DFDBC2`) HUD, inverted Handbook tabs, rainbow carry meter, quick-teleport dock, and English-first copy ready for Roblox ATC + Automatic Translation.
- **1–4 Player Private Co-op Servers (`ReserveServer`):** Single-place matchmaking (`LOBBY | GAME | HYBRID`), 3 Personal `DataStore` Save Slots, `MemoryStoreService` live `REJOIN RUN` & `JOIN FRIEND`, `SocialService` invites, and Top 20 Donation Board (`OrderedDataStore`).
- **Dynamic Events & Modern Audio:** Christmas Morning Magic (`2x Cash & Luck`), Mystery Golden Present beacons, Co-op Mega Boss Gift Crates (`5,000 HP`), Milestone Fireworks, Intro/Ending Cinematics, and `SoundService` Modern Audio API with Calm SFX mode.

## 🛠️ Tech Stack
- **Engine:** Roblox Studio
- **Language:** Luau (`--!strict`) + Python (`economy_sim.py`)
- **Services:** `DataStoreService`, `OrderedDataStore`, `MemoryStoreService`, `TeleportService`, `MarketplaceService`, `SocialService`, `SoundService`, `ExperienceNotificationService`

## 📂 Project Structure
- `src/ReplicatedStorage/Shared/GameConfig.luau` — Shared economy, tools, role-typed sockets, factory formulas & monetization catalog
- `src/ServerScriptService/` — `GameServer.server.luau` + `Modules/` (`DataManager`, `EventsManager`, `FactoryManager`, `GiftPileManager`, `LobbyServer`)
- `src/StarterPlayer/StarterPlayerScripts/` — `HUDController.client.luau`, `PlacementController`, `ToolVisuals`, `CinematicController`, `AudioEngine`
- `economy_sim.py` — Full progression & late-game cash-sink simulator (free vs P2Skip)
- `GEMINI.md` — Game design specification
- `ROBLOX_COOP_PLAYBOOK.md` — Roblox co-op architecture & engineering playbook
- `Unwrap 1.000.000 Gifts.rbxl` — Local Roblox Studio place backup

![thumbnail](https://github.com/HakanY33/unwrap-1000000-gifts/blob/main/thumbnail.jpeg?raw=true)
![thumbnail2](https://github.com/HakanY33/unwrap-1000000-gifts/blob/main/thumbnail2.jpeg?raw=true)
