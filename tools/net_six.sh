# six copies of the game race each other on this PC; three of them over an imitated slow line (70 ms each way, 25 ms jitter, 2 % loss)
GD=$1; S=$2; rm -f $S/m?.log
py ../tools/net_delay.py 24600 24565 70 25 0.02 112 & 
(timeout 112 $GD --headless --path . -- --test-net host 6 > $S/m1.log 2>&1) &
sleep 2; i=2; for e in "127.0.0.1 Bela" "127.0.0.1:24600 Thrown" "127.0.0.1:24600 Chan" "127.0.0.1 Leaver" "127.0.0.1:24600 Dipu"; do (timeout 110 $GD --headless --path . -- --test-net join $e > $S/m$i.log 2>&1) & i=$((i+1)); done; wait
