-- Usage: osascript click.applescript <pid> <button identifier or title>
on run argv
	set thePid to (item 1 of argv) as integer
	set wanted to item 2 of argv
	tell application "System Events"
		set p to first process whose unix id is thePid
		set frontmost of p to true
		set seen to {}
		repeat 5 times
			set seen to {}
			-- Newest elements (sheets, dialogs) come last, so search backwards.
			set found to entire contents of window 1 of p
			repeat with i from (count of found) to 1 by -1
				set e to item i of found
				try
					if role of e is "AXButton" then
						-- SwiftUI puts a button's text on the button or on its children.
						set labels to {}
						set parts to {e}
						try
							set parts to parts & (entire contents of e)
						end try
						repeat with part in parts
							repeat with attr in {"AXTitle", "AXDescription", "AXValue", "AXIdentifier"}
								try
									set end of labels to (value of attribute (attr as text) of part) as text
								end try
							end repeat
						end repeat
						try
							set end of labels to "attributes: " & ((name of attributes of e) as text)
						end try
						set seen to seen & labels
						if labels contains wanted then
							click e
							return
						end if
					end if
				end try
			end repeat
			delay 1
		end repeat
	end tell
	set AppleScript's text item delimiters to " | "
	error "Button not found: " & wanted & " in " & (seen as text)
end run
