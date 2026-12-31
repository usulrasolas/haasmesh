myip=`/root/script/myip.sh`
nodes=`/root/script/nodes.sh`

#restart alfredinfo if it's gone for some reason
if [ `ps|grep -c alfredinfo` -gt 1 ]; then
  true; #echo "alfredinfo already running"
else
  echo "restart alfredinfo"
  /root/script/alfredinfo.sh &> /root/alfredinfo.log &
fi

#the db of nodes is only kept on the hub
if [ `echo $myip | cut -f 4 -d . ` -eq 1 ]; then
  master=1
  /root/script/allnodes.sh # remake the file (also done in bathosts.sh periodically)
  allnodes=`cat /www/allnodes.txt | sort`
else
  master=0
  allnodes=`echo $nodes | sort`
fi

pings=`for i in $allnodes ; do echo $i; /root/script/pingip.sh $i ; done | grep seq=0`
links=`/root/script/nodelinks.sh`
allgood=1
echo "<table><tr> <th>Node IP</th> <th>Mesh</th> <th>Ping</th> <th>Link quality</th> <th>Wi-Fi clients</th> </tr>"
for n in $allnodes; do
  echo "<tr><th>"
  if [ "$n" == "$myip" ]; then
   echo "$n"
  else
   echo "<a href=\"http://${n}\" rel=\"noopener noreferrer\" target=\"_blank\">$n</a>"
  fi

  nn=`echo $n | cut -f 4 -d .`

  echo "</th><th>"
  echo "${nodes}" | grep -x $n >/dev/null
  if [ $? -eq 1 ]; then echo "<span class="reddot" onclick=\"removeNode(${nn})\"></span>"; allgood=0;
  else echo "<span class="greendot" onclick=\"flashNode(${nn})\"></span>"; fi

  echo "</th><th>"
  tq=`echo "$links" | sed -n "s/^tq $n //p"`; [ "$n" == "$myip" ] && tq="this node"
  clients=`echo "$links" | sed -n "s/^clients $n //p"`
  echo $pings | grep "${n}:" >/dev/null
  if [ $? -eq 1 ]; then echo "<span class="reddot" onclick=\"removeNode(${nn})\"></span>"; allgood=0; echo `date +"[%m-%d %H:%M:%S]"` node_$nn >> /www/failedpings.txt
    clients=""   # the last count a silent node published says nothing
  else
    # the time that ping took: a plain number or nothing. The page shows it only with the theme on (theme/synth.js)
    ms=`echo "$pings" | sed -n "s/^64 bytes from $n: .* time=\([0-9]\{1,5\}\.[0-9]\{1,3\}\) ms$/\1/p" | head -n 1`
    echo "<span class="greendot" data-ms=\"$ms\" onclick=\"flashNode(${nn})\"></span>"; fi

  echo "</th><th>${tq:-no data}</th><th>${clients:-no data}</th></tr>"
done
echo "</table>"
echo -n "Status as of `date`, script code version 1.01, firmware built on "
cat /etc/haasmesh/version 2>/dev/null || echo unknown

if [ $allgood -eq 0 ]; then echo "<br>Click on a red mesh or ping dot to remove the node from the list."; fi

if [ $master -eq 1 ]; then echo "<br>Click on a green mesh or ping dot to flash the LED on that node."
else echo "<br>Click on my green mesh or ping dot to flash my LED."
fi

nf=`wc -l /www/failedpings.txt |cut -f 1 -d " "`
echo "<br><a href="/failedpings.txt">Failed pings history: ${nf} failed pings</a>"
touch /www/failedpings.txt
if [ $nf -gt 3000 ]; then rm /www/failedpings.txt ; echo " - Cleared failed pings file!"; fi
touch /www/failedpings.txt

