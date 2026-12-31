---
name: release
description: Prepares a release of this game. Use when the owner asks for a release, a new version, packages, signing or an upload.
---

# Release

Commit, sign, notarize or upload only when the owner asks for that step in this conversation. Never ask for a password or a key: the owner logs in.

## Prepare

1. Set `version` in `game.rb`, and run `rake info`. The owner chooses the number.
2. Run `rake save:sample`, and then `rake save:check`. A new sample belongs in the commit. Do not change a released sample.
3. Run `rake check`, `rake fuzz`, `rake speed`, `rake smoke` and `rake smoke:crash`.
4. Ask the owner for a commit before you build, because each log, replay and crash report names the commit. The tree must be clean, or the name ends in `+changes`.

## Build and pack

- macOS: `rake package:macos` makes the app with a local signature and packs it. For a release, the owner sets `SIGN_IDENTITY` and `NOTARY_PROFILE`,
  and `rake app:release` signs, notarizes, staples and packs. The program needs macOS 15.0 or later.
- Linux: `rake package:linux` builds in the Steam Linux Runtime 4.0 with Docker. `NATIVE=1` builds on this system, and then the program needs a
  system that is not older than this one.
- Windows: `rake package:windows`, on Windows in the x64 Native Tools prompt of Visual Studio. The program has no icon and opens a console window.
- The packages are in `build/packages`. Each task stops if a file has the home folder, the project folder or the user name of this computer.
- Keep `build/<platform>/release/<id>.symbols` of each release: `rake crash` needs it to name the procedures of a report.
- SDL and miniaudio are linked statically. The program still needs the system libraries and a Vulkan driver (Metal on macOS).
- Blood builds x86-64 programs for processors with AVX2. Ask the owner if older ones must work: `BLOOD_CPU=generic`.

## Steam

There is no Rake task for the upload. The owner needs an app id, one depot for each system and a build script for `steamcmd`.

- In Steamworks, select "Steam Linux Runtime 4.0" under Installation, Linux Runtime.
- Unpack the packages in one folder for each depot. Upload first to a branch with a password, not to `default`.

## Tests by a person on real devices

- Start the program from another folder than the one where it was built.
- Sound, full screen, two displays, and the change of the display scale.
- One Xbox, one PlayStation and one Nintendo gamepad: prompts, new buttons in the menu, removal during a game.
- Sleep and wake, lost focus, minimized window: the game pauses and has no large step.
- A save and settings from the last released version.
- Play one game to the end in each language.

## Nobody has tested

`README.md` has the list under "Not tested": macOS, Windows, Docker, a real graphics card, sound device and gamepad, the CI, and equal
pictures, sounds and states on another system. An upload to Steam was never made.
