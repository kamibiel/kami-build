<p align="center">
  <img src="assets/cover.png" alt="Kami Build" width="720">
</p>

# Kami Build: Grounded 2

Chests further away supply building and crafting, **F9** builds every unfinished blueprint around you, and an
experimental "build anywhere".

> 🇧🇷 [Leia em português](#português)

## Options

| Option | Values | Default |
|---|---|---|
| Chest range | game · x2 · x4 · x8 · x16 · infinite | x8 |
| F9 builds the blueprints around you | on / off | on |
| F9 distance | 10 · 20 · 35 · 50 m | 35 m |
| Build anywhere (experimental) | on / off | off |

- **Chest range:** building, crafting and stations use materials from chests this far away (game: 20 m).
  Infinite covers the whole map and can be heavier.
- **F9:** every unfinished blueprint around you gets your materials, like holding Interact on each one. At most
  once every 3 seconds.
- **Build anywhere:** keeps the piece you are placing marked as valid, so you can place it where it shows red.
  Experimental: the game may still refuse some spots.

## Requirements

- Grounded 2 (Steam)
- [UE4SS for Grounded 2](https://www.nexusmods.com/grounded2/mods/259)
- Optional: [KamiHub](https://github.com/kamibiel/kami-hub) for the in-game menu (F6)

## Installation

Copy the `KamiBuild` folder into `...\Grounded2\Augusta\Binaries\Win64\ue4ss\Mods\`
(it already contains `enabled.txt`). Change the options in the KamiHub menu (**F6**) or in
`KamiBuild\config.ini`.

## Good to know

- Do not use it together with Build Radius X8 or One Swing Builder: they do the same things.
- Pure UE4SS Lua mod: no game files are replaced. Mainly tested in single player.
- Log: `...\Win64\ue4ss\UE4SS.log`, lines starting with `[KamiBuild]`.

## Credits

Replaces the author's use of Build Radius X8 (.pak) and One Swing Builder. Independent code; no files from them
are included.

## License

[MIT](LICENSE). Not affiliated with Obsidian Entertainment, Xbox Game Studios or Microsoft.

---

## Português

Baús mais longe fornecem material para construir e fabricar (x2 a x16 ou infinito), **F9** constrói todos os
projetos não terminados em volta, e um "construir em qualquer lugar" experimental. Mude pelo menu do KamiHub
(**F6**) ou pelo `config.ini`. Instalação: copie a pasta `KamiBuild` para `...\Win64\ue4ss\Mods\`.
