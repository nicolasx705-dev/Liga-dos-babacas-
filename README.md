# MONO, o Catador de Góticas — 2D Isometric MOBA

A 2D isometric MOBA built with [LÖVE2D](https://love2d.org/) 11.3 (Love2D).

## 🎮 Overview

**MONO, o Catador de Góticas** (MONO, the Gothic Collector) is a complete 2D isometric MOBA featuring:

- **3 playable characters** with unique kits:
  - **Mono** — Bone-throwing gothic collector (Q: Bones, W: Lament, E: Jaw, R: Gothic Rain)
  - **Luminha** — Bike-riding goth girl (Q: Spark, W: Yarn, E: Bike Ride, R: Finamentos — dimension shift)
  - **JAJ** — Alchemist mage with dual bottles (Q: Water/Cachaça bottle, W: Throw/Swap, E: Buff/Silence, R: Cat Party)

- **Classic MOBA mechanics**: 3 lanes, jungle camps, towers, minions, fog of war
- **AI allies & enemies** that use abilities intelligently
- **Gold system & shop** with 6-slot inventory
- **Collision system** with A* pathfinding around obstacles
- **Character selection & side selection** (purple team / pink team)
- **Procedural symmetric map** with dragon pits, jungle, rivers, and bridges

## 🚀 Quick Start

### Prerequisites
- [LÖVE2D 11.3+](https://love2d.org/) installed

### Running the Game

**Option 1: Run the extracted folder**
```bash
love mono-moba-extracted/
```

**Option 2: Create a .love file and run**
```bash
cd mono-moba-extracted
zip -r ../mono-moba.love .
love ../mono-moba.love
```

**Option 3: Drag & drop**
Drag the `mono-moba-extracted` folder or a `.love` file onto `love.exe`

## 🎯 Controls

| Input | Action |
|-------|--------|
| Left/Right Click on ground | Move |
| Left/Right Click on enemy | Attack |
| **Q** | Primary ability |
| **W** | Secondary ability |
| **E** | Tertiary ability |
| **R** | Ultimate ability |
| **B** | Open shop (near your core) |
| **1-4** | Buy shop items |
| **Shift+1-6** | Sell inventory items (60% refund) |
| **Tab** | (JAJ) Swap bottle without using ability |
| **Enter** | Restart after game over |
| **Esc** | Quit / Return to title |

### Character-Specific

**Mono**
- Q: Throw Bones (line projectile)
- W: Lament (speed boost)
- E: Jaw (dash + stun)
- R: Gothic Rain (costs 3 gothic orbs)

**Luminha**
- Q: Spark projectile
- W: Yarn ball
- E: **Bike Ride** — mount bike, steer with mouse, trample enemies, leave mud trail
- R: **Finamentos** — pull nearby enemies into cemetery dimension with scythe

**JAJ**
- Q: **Water Bottle** (push) / **Cachaça Bottle** (pull)
- W: Throw current bottle → Water: heal allies / Cachaça: damage + burn
- Tab: Swap bottle
- E (Water): Butt Pat — speed buff to ally/minion (or self)
- E (Cachaça): Insult — silence + slow enemy
- R: **Cat Party** — 6.5s AoE heal/speed for allies, shield for JAJ
- P (Passive): Apron — gain 90 shield every 8s without shield

## 🗺️ Map Features

- **3 Lanes**: Top, Middle (bridges), Bottom
- **Jungle**: 8 clearings with gothic orb camps connected by trails
- **Central River** with bridge on middle lane
- **Two Dragon Pits** (north/south) with runic rings, braziers, stone walls
- **Fog of War** blocked by walls (raycast-based vision)
- **3D Walls/Trees** with height, shadows, and occlusion silhouettes

## 🤖 AI System

Both allied and enemy AI use full ability kits:
- **Mono AI**: Bones, Jaw, Lament, Gothic Rain
- **Luminha AI**: Radiant Crown (reflect), Finamentos, Bike Ride, "Come to Mommy" (charm)
- **JAJ AI**: Bottles, Insult, Butt Pat, Cat Party

Silence (JAJ's E with Cachaça) prevents AI from using abilities.

## 💰 Economy

- Passive gold: 2/sec
- Minion kill: 18g | Tower: 150g | Hero: 250g (you get full, allies get 40%)
- Shop (B near core): Sharp Bone, Gothic Collar, Purple Boots, Purple Elixir
- 6-slot inventory with sell (60% refund)

## 🛠️ Technical Details

- **Engine**: LÖVE2D 11.3
- **Language**: Lua 5.1
- **Resolution**: 1280×720 (resizable, vsync on)
- **Map**: 2560×2464 rendered at 2× (assets/map.png)
- **Collision Grid**: 160×154 (1 pixel = 16 world units)
  - Black = free | White = trees | Gray = stone | Dark gray (40) = water

### Key Constants (in `main.lua`)
```lua
KW = 2.75          -- World units per map pixel
CS = 16            -- Collision grid scale
MAPS = 2           -- Map render scale
TREE_H, TREE_EDGE  -- Tree height / edge height
ROCK_H, ROCK_EDGE  -- Rock height / edge height
VIS_R              -- Vision radii (hero 430, minion 300, tower 480, core 450)
```

## 📁 Project Structure

```
mono-moba-extracted/
├── main.lua          # Complete game logic (~138 KB)
├── conf.lua          # LÖVE configuration
├── LEIAME.txt        # Original Portuguese readme
├── README.md         # This file
├── .gitignore
└── assets/
    ├── map.png       # Main map (2560×2464)
    ├── collision.png # Collision grid (160×154)
    ├── luminha/      # Luminha sprites
    ├── jaj/          # JAJ sprites
    ├── sprites/      # Shared sprites (minions, effects, etc.)
    ├── pets/         # Minion/pet sprites (dog, mage pigeon)
    └── ui/           # UI icons & portraits
```

## 📜 License

This project appears to be a personal/experimental game project. Check with the original author for licensing terms.

## 🤝 Contributing

This is a extracted/archived version of a `.love` game file. The original development was done directly in the `.love` format. For modifications, edit the Lua files in this repository and re-package as a `.love` file to test.

## 📦 Building a .love File

```bash
cd mono-moba-extracted
zip -r ../mono-moba.love . -x "*.git*" "README.md" ".gitignore"
```

Then run with `love ../mono-moba.love`