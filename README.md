# CameraPeek

Menu-bar app that shows the camera in a window. Clicking the menu-bar icon opens the window; clicking it again closes it. The camera runs only while the window is open.

## Build / install

```sh
./build.sh            # builds build/CameraPeek.app
./build.sh --install  # also copies it to /Applications and launches it
```

Allow camera access when asked the first time the window opens (System Settings › Privacy & Security › Camera).

## Use

- Click the icon: open or close the camera window. The icon, the app icon's camera lens in the menu bar's colors, is highlighted while the window is open.
- Right-click (or ⌃-click) the icon: choose the camera, turn Mirror on or off (on by default), turn Launch at Login on or off (off by default), or quit.
- Move the pointer over the window: a control bar shows the camera in use (click it to choose another), Mirror, and a button that puts the window back to its first size and position, below the icon. It hides when the pointer rests or leaves.
- The window floats above other windows, shows on every desktop, keeps the camera's aspect ratio when resized, and opens where it was last.
