# HaasMesh banner and prompt. Installed as /etc/profile.d/00-haasmesh.sh by script/theme.sh.
# Only for a person at a terminal: a command sent over ssh must see no output and no changed variable.
case $- in *i*) if [ -t 1 ]; then
_hm() { # _hm <pink> <cyan> <yellow> <violet> <reset>   (all empty = plain text)
  printf '%s\n' "" \
"$3  ##   ##   ####     ####    ######  ##   ##  #######   ######  ##   ##$5" \
"$3  ##   ##  ##  ##   ##  ##  ##       ### ###  ##       ##       ##   ##$5" \
"$1  #######  ######   ######   #####   ## # ##  #####     #####   #######$5" \
"$1  ##   ##  ##  ##   ##  ##       ##  ##   ##  ##            ##  ##   ##$5" \
"$4  ##   ##  ##  ##   ##  ##  ######   ##   ##  #######  ######   ##   ##$5" \
"$2 ________________________________________________________________________$5" \
"$4      /       /      /      /     |     \\      \\      \\       \\$5" \
"$4  __ /______ /_____ /_____ /_____ | _____\\ _____\\ _____\\ ______\\ ______$5" \
"$2  HaasMesh$5 $1//$5 batman-adv mesh node" ""
}
_e=$(printf '\033')
case "${NO_COLOR:+off}${TERM:-dumb}" in
  off*|dumb) _hm; PS1='\u@\h \w \$ ';;
  *256color*|*direct*|*kitty*|*alacritty*)
    _hm "$_e[38;5;205m" "$_e[38;5;87m" "$_e[38;5;221m" "$_e[38;5;141m" "$_e[0m"
    PS1='\[\e[38;5;87m\]\u\[\e[38;5;205m\]@\h \[\e[38;5;221m\]\w \[\e[38;5;205m\]\$ \[\e[0m\]';;
  *)
    _hm "$_e[1;35m" "$_e[1;36m" "$_e[1;33m" "$_e[35m" "$_e[0m"
    PS1='\[\e[1;36m\]\u\[\e[1;35m\]@\h \[\e[1;33m\]\w \[\e[1;35m\]\$ \[\e[0m\]';;
esac
# the window title /etc/profile sets
case "${NO_COLOR:+off}$TERM" in xterm*|rxvt*) PS1='\[\e]0;\u@\h: \w\a\]'$PS1;; esac
unset _e; unset -f _hm
fi;; esac
