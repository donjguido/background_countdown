# Background Countdown

Countdown clocks to your next vacations, right on your Mac desktop.

The clocks become part of your wallpaper: they sit behind your desktop icons and every window, and clicks pass straight through them, so they never get in the way of your work. You can give each clock a title, an emoji, a colour and one of four styles, and move and resize them whenever you like. Claude can fill in your vacations for you from your calendar or email, because all the clocks live in one plain settings file.

Made as a birthday present, and free for anyone to use.

**Styles:** flip cards, a progress ring, a glowing digital readout, or one big number of days to go. Each can sit on frosted glass, a solid colour, a dark card, or nothing at all. When you move the mouse over a clock it flips, spins, bounces or glows (your choice, or turn it off).

Pictures of every style, and two mock-ups of a whole desktop, are made automatically each time the app is built: open the latest run under **Actions**, then download **style-previews**.

## Install

You need macOS 13 Ventura or newer. It works on Apple Silicon and Intel Macs.

1. Go to the [latest release](https://github.com/donjguido/background_countdown/releases/latest) and download **Background-Countdown.dmg**.
2. Open the downloaded file and drag **Background Countdown** into **Applications**.
3. Open **Applications** and double-click **Background Countdown**.

The first time, macOS will warn that it can’t check the app for malicious software. That’s because the app isn’t signed with a paid Apple developer account, not because anything is wrong with it. To open it anyway ([Apple’s instructions](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac)):

1. Click **Done** (or **OK**) on the warning.
2. Open **System Settings** and click **Privacy & Security**.
3. Scroll down to the Security section. Next to the message about “Background Countdown”, click **Open Anyway**. (The button stays there for about an hour after the warning.)
4. Enter your Mac password and click **Open**.

You only do this once. After that it opens like any other app.

Two example clocks appear on your desktop, and a ⏱ icon appears in the menu bar at the top of the screen.

**Prefer Terminal?** This downloads and installs the latest version in one go, and skips the warning because files fetched by `curl` aren’t flagged as downloads:

```bash
cd /tmp && curl -fLO https://github.com/donjguido/background_countdown/releases/latest/download/Background-Countdown.zip \
  && ditto -x -k Background-Countdown.zip /Applications && open "/Applications/Background Countdown.app"
```

### Open it when the Mac starts

Click the ⏱ menu bar icon and choose **Open at login**. If macOS refuses, add it by hand in **System Settings › General › Login Items** (click **+** under “Open at Login” and pick Background Countdown).

## Using the clocks

Day to day there’s nothing to do: the clocks sit on your wallpaper, under your desktop icons and windows, on every Space. Clicking where a clock is clicks the desktop, just as it would without the clock. The mouse-over animation still plays when you point at one.

Everything else is in the ⏱ menu at the top of the screen:

- **Move and resize clocks:** choose this to bring the clocks up for arranging. Each gets a dashed outline. Drag a clock to move it, drag its bottom-right corner to resize it, or right-click it for quick **Style**, **Colour**, **Card**, **Animation**, **Make bigger**, **Make smaller**, **Hide** and **Delete** choices. Choose **Done moving clocks** when you’re finished, and they go back to being wallpaper.
- **Add a clock…** and **Edit a clock:** change the title, emoji, date and time, add a last day for a trip, make it repeat every year, and pick the style, card, colour and animation.
- **Show a hidden clock**, **Show clocks on the desktop**, **Show seconds** and **Hide clocks when they’re over** do what they say.

**When the day comes,** the clock says “It’s here!”. For a trip with a last day, it counts the days of vacation you have left. Once the trip is over, the clock hides itself (turn that off with ⏱ menu › **Hide clocks when they’re over**). Clocks set to repeat every year, like birthdays, start counting to next year instead.

## Let Claude fill in your vacations

Everything the clocks show comes from one file: **CountdownClocks/clocks.json** in your home folder (for most people that’s `/Users/your-name/CountdownClocks/clocks.json`). Claude can edit that file, and the clocks change within a second or two.

The easiest way to get the instructions is the ⏱ menu › **Copy instructions for Claude**, which copies the prompt below with your real file path filled in. Then:

**Option A: Claude can open the folder itself.** In the Claude desktop app, give Claude access to the **CountdownClocks** folder in your home folder. Cowork, in the Claude desktop app, works in folders you choose ([Getting started with Cowork](https://support.claude.com/en/articles/13345190-getting-started-with-cowork)), or you can add the [Filesystem connector](https://claude.com/connectors/filesystem) and point it at that folder. Make sure Claude can also see your calendar or email (Google Calendar, Gmail and others are connectors in Claude’s settings). Then paste the prompt.

**Option B: copy and paste.** If Claude can’t reach the folder, ask it to “give me the whole new clocks.json”, then open the file with ⏱ menu › **Open the settings file**, select everything, paste Claude’s version over it, and save.

If the file ever has a mistake in it, the ⏱ icon turns into a warning triangle and the menu says what’s wrong. The clocks keep showing the last good version, and the app won’t overwrite the file until it’s fixed.

### The prompt

```text
I use a Mac app called Background Countdown that shows countdown clocks on my desktop.
Its settings are in this file: ~/CountdownClocks/clocks.json

Please look through my calendar and my email for upcoming vacations, trips and days off,
then update that file so each one has its own clock. Show me the list of clocks you plan to add
or change, and wait for my OK before you save the file.

How the file works:
- It is JSON. Keep it valid JSON. The clocks are in the "clocks" list.
- Each clock needs "title" and "date". Write dates as YYYY-MM-DD, or YYYY-MM-DDTHH:MM for a set time, in my local time.
- For a trip that lasts several days, add "endDate" (the last day of the trip).
- Optional: "emoji" (one emoji), "color" (a name such as blue, teal, coral, gold, or a hex code such as #3A86FF),
  "style" ("flip", "ring", "digital" or "minimal"), "background" ("glass", "solid", "dark" or "clear"),
  "hoverAnimation" ("flip", "spin", "bounce", "pulse" or "none"), "repeat": "yearly" for birthdays and anniversaries,
  "hidden": true to keep a clock but take it off the desktop, and "note" for anything I might want to remember.
- "x" and "y" place a clock on the screen, in points from the top-left corner of my main display. "width" is its size
  in points (about 220 to 400 looks good). Leave out x and y on new clocks and the app will find a free spot.
- Keep the "id", "x", "y", "width" and "countFrom" of clocks that are already there, so they stay where I put them.
- Don't delete clocks or change anything in "settings" unless I ask.

The app notices the change within a second or two; there's no need to restart it.
```

Other things to ask Claude, once it can reach the file:

- “Make all my clocks the ring style, in shades of blue.”
- “Move the Lisbon clock to the top-right corner and make it bigger.”
- “Add a clock for my anniversary on June 12, repeating every year, in gold.”
- “Make the clocks spin when I point at them.”

## The settings file

A small example ([examples/clocks.json](examples/clocks.json) has a fuller one):

```json
{
  "version": 1,
  "settings": {
    "showClocks": true,
    "locked": true,
    "showSeconds": true,
    "hoverAnimation": "flip",
    "hideFinished": true
  },
  "clocks": [
    {
      "id": "lisbon",
      "title": "Lisbon",
      "emoji": "🇵🇹",
      "date": "2027-05-14",
      "endDate": "2027-05-24",
      "color": "coral",
      "style": "flip",
      "x": 60,
      "y": 80,
      "width": 380
    }
  ]
}
```

### Each clock

| Key | What it does | Example |
|---|---|---|
| `title` | The name shown on the clock. **Required.** | `"Lisbon"` |
| `date` | What it counts down to, in the Mac’s local time. A date alone means midnight at the start of that day. **Required.** | `"2027-05-14"` or `"2027-05-14T09:30"` |
| `endDate` | Last day of a trip. During the trip the clock counts the vacation days left. | `"2027-05-24"` |
| `emoji` | Shown next to the title. | `"✈️"` |
| `color` | A hex code or one of: red, coral, orange, amber, yellow, lime, green, mint, teal, cyan, sky, blue, navy, indigo, purple, violet, pink, magenta, brown, sand, gray, silver, black, white, gold. | `"#3A86FF"` or `"teal"` |
| `style` | `flip`, `ring`, `digital` or `minimal`. | `"ring"` |
| `background` | The card behind it: `glass`, `solid`, `dark` or `clear`. | `"dark"` |
| `hoverAnimation` | Overrides the app-wide animation for this clock: `flip`, `spin`, `bounce`, `pulse` or `none`. | `"spin"` |
| `repeat` | `"yearly"` to count to the same date every year. | `"yearly"` |
| `hidden` | `true` keeps the clock in the file but off the desktop. | `true` |
| `x`, `y` | Position of the clock’s top-left corner, in points from the top-left of the main display. Filled in by the app if missing. | `60`, `80` |
| `width` | Size in points (120 to 1600). The height follows from the style. | `320` |
| `id` | A short name the app uses to keep track of the clock. Filled in by the app if missing. | `"lisbon"` |
| `countFrom` | When the wait started; the ring style fills up from this date. Filled in by the app with the day the clock was added. | `"2027-01-02"` |
| `note` | Anything you like. The app ignores it. | `"Flight at 6:40 PM"` |

Any other keys are kept as they are, so Claude can leave itself notes.

### App-wide settings

| Key | What it does | Default |
|---|---|---|
| `showClocks` | Show the clocks at all. | `true` |
| `locked` | `true` keeps the clocks on the wallpaper with clicks passing through. `false` raises them for moving and resizing. | `true` |
| `showSeconds` | Show the seconds ticking. | `true` |
| `hoverAnimation` | What clocks do when the mouse goes over them: `flip`, `spin`, `bounce`, `pulse` or `none`. | `"flip"` |
| `hideFinished` | Hide a clock once its day or trip is over. | `true` |

## Uninstall

1. Click the ⏱ menu bar icon and choose **Quit Background Countdown**.
2. If you turned on **Open at login**, turn it off first (or remove it in System Settings › General › Login Items).
3. Drag **Background Countdown** from **Applications** to the Trash.
4. To remove your clocks too, delete the **CountdownClocks** folder in your home folder.

## How it’s built

A small native Mac app written in Swift: AppKit for the windows and menu bar, SwiftUI for drawing the clocks. Each clock is its own borderless window placed just above the wallpaper and below the desktop icons, and it ignores the mouse. While arranging, the windows rise just above the icons (still below every app window) so they can be dragged and resized. The mouse-over animation works by checking where the pointer is, so the app needs no special permissions.

- `Sources/CountdownCore`: the settings file, date reading and countdown maths (unit tested).
- `Sources/BackgroundCountdown`: the app.
- `scripts/build-app.sh`: builds the app, a zip and a disk image into `dist/` (on a Mac with Xcode).
- `scripts/smoke-test.sh`: runs the built app for a few seconds against a throwaway settings file.

Every push is built on GitHub’s macOS runners by [.github/workflows/build.yml](.github/workflows/build.yml): unit tests, the app itself (for Apple Silicon and Intel), a short run of the app, and pictures of every style. The app and the pictures are attached to the run. To publish a version, make a release on GitHub’s website (**Releases › Draft a new release**, type a new tag such as `v1.0.0`, then **Publish release**). The build then attaches the disk image, the zip and a picture of the styles to that release within a few minutes. Pushing a version tag from the command line does the same.

To build it yourself on a Mac:

```bash
swift test
scripts/build-app.sh
open "dist/Background Countdown.app"
```

## Licence

MIT. See [LICENSE](LICENSE).
