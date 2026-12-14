# Getting Started

Welcome to **Pixel Cup 8** — a 16-bit arcade football game built with **Lua** and **LÖVE 11.x** (Love2D), with zero external dependencies.

## 1. Prerequisites
- **LÖVE 11.x** (`love` command) to run the game window.
- **Lua 5.4** (`lua5.4` / `luac5.4`) to run the automated headless test suite.

## 2. Running the Game
```bash
# Normal game launch
love .

# Launch directly into Developer Mode
love . --dev
```

## 3. Running the Automated Tests
All core gameplay, physics, AI, offside, competition, and Developer Mode logic runs headlessly without LÖVE:
```bash
lua5.4 tests/run.lua
```
You can also verify syntax of any file quickly:
```bash
luac5.4 -p src/gameplay/match.lua
```

## 4. Controls Quick Reference
| Action | Desktop Keyboard | Mobile Touch |
|---|---|---|
| Move | Arrow Keys / WASD | Left Virtual Joystick |
| Pass / Switch | `S` | Pass Button |
| Shoot / Tackle | `A` | 5-Way Shoot Gesture Button |
| Lob / Cross | `D` | Lob Button |
| Sprint | `Shift` | Sprint Button |
| Developer Mode | `F10` | Developer Button (dev builds) |
