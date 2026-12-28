# Adding or updating a plugin

1. Fork this repository and make a folder `plugins/<id>/`. The id is 2 to 40 characters of
   `a-z`, `0-9` and `-`, and it is the folder's name the plugin gets in the game
   (`plugins/<id>/main.lua`).
2. Put the plugin into it: `main.lua` and whatever it `require`s or reads (`.lua`, `.json`,
   `.txt`, `.md`, `.csv`, `.png`, `.jpg`, `.ogg`, `.wav`, `.ttf`, `.otf`; at most 2 MB a file,
   10 MB in all). No programs, libraries or archives.
3. Add `plugins/<id>/plugin.json`:

   ```json
   {
     "id": "my-plugin",
     "name": "My plugin",
     "author": "Your name",
     "version": "1.0.0",
     "description": "One line: what it does for the player.",
     "license": "MIT",
     "tags": ["driving"],
     "homepage": "https://github.com/you/my-plugin",
     "min_game": "0.3.55",
     "picture": "cover.jpg"
   }
   ```

   `homepage`, `min_game` and `picture` may be left out. `picture` is a `.jpg` or `.png` of the
   folder that the launcher shows on the plugin's card: 16:9, at most 300 KB (960 x 540 is enough),
   your own work and not a picture of somebody else. `license` is the SPDX id of an open source
   licence (`tools/build_catalog.py` lists the ones taken): everyone can read and improve what
   runs in their game.
4. Run `python3 tools/build_catalog.py` and commit `catalog.json` with the plugin. Check
   `luac -p plugins/<id>/*.lua` (Lua 5.4).
5. Open a pull request. A maintainer reads the code before it is merged; the checks must pass.

An update is a pull request that changes the files and raises `version`. The launcher offers
it to everyone who installed the plugin; their settings and saved data (`plugins/<id>/data/`)
stay.

## The blue check

The blue check beside an author marks a plugin made by the openOMSI team. It comes from
`official.json`, never from `plugin.json`, and a check refuses a pull request from outside the
team that changes that list, an official plugin or the repository's tools.

## What is not taken

- Code that is hidden (obfuscated, minified, encoded) or downloads code to run.
- Anything that sends the player's data somewhere without saying so in its description.
- Content of OMSI 2 or of other people's mods (textures, sounds, scripts) without their
  permission.
- Plugins that only work with paid add-ons are fine; say so in the description.
