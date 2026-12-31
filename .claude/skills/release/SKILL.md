---
name: release
description: Prepares a release of this game. Use when the owner asks for a release, a new version, packages, signing or an upload.
---

# Release

Commit, sign, notarize or upload only when the owner asks for that step in this conversation. Never ask for a password or a key: the owner logs in.

This template has no tasks for packages, signing or an upload yet. Tell the owner this first. The steps below prepare and build the release;
the package is work that still has to be designed with the owner.

## Prepare

1. Set `version` in `game.rb`, and run `rake info`. The owner chooses the number.
2. Run `rake save:sample`, and then `rake save:check`. A new sample belongs in the commit. Do not change a released sample.
3. Run `rake`, `rake playtest SEEDS=500`, `rake reference:check`, `rake speed`, `rake smoke` and `rake smoke:crash`.
4. Ask the owner for a commit before you build, because each log and replay names the commit. The tree must be clean, or the name ends in `+changes`.

## Build

- `rake build` makes `build/<platform>/release/<id>` and the folder `assets` next to it. The program needs this folder.
- SDL is linked statically. The program still needs the system libraries of the computer.

## A package needs

- macOS: an app bundle with the program and `assets` in it, an icon, `Info.plist` with the bundle id of `game.rb`, a signature and notarization.
  `SDL_GetBasePath` gives the folder `Resources` inside a bundle, so `assets` belongs there.
- A check that no file has the home folder or the user name of the computer in it.

## Tests by a person on real devices

- Start the program from another folder than the one where it was built.
- Sound, full screen, two displays, and the change of the display scale.
- One Xbox, one PlayStation and one Nintendo gamepad: prompts, new buttons in the menu, removal during a game.
- Sleep and wake, lost focus, minimized window: the game pauses and has no large step.
- A save and settings from the last released version.
- Play one game to the end in each language.

## Nobody has tested

- The game on macOS.
- A real window, a real sound device, a keyboard and a gamepad.
- Equal references on two different processors.

When a step has been done with success, remove it from this list.
