if [ $# -lt 1 ]; then echo "have to enter 1 argument, a pw"; exit; fi

if [ `/root/script/myip.sh | cut -f 4 -d . ` -eq 1 ]; then
echo "master hub"

. /root/script/pkg.sh
pkg_ensure openssh-client-utils

test -f /root/.ssh/id_rsa
if [ $? -eq 1 ]; then
   rm -f /root/.ssh/id_rsa*; ssh-keygen -f /root/.ssh/id_rsa -N ""
fi

for n in `/root/script/nodes.sh`; do
   if [ $n == "192.168.2.19" ]; then echo "skipping 192.168.2.19"; continue; fi # don't try to do this dummy node
   echo "Setting pw and key for node $n "
   ssh-keygen -R $n #remove old entry for this node from known_hosts
   ssh-keyscan $n >> /root/.ssh/known_hosts
   #ssh $n 'passwd -d root' # remove root password
   # add the hub key unless it is there already; keys built into the image (your SSH_PUBKEY) stay
   ssh $n 'k=$(cat); grep -qxF "$k" /etc/dropbear/authorized_keys 2>/dev/null || echo "$k" >> /etc/dropbear/authorized_keys' < /root/.ssh/id_rsa.pub
   printf '%s\n%s\n' "$1" "$1" | ssh $n passwd   # the password is data on stdin, never part of a command line
done

else
echo "just a node"
echo "Setting pw for me"
printf '%s\n%s\n' "$1" "$1" | passwd
fi
