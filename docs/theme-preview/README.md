# Preview of the look

Everything here shows invented sample data. None of it is installed on a node.

- **`demo.html`**: the light show, played as a 48 second story on a loop (simulated data; pause button and effects switch included).
  Recordings of it are not kept in the repository (11 MB); `make.js` can record one again.
- `index.html`: the real monitor page with a stand-in for the node. Open it in a browser.
- `monitor-1600x1000.png`, `monitor-390x800.png`: pictures of it.
- `lamps-changed.png`: change marks and degraded lamps, close up.
- `terminal.png`, `terminal.txt`: the ssh login banner and prompt.
- `luci-login.png`, `luci-firewall.png`: two of LuCI's own pages, taken from the real LuCI 25.12.7 on an emulated node (not rebuilt by `make.js`).
- Rebuild the rest with `node docs/theme-preview/make.js` (add `video` for the recording) after changing `theme/` or `monitor_tab.htm`.

## Optional: matching colours for your own terminal

**For your own PC only, not shipped to nodes.** A node colours its banner and prompt; the window's background and
16-colour palette belong to your terminal program.

Windows Terminal: add to `schemes` in `settings.json`, then pick "HaasMesh Night" for the profile.

```json
{
  "name": "HaasMesh Night",
  "background": "#130826", "foreground": "#ECE4FF", "cursorColor": "#FF5CBE", "selectionBackground": "#43206E",
  "black": "#1F0F3D", "red": "#F2566C", "green": "#25C07A", "yellow": "#FFC24D",
  "blue": "#7B6CFF", "purple": "#B46CFF", "cyan": "#1FA9CC", "white": "#BCAEE3",
  "brightBlack": "#8E6FC4", "brightRed": "#FF7385", "brightGreen": "#4DFFA6", "brightYellow": "#FFE15A",
  "brightBlue": "#A79BFF", "brightPurple": "#FF5CBE", "brightCyan": "#3FE8FF", "brightWhite": "#FFFFFF"
}
```

xterm, urxvt and others that read `~/.Xresources` (load with `xrdb -merge ~/.Xresources`):

```
*background: #130826
*foreground: #ECE4FF
*cursorColor: #FF5CBE
*color0: #1F0F3D
*color1: #F2566C
*color2: #25C07A
*color3: #FFC24D
*color4: #7B6CFF
*color5: #B46CFF
*color6: #1FA9CC
*color7: #BCAEE3
*color8: #8E6FC4
*color9: #FF7385
*color10: #4DFFA6
*color11: #FFE15A
*color12: #A79BFF
*color13: #FF5CBE
*color14: #3FE8FF
*color15: #FFFFFF
```
