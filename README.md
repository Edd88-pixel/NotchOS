# NotchOS Mini

A native macOS utility that turns the area around the MacBook notch into a panel for files, playback controls, screenshots, video recording and timers.

The interface is in French. [Guide en français](README.fr.md)

## Build and run

The app targets macOS 15 or later. The bundle script builds for Apple Silicon and requires Swift 6.2 or newer, the macOS SDK and the Xcode command-line tools.

```sh
git clone https://github.com/Edd88-pixel/NotchOS.git
cd NotchOS
swift test
NOTCHOS_SIGN_IDENTITY=- ./scripts/build-app.sh
open build/NotchOS.app
```

The command above uses an ad hoc signature for a local build. To use an Apple Development identity, omit the override or set `NOTCHOS_SIGN_IDENTITY` to your signing identity. Keeping a stable signing identity helps preserve macOS permission grants across builds.

**Optional installation.** Running `./scripts/install.sh` builds the bundle, stops running NotchOS processes, copies the app to Applications and requests launch at login. The script uses the same signing settings. Finish any active recording first.

## Use the panel

- **Files.** Drop files on the shelf and preview them with Quick Look.
- **Screenshots.** Capture an area, annotate an image or stitch overlapping sections of a scrolling page.
- **Video.** Choose a region, a window or the screen with the notch. Press Escape to cancel region selection. The panel shows elapsed time while recording. Stop the recording, then use the arrows or scroll horizontally over the thumbnail to browse clips.
- **Playback.** View the current track and control playback from the notch.
- **Utilities.** Start a timer, check battery status and adjust volume.

## Privacy and compatibility

Screen capture requires macOS permission. Recordings include the pointer and clicks, with no audio. Videos stay in `~/Movies/NotchOS` until removed. The screenshot library uses Application Support. Check the selected clip before sharing or deleting it.

Bluetooth notifications and interaction with supported music apps may trigger separate macOS permission prompts. The Now Playing helper uses the private MediaRemote framework and the system Perl interpreter. Playback integration can change or stop working across macOS releases.

## Development

| Directory | Purpose |
| --- | --- |
| [NotchOS](Sources/NotchOS) | Application entry point |
| [NotchKit](Sources/NotchKit) | Window geometry, interaction state, views, settings and features |
| [NowPlayingBridge](Helpers/NowPlayingBridge) | Media integration |
| [NotchSnapshots](Sources/NotchSnapshots) | Development-only panel renderer |
| [Tests](Tests/NotchOSTests) | Logic, capture, stitching and video tests |

After building the app bundle, render the panel states into a temporary folder with the following commands. Review the output for personal information before sharing it.

```sh
output=$(mktemp -d)
swift run NotchSnapshots "$output" "$PWD/build/NotchOS.app"
```

## License

[MIT](LICENSE) © 2026 Eddy Marc
