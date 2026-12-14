# AgriTwin field flow

The app shows one state at a time. Each state has one headline, one supporting line and one main action.
Recording controls do not exist on screen until the worker is at the division.
Distance is always measured to the nearest EDGE of the division (0 inside it), never to its centre.
Rules always come from the server (live values now: near_meters 10, leave_meters 12, max_accuracy_meters 25); the original defaults 50, 150 and 25 apply only when a value is missing. Never hard-code or show the numbers as fixed. With near and leave this close, GPS jitter must not make the state flip: require 3 consecutive fixes over at least 6 s before "Left", and say so in the tests.

| # | State | When | Headline | Supporting line | Main action | Other |
|---|---|---|---|---|---|---|
| 1 | No work | no open division | No work assigned yet / All your divisions are done | Your supervisor will assign your next division | Refresh | |
| 2 | New work | assignment or sent-back not seen before | New work: Cluster 2 | Due 31 Dec, 144 plants, 900 m NE | Start | Later. Sent back: "Sent back: Cluster 2", "Your supervisor asked for changes" |
| 3 | Getting ready | map or work details loading | Preparing Cluster 2 | Downloading map 42% | none | Retry on failure |
| 4 | Location off | permission or GPS off | Turn on location | AgriTwin needs your location to guide you to your division | Allow location | |
| 5 | Waiting for GPS | no fix | Finding your location | Check that Location is on in your phone, then stand in the open | none | Show division |
| 6 | Go there | farther than near_meters | Go to Cluster 2 | 1.2 km north-east; Recording opens when you arrive | Directions | Show division / Show me |
| 7 | Almost there | within near_meters, accuracy worse than limit | You are at Cluster 2 | Improving GPS: ±40 m, needs ±25 m | none | |
| 8 | Arrived, choose a tree | ready, plants, none chosen | Choose a tree | 142 of 144 left, nearest B01-P0017, 8 m | Go to nearest tree | tap a tree on the map; I'm done |
| 9 | Walk to tree | tree chosen, outside its radius | Walk to B01-P0017 | 12 m north-east | none until close | Can't reach it? (reason, then forms); Change tree |
| 10 | At tree | inside tree radius or reason given | B01-P0017 | Choose a form | form buttons | Change tree |
| 11 | Recording | form open | QField form | | Save | |
| 12 | Recorded | saved | B01-P0017 recorded | Sending / Sent / Saved on this phone | Next tree: B01-P0018, 4 m | Add another form |
| 13 | Recording, no plant list | ready, division without plants | Recording in Cluster 2 | Choose a form | form buttons | I'm done |
| 14 | Left | was ready, farther than leave_meters | You left Cluster 2 | Recording is paused. 180 m south | Directions | returns to 8 when back |
| 15 | GPS lost while ready | fix lost | GPS signal lost | Your open form is safe. Waiting for signal | none | never locks an open form |
| 16 | Finish | I'm done tapped | Finish Cluster 2? | 12 trees are not recorded | Yes, finish | Keep working |

Rules
- Arrive: distance <= near AND accuracy <= limit. Leave: only when distance > leave AND accuracy <= 2 x limit. No flicker between.
- Tree opens inside its radius and closes 2 m farther out, never while a form is open.
- Before arrival: no form, no tree choice for recording, no Record button, form layers read-only. Only the current position goes to the office (no trail). After arrival the trail starts, after leaving it stops.
- Several divisions: the nearest open one leads unless the worker picked one; when standing inside another open division, offer "You are in Cluster 3. Work here?" instead of jumping.
- Short messages and one vibration on arrival, on leaving, at the tree and on save. Never repeat the same message.
- Offline is said calmly; a verified cached assignment must let the worker keep working as the original plugin did.
