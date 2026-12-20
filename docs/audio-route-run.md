# Audio route device run

Three suspected hiccups when headphones change during a recording. None has been
seen on a real iPhone yet. Run each, write `CONFIRMED` or `NOT CONFIRMED` in the
Result column, then have this card's plan
(`plans/2026-12-20-tune-audio-restarts-headset-airpods.md`) run again: it lands
the fix for each confirmed row only.

Reading the phone's notes: connect the iPhone to the Mac by cable, open Console
on the Mac, pick the iPhone, type `audio-route` in the search box and press
Start. Each restart writes a line (`restart ... ok` or `failed`); each start
writes the input sample rate and channel count.

| # | Hiccup | On the phone | If it is real you see | Result |
|---|---|---|---|---|
| 1 | Wired headset unplugged: two restarts | Open Console as above; start a recording with a wired headset plugged in, pull the plug | Two "restart" lines within a second of each other | PENDING |
| 2 | Call after a failed headphone switch keeps the headphone label | Start a recording on AirPods, switch them off; if the card asks for Resume, have someone call within a minute, answer, hang up, press Resume, then Stop | The meeting lists that pause as "headphones changed", not "call or alarm" | PENDING |
| 3 | AirPods taking over leaves the recording waiting | Start a recording on the phone's own microphone, put the AirPods in | The card shows "Paused by a call - tap to resume" (and the notes show a sample rate of 0) | PENDING |
