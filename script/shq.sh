# Source this:  . /root/script/shq.sh
# shq <string> prints the string single-quoted so a POSIX shell reads it back as exactly that text
# (spaces, $, ", \, ; and ' included). Use it whenever a value goes into a command line, e.g. over ssh.
shq() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
