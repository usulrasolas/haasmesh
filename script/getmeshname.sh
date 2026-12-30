sh "$(dirname "$0")/hasradio.sh" || { echo "no radio"; exit 0; }
uci get wireless.mesh0.mesh_id
