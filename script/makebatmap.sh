# Builds the map page /www/dotbat.html: dottop.html + four JavaScript strings of data + dotbottom.html.
# All four data streams can be written by any device on the LAN (alfred has no password; DHCP clients
# choose their own host names), and the page is served from the same address as the admin interface.
# So a quote or a "<" in the data must never end the string or open a tag.
D=$(dirname "$0")
W=${HAASMESH_WWW:-/www}
BH=${HAASMESH_BATHOSTS:-/etc/bat-hosts}
LEASES=${HAASMESH_LEASES:-/tmp/dhcp.leases}
# alfred and batadv-vis output is JSON-escaped already (\" \\ \x0a), which the page relies on: only ' and < are added
san() { sed -e "s/'/\\\\x27/g" -e 's/</\\x3c/g'; }
# local text files: escape backslashes as well
santxt() { sed -e 's/\\/\\\\/g' | san; }

cat $W/dottop.html > $W/dotbat.html

sh "$D/bathosts.sh" >> $W/dotbat.html

# batvis
echo -n "var txt = '" >> $W/dotbat.html
batadv-vis -f jsondoc | san | sed -e 's%$%\ \\%' >> $W/dotbat.html
echo "'" >> $W/dotbat.html

# the wifi strengths
echo -n "var txt2 = '" >> $W/dotbat.html
alfred -r 67 | tr '\n' ' ' | sed -e 's/  */ /g' -e 's/ $//' | san >> $W/dotbat.html
echo "'" >> $W/dotbat.html

# the bat-hosts
echo -n "var txt3 = '" >> $W/dotbat.html
cat $BH | santxt | sed -e 's%$%\ ||\\%' >> $W/dotbat.html
echo "'" >> $W/dotbat.html

# the dhcp leases
echo -n "var txt4 = '" >> $W/dotbat.html
cat $LEASES | santxt | sed -e 's%$%\ ||\\%' >> $W/dotbat.html
echo "'" >> $W/dotbat.html

cat $W/dotbottom.html >> $W/dotbat.html

echo "<h4><a href=\"../../../../dotbat.html\">Click to view map</a></h4>"
