# Prints the addresses of the mesh nodes, one per line.
# The list comes from alfred, which ANY device on the LAN or Wi-Fi can write to without a password,
# and callers pass these values to ssh and into web pages. So nothing but a plain node address
# (192.168.2.1 to 192.168.2.19) is ever printed.
batctl n 2>&1 |grep Error > /dev/null
if [ $? -eq 0 ]; then
#not a bat node
route|grep default|awk '{print $2}'| grep -xE '192\.168\.2\.([1-9]|1[0-9])'
else
alfred -r 64 | cut -d '"' -f 4 | cut -d \\ -f 1 | grep -xE '192\.168\.2\.([1-9]|1[0-9])' | sort -u
fi
