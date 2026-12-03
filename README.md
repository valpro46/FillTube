<p align="center"><img src="icon.png" width="128" alt="FillTube icon"></p>

# FillTube

I was tired of all this unused space on my screen while watching content. So I made an app for that; using Claude. This is a small Mac app for watching YouTube on a MacBook with a notch/dynamic island, using **every pixel of the screen**, including the strips on either side of the notch, which macOS full screen always leaves black.

It works as a normal, resizable window with tabs. When you want to use the whole screen, one key turns the window into a borderless panel that covers the entire display, notch/dynamic island area included. The app is 100% free and will remain so. If you would like to make a small donation to support me, feel free to click on the ko-fi button below <3 :)

<p align="center"><a href="https://ko-fi.com/valpro"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support FillTube on Ko-fi"></a></p>

> FillTube is an independent project. It is not affiliated with, endorsed by, or sponsored by YouTube or Google. YouTube is a trademark of Google LLC.

## Before and after

| macOS full screen | FillTube |
|:---:|:---:|
| <img src="screenshots/before.png" alt="Video in normal macOS full screen, with black bars above and below the picture" width="420"> | <img src="screenshots/after.png" alt="The same video in FillTube, filling the whole screen including the area beside the notch" width="420"> |
| Black bars at the top and bottom; the strip beside the notch is wasted | The picture fills every pixel, right up to the top edge beside the notch |

## Features

- **Whole screen, notch included** — the green button or Ctrl+Cmd+F covers the full display, top edge included.
- **Video full screen with two modes** (Option+F):
  - **Fill** — the video covers every pixel; edges are cropped.
  - **Fit 16:9** — the whole picture, placed just below the notch.
- **Tabs** — Cmd+T, Cmd+W, Ctrl+Tab, Cmd+1…9, Cmd+click links to open in the background.
- **Tabs are saved** when you quit and come back when you reopen. Unopened tabs load only when you click them.
- **Collapse buttons** for *Up next*, *Description* and *Comments*, remembered across launches.
- Your YouTube sign-in stays in the app's own storage on your Mac.

## Requirements

- macOS 12 (Monterey) or later — made for MacBooks with a notch, works on any Mac
- Apple's command line tools (free). The build script offers to install them if they're missing.

## Install

1. Download this repo: **Code → Download ZIP**, then unzip it (or `git clone` it).
2. Double-click **`Build FillTube.command`**.
   - If macOS says it can't be opened, right-click it → **Open** → **Open**.
   - If it says you don't have permission, open Terminal in the folder and run `chmod +x "Build FillTube.command" build.sh`.
3. The script compiles the app, installs it in **/Applications** and opens it.

The app is built on your own Mac from this source code, so there's no download of a pre-built binary to trust. The first time you open it, macOS may say it can't verify the developer: right-click **FillTube** in Applications → **Open** → **Open**.

To update, download the latest version and run `Build FillTube.command` again.

## Shortcuts

### Window
| Keys | Action |
|---|---|
| Green button / Ctrl+Cmd+F | Whole screen on / off (notch included) |
| Esc | Leave whole screen |

### Video full screen
| Keys | Action |
|---|---|
| Option+F | First press: video full screen. Next presses: switch Fill ↔ Fit 16:9 |
| F | Video full screen on / off (YouTube's own key, same as the button) |
| Esc | Leave video full screen |

Video full screen always uses the whole screen and returns to your window when you leave it. The Fill / Fit choice is remembered.

### Tabs
| Keys | Action |
|---|---|
| Cmd+T or **+** | New tab |
| Cmd+W or **×** | Close tab (middle-click a tab also closes it) |
| Cmd+click a link | Open in a new background tab |
| Ctrl+Tab / Ctrl+Shift+Tab | Next / previous tab |
| Cmd+Shift+] / [ | Next / previous tab |
| Cmd+1 … Cmd+8, Cmd+9 | Go to tab 1 … 8, last tab |

### Hide sections
The buttons on the right of the tab bar (**▾ Up next**, **▾ Description**, **▾ Comments**) collapse those parts of a video page. **▸** means hidden. Hiding *Up next* lets the video grow wider.

### App & navigation
| Keys | Action |
|---|---|
| Cmd+Q / Cmd+H / Cmd+M | Quit / hide / minimize |
| Cmd+[ / Cmd+] | Back / forward (or two-finger swipe) |
| Cmd+R | Reload |
| Cmd+Shift+H | YouTube home page |

If FillTube ever stops responding: Cmd+Option+Esc → FillTube → Force Quit.

## How it works

FillTube is a single Swift file (`FillTube.swift`) using Apple's WebKit, the same engine as Safari, to show the regular youtube.com website. For whole-screen mode it turns the window borderless, sizes it to the full display frame and places it above the menu bar. YouTube's full screen button is redirected into that mode instead of macOS full screen, which is what makes the area beside the notch usable.

FillTube does not block, skip or alter ads, and it doesn't use the YouTube API or collect any data. It only stores your tabs and display preferences locally.

## Support

FillTube is free and open source. If it makes your screen feel a little bigger and you'd like to say thanks, you can buy me a coffee on Ko-fi:

<a href="https://ko-fi.com/valpro"><img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="Support FillTube on Ko-fi"></a>

Donations are entirely optional — the app is and stays free.

## License

[MIT](LICENSE)
