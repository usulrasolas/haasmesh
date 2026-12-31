cd /root

#try to make link
ln -fs /root/haasmesh/script /root/script
if [[ -L /root/script && -d /root/script ]]; then 
  echo "script is a link";
else
  echo "could not make script link, so copying"
  cp -r haasmesh/script ./
fi

#don't ask
rm -f script/script

# never let the repo's placeholder signing key replace a real key already on this node
KEEPKEY=""
if [ -s /etc/haasmesh/firmware.pub ] && ! grep -q CHANGE_ME /etc/haasmesh/firmware.pub; then
  KEEPKEY=/tmp/firmware.pub.keep; cp /etc/haasmesh/firmware.pub $KEEPKEY
fi
cp -r haasmesh/etc/* /etc/
# build inputs, not node config: diffconfig_* are not uci files and make "uci show" print parse errors
rm -f /etc/config/diffconfig_* /etc/config/network_* /etc/config/wireless_*
if [ -n "$KEEPKEY" ]; then cp $KEEPKEY /etc/haasmesh/firmware.pub; rm -f $KEEPKEY; fi
mkdir -p /usr/lib/lua/luci/controller/myapp; ln -fs /root/haasmesh/haas_mesh_tab.lua  /usr/lib/lua/luci/controller/myapp/haas_mesh_tab.lua
mkdir -p /usr/lib/lua/luci/view/myapp; ln -fs /root/haasmesh/monitor_tab.htm /usr/lib/lua/luci/view/myapp/monitor_tab.htm
cp haasmesh/newhaasnode /www/cgi-bin/
cp -r haasmesh/springy /www/
cp -r haasmesh/node_modules /www/
ln -fs /root/haasmesh/dotbottom.html /www/dotbottom.html
ln -fs /root/haasmesh/dottop.html /www/dottop.html
cp haasmesh/index.html /www/
cp haasmesh/keep.d/ssh /lib/upgrade/keep.d/
# the look (theme/): on unless /etc/haasmesh/theme says off
mkdir -p /usr/share/haasmesh; rm -rf /usr/share/haasmesh/theme; ln -s /root/haasmesh/theme /usr/share/haasmesh/theme
ash /root/script/theme.sh
cd -

echo "starting monitoring"
ash /root/script/monstart.sh
