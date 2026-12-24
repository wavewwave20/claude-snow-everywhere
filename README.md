# claude snow everywhere

A macOS menu bar app inspired by the snowfall on [Claude](https://claude.ai/). Snow settles along the bottom of each display. Roll a snowball, throw it to another screen, or stack as many as you like.

**[Download the Mac installer](https://github.com/wavewwave20/claude-snow-everywhere/releases/download/v1.2/claude-snow-everywhere-1.2.dmg)** · macOS 13 or later · Apple silicon and Intel

## Install

Open the DMG, drag **claude snow everywhere** into **Applications**, then launch it. Look for the snowflake in the menu bar.

The app is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. See [Apple’s guidance on opening apps from unidentified developers](https://support.apple.com/guide/mac-help/mh40616/mac).

## Build a snowman

- Move the pointer slowly across the snow to roll a ball.
- Drag a ball to move it between displays. Flick and release to throw it.
- Put a ball on top of another. If the new ball is larger than the one directly below it, the whole snowman collapses. Equal or smaller balls can stack without a height limit.

Use the snowflake menu to toggle snowfall, disable snowball interactions, reset the snow, or quit.

## Build from source

With Xcode installed, run the following commands from the repository root.

```sh
./build.sh
open "claude snow everywhere.app"
```

## Copyright and attribution

Original Claude interface, snowfall effect, and snowman artwork © Anthropic, PBC and its licensors. All rights reserved. The app icon is based on the snowman from Claude.

This is an independent Swift implementation for macOS. It is not affiliated with or endorsed by Anthropic. The repository does not include Claude’s original JavaScript. See [Anthropic’s terms on ownership of the services](https://www.anthropic.com/legal/consumer-terms).
