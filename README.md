# Snow for macOS

Snow that falls over your desktop and piles up on your windows.

A small homage to *Snow 1.0* by Marcin Smereka, written from scratch in Swift
with no dependencies. It shares no code with the original.

## Features

- Snow falls over everything on every display, and clicks pass straight through it
- Drifts build up on top of windows and along the bottom of the screen
- Dragging a window shakes snow loose, and closing it drops the rest
- Four amounts, from Light to Blizzard, with optional wind
- Lives in the menu bar, with no Dock icon
- Needs no special permissions: it reads window positions, never their contents

Maximized windows don't collect snow, because it would cover the menu bar.

## Build

Requires macOS 14 or later and Xcode or its Command Line Tools.

```sh
./build.sh
open Snow.app
```

This creates `Snow.app`, a universal app for Apple Silicon and Intel, and
`Snow.zip`, a copy to share.

## Opening a shared copy

The app isn't notarized by Apple, so macOS blocks a downloaded copy the first time:

1. Unzip it, move Snow to Applications and open it. Click **Done** on the warning.
2. Go to **System Settings → Privacy & Security** and click **Open Anyway** next to Snow.

To quit, use the snowflake in the menu bar.

## Development

All the code is in `main.swift`. To check the snow without watching the screen,
simulate it and save a picture (here, 150 seconds of snowfall):

```sh
Snow.app/Contents/MacOS/Snow --snapshot out.png 150
```

The picture contains only snow and window outlines, not your screen. It doesn't
go through the live overlay window, so check changes to that in the running app.
