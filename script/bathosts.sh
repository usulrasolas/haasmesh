#make /www/allnodes.txt
sh "$(dirname "$0")/allnodes.sh"

#make /etc/bat-hosts (names for batctl; also copied to /etc/ethers by alfredinfo.sh)
# The data comes from alfred, which any LAN device can write to: only a real MAC and a real node address get in.
BH=${HAASMESH_BATHOSTS:-/etc/bat-hosts}
alfred -r 66 |sed "s%qqq%\n%g" | grep "{\|HWaddr" > /tmp/alfmacs.txt
echo -n "" > $BH # clear the old file
while read p; do
  #echo $p
  echo $p | grep { > /dev/null
  if [ $? -eq 0 ]; then
   #mac=`echo "$p" | cut -d " " -f 2 |sed 's%\"%%' | sed 's%\",%%' `
   ip=`echo "$p" | cut -d " " -f 3 |sed 's%\"%%' `
   echo "$ip" | grep -qxE '192\.168\.2\.([1-9]|1[0-9])' || ip=""
   ipn=97 # will be an "a"
   #echo $mac $ip
  else
   mac=`echo $p | cut -d " " -f 5`
   echo "$mac" | grep -qxE '([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}' || continue
   [ -n "$ip" ] || continue
   #check if we already seen this mac
   grep $mac $BH > /dev/null
   if [ $? -eq 0 ]; then
     true
   else
     ipnc=`printf '%b' $(printf '\\%03o' $ipn )` # adds the character "a b c ... "
     echo $mac ${ipnc}-${ip} >> $BH
     let "ipn=ipn+1"
     if [ $ipn -gt 122 ]; then ipn=65; fi; #when we run out of lowercase, start using capital A B C ... 
     if [ $ipn -eq 91 ]; then ipn=97; fi; #don't use special characters, start back with a b c ...
   fi
  fi
done < /tmp/alfmacs.txt
