while true; do
 #echo "alfred info"
 /root/script/myip.sh | alfred -s 64
 if [ $? -eq 0 ]; then
  echo `/root/script/myip.sh` `date` | alfred -s 65
  echo `/root/script/myip.sh` `echo qqq` `ifconfig |grep HWaddr |sed s%$%qqq%g` | alfred -s 66
  if command -v iwinfo >/dev/null 2>&1; then   # nothing to report where iwinfo is missing; without a radio the loop is simply empty
    for w in `iwinfo |grep ESSID|cut -d " " -f 1`; do echo -n "$w = "; echo -n `iwinfo $w info | grep Channel`; echo -n " = "; echo `iwinfo $w assoclist | grep SNR | grep dBm | cut -d / -f 1`; done | alfred -s 67
  fi
 else
  #restart alfred and batadv-vis
  killall alfred
  killall batadv-vis
  if [ `/root/script/myip.sh | cut -f 4 -d . ` -eq 1 ]; then
    echo "master hub"
    ALFREDMASTER="-m "
  else
    echo "just a node"
  fi
  alfred $ALFREDMASTER -i br-lan &> /dev/null &  # and -m for master on hub
  batadv-vis -i bat0 -s &> /root/batadv-vis.log &
 fi
 sleep 30
 /root/script/bathosts.sh
 cp /etc/bat-hosts /etc/ethers
 sleep 30
done

