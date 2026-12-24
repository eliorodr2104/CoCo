-- Lays out the Finder window of a mounted, writable CoCo disk image. scripts/build-dmg.sh runs it as
--
--   osascript packaging/dmg/apply-layout.applescript <volume name> <app name>
--
-- with layout.env exported. Run by hand, it reads the layout.env beside it. The background must
-- already be on the volume, in .background.

-- Finder's bounds include the title bar: 28 pt up to macOS 15, 32 pt after. With the smaller one the
-- picture always fills the window, and a taller bar only hides its last 4 pt.
property titleBarHeight : 28

on run argv
	if (count of argv) is not 2 then error "usage: apply-layout.applescript <volume name> <app name>"
	set {volumeName, appName} to argv

	set windowX to setting("DMG_WINDOW_X") as integer
	set windowY to setting("DMG_WINDOW_Y") as integer
	set windowRight to windowX + (setting("DMG_WINDOW_WIDTH") as integer)
	set windowBottom to windowY + (setting("DMG_WINDOW_HEIGHT") as integer) + titleBarHeight
	set iconSize to setting("DMG_ICON_SIZE") as integer
	set textSize to setting("DMG_TEXT_SIZE") as integer
	set appPosition to {setting("DMG_APP_X") as integer, setting("DMG_APP_Y") as integer}
	set applicationsPosition to {setting("DMG_APPLICATIONS_X") as integer, setting("DMG_APPLICATIONS_Y") as integer}

	set backgroundName to setting("DMG_BACKGROUND_FILE")

	tell application "Finder"
		tell disk volumeName
			open
			set theWindow to container window
			set current view of theWindow to icon view
			set toolbar visible of theWindow to false
			set statusbar visible of theWindow to false
			set pathbar visible of theWindow to false
			set sidebar width of theWindow to 0
			set bounds of theWindow to {windowX, windowY, windowRight, windowBottom}

			set viewOptions to icon view options of theWindow
			set arrangement of viewOptions to not arranged
			set icon size of viewOptions to iconSize
			set text size of viewOptions to textSize
			set label position of viewOptions to bottom
			set shows item info of viewOptions to false
			set shows icon preview of viewOptions to false
			set background picture of viewOptions to file (".background:" & backgroundName)

			set position of item appName to appPosition
			set position of item "Applications" to applicationsPosition

			update without registering applications
			-- Finder writes .DS_Store a moment later, and when the window closes.
			delay 2
			close
			delay 1
		end tell
	end tell
end run

on setting(name)
	set value to system attribute name
	if value is "" then
		set layoutFile to quoted form of (do shell script "dirname " & quoted form of POSIX path of (path to me)) & "/layout.env"
		set value to do shell script ". " & layoutFile & "; printf %s \"$" & name & "\""
	end if
	if value is "" then error name & " is missing from layout.env"
	return value
end setting
