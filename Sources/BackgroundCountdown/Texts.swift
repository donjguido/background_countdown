import Foundation

/// The first-launch greeting. Edit these two lines to make it personal before building.
enum Welcome {
    static let title = "Your countdown clocks are on your wallpaper"
    static let message = """
    They sit behind your desktop icons and windows, and clicks pass straight through them, \
    so they never get in the way.

    To move or resize them, click the ⏱ icon in the menu bar and choose “Move and resize clocks”. \
    Drag a clock to move it, drag its corner to resize it, or right-click it to change its date, style or colour. \
    Choose “Done moving clocks” when you’re finished.

    The ⏱ menu also adds and edits clocks, and has “Copy instructions for Claude”, so Claude can fill in \
    your vacations from your calendar or email. The two clocks you see are examples.
    """
}

/// The prompt the menu bar copies for Claude, with this Mac's real file path filled in.
enum ClaudePrompt {
    static func text(settingsPath: String) -> String {
        """
        I use a Mac app called Background Countdown that shows countdown clocks on my desktop. \
        Its settings are in this file: \(settingsPath)

        Please look through my calendar and my email for upcoming vacations, trips and days off, \
        then update that file so each one has its own clock. Show me the list of clocks you plan to add \
        or change, and wait for my OK before you save the file.

        How the file works:
        - It is JSON. Keep it valid JSON. The clocks are in the "clocks" list.
        - Each clock needs "title" and "date". Write dates as YYYY-MM-DD, or YYYY-MM-DDTHH:MM for a set time, in my local time.
        - For a trip that lasts several days, add "endDate" (the last day of the trip).
        - Optional: "emoji" (one emoji), "color" (a name such as blue, teal, coral, gold, or a hex code such as #3A86FF), \
        "style" ("flip", "ring", "digital" or "minimal"), "background" ("glass", "solid", "dark" or "clear"), \
        "hoverAnimation" ("flip", "spin", "bounce", "pulse" or "none"), "repeat": "yearly" for birthdays and anniversaries, \
        "hidden": true to keep a clock but take it off the desktop, and "note" for anything I might want to remember.
        - "x" and "y" place a clock on the screen, in points from the top-left corner of my main display. "width" is its size \
        in points (about 220 to 400 looks good). Leave out x and y on new clocks and the app will find a free spot.
        - Keep the "id", "x", "y", "width" and "countFrom" of clocks that are already there, so they stay where I put them.
        - Don't delete clocks or change anything in "settings" unless I ask.

        The app notices the change within a second or two; there's no need to restart it.
        """
    }
}
