#make /www/allnodes.txt: the hub's list of every node that ever joined (one address per line)
D=$(dirname "$0")
W=${HAASMESH_WWW:-/www}
myip=`sh "$D/myip.sh"`
nodes=`sh "$D/nodes.sh"`
#the db of nodes is only kept on the hub
if [ `echo $myip | cut -f 4 -d . ` -eq 1 ]; then
  touch $W/allnodes.txt
  for n in $nodes; do
    grep -x $n $W/allnodes.txt >/dev/null
    if [ $? -eq 1 ]; then echo $n >> $W/allnodes.txt; fi
  done
fi
# keep only plain node addresses: this file is read by joining nodes, shown in the monitor tab and used for ssh
cat $W/allnodes.txt | grep -xE '192\.168\.2\.([1-9]|1[0-9])' | uniq > /tmp/allnodes.$$
cp /tmp/allnodes.$$ $W/allnodes.txt; rm -f /tmp/allnodes.$$
