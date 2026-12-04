## Notes

Thanks to Don Rawitsch, Bill Heinemann and Paul Dillenberger for creating The Oregon Trail.

Copy images of your two original Apple II disks (140 KB .dsk files, any file name) to ports/oregontrail/disks/. No game data is included.

The first launch asks you to press each button once, then shows a test page. Press Start to play. Hold Start and X for a second during the game to run the setup again.

Display: the game stretches to fill the whole screen by default. Put one word in display.txt to change it: fill (default), 43 (true Apple II 4:3 shape with side bars) or square (square pixels, smaller).

Optional files (in ports/oregontrail/conf/love/oregontrail/, or directly in the game folder): speed.txt (1.0 = Apple II pace), travel_delay.txt (seconds the wagon pauses per day, 0 to 2) and music_tempo.txt (note length multiplier).

## Controls

| Key | Action |
|--|--|
| D-Pad | Choose letters, numbers and menu items; aim in hunting; steer the raft |
| A | Select / add the shown character / fire in hunting |
| B | Delete a character / start or stop walking in hunting |
| X | Next character group / turn rifle left in hunting |
| Y | Turn rifle right in hunting |
| Start | Finish a typed entry / end the hunt |
| Any button | Stop the wagon while traveling; continue at "Press SPACE BAR" screens |
| Select + Start | Quit |

## Compile

Pure Lua, no compile step: run with `love oregontrail/` (LOVE 11.5). Uses PortMaster's shared love_11.5 runtime. Headless tests: `dev/test_headless.lua` (texlua / Lua 5.3 with a bit shim).
