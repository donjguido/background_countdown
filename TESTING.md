# Test checklist

Thank you for testing this! It takes about 15 minutes. Nothing here can harm your Mac, and the last step removes everything.

Before you start, note down your macOS version and chip: Apple menu  › **About This Mac**.

For anything that doesn’t match what’s described, take a screenshot (Shift-Command-4, then drag) and write one line about what you did and what happened.

## 1. Install

- [ ] Download **Background-Countdown.dmg** from the link you were sent, open it, and drag the app into **Applications**.
- [ ] Double-click the app in Applications. A warning appears saying macOS can’t check it. Click **Done**.
- [ ] Open **System Settings › Privacy & Security**, scroll down, click **Open Anyway** next to Background Countdown, and enter your password.
- [ ] A welcome message appears. Click **Let’s go**.

**Expect:** two example clocks on the desktop (“Next vacation” and “Big trip”) and a ⏱ timer icon in the menu bar. The seconds tick on the first clock.

## 2. The clocks sit behind your windows

- [ ] Open a Finder window and drag it over a clock. The window covers the clock.
- [ ] Switch to another desktop Space (Control-Right Arrow) if you use Spaces. The clocks are there too.
- [ ] Desktop icons next to a clock still open with a double-click.

## 3. Move, resize, animate

- [ ] Drag a clock to a new spot. It stays where you drop it.
- [ ] Move the mouse over a clock. It flips once.
- [ ] Hover over a clock and find the small grip in its bottom-right corner. Drag the grip to make the clock bigger, then smaller. It keeps its shape.
- [ ] Click a clock once. It flips again.
- [ ] Quit the app (⏱ menu › **Quit**) and open it again from Applications. The clocks come back where you left them, at the size you left them.

## 4. Edit a clock

- [ ] Right-click a clock and choose **Edit**. A window opens.
- [ ] Change the title, add an emoji (Control-Command-Space opens the emoji picker), change the date to next week, pick a different colour, and click **Save**. The clock updates.
- [ ] Right-click › **Style**: try all four styles (Flip cards, Ring, Digital, Big number).
- [ ] Right-click › **Card**: try all four (Frosted glass, Solid colour, Dark, No card). Check the text is readable on each against your wallpaper.
- [ ] Right-click › **Animation**: try Spin, Bounce and Glow, hovering each time.
- [ ] Edit a clock and turn on **Set a time of day**, then set it to a few minutes from now. When it reaches zero it should say “It’s here! 🎉”.

## 5. The menu bar

- [ ] ⏱ › **Add a clock…** Make one. It appears near the middle of the screen.
- [ ] ⏱ › **Lock clocks in place**. Try dragging a clock: it shouldn’t move, and clicking it should click the desktop behind. Hovering should still animate it. Unlock again.
- [ ] ⏱ › untick **Show seconds**. The seconds disappear.
- [ ] ⏱ › untick **Show clocks on the desktop**, then tick it again.
- [ ] Right-click a clock › **Hide this clock**. Then ⏱ › **Show a hidden clock** brings it back.
- [ ] Right-click a clock › **Delete this clock…** asks first, then removes it.

## 6. The settings file (what Claude would edit)

- [ ] ⏱ › **Open the settings file**. It opens in TextEdit.
- [ ] Change a clock’s `"title"` text, save (Command-S). Within a couple of seconds the clock on the desktop shows the new title.
- [ ] Now break it on purpose: delete one `}` and save. The ⏱ icon turns into a warning triangle, and the ⏱ menu says what’s wrong. The clocks stay as they were.
- [ ] Put the `}` back and save. The icon goes back to the timer.
- [ ] ⏱ › **Copy instructions for Claude**, then paste into Notes. You should see instructions with the real file path.
- [ ] If you use Claude with file access, try the instructions for real and say how it went (optional).

## 7. Extras (optional)

- [ ] ⏱ › **Open at login**. Restart the Mac; the clocks come back by themselves. (If macOS says no, note the message.)
- [ ] If you have a second display: drag a clock onto it, then unplug the display. The clock should move back onto the main screen.

## 8. Clean up

- [ ] Turn off **Open at login** if you turned it on.
- [ ] ⏱ › **Quit Background Countdown**, drag the app from Applications to the Trash, and delete the **CountdownClocks** folder in your home folder.

## What to send back

1. Your macOS version and chip (from step 1).
2. Which boxes didn’t work, with a screenshot each.
3. Anything that felt confusing, ugly or slow, even if it technically worked.
4. One screenshot of your desktop with a few clocks on it, so we can see how it looks.
