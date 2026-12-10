# Phase 1 device checklist

Record a result and any useful detail for each check.

| # | Check | Expected | Pass/Fail | Notes |
|---:|---|---|---|---|
| 1 | Uninstall any earlier AgriTwin test build if it was signed with a different key | Current build installs cleanly |  |  |
| 2 | Sign in as a worker | Worker account signs in and sees its intended experience |  |  |
| 3 | Sign in as an owner | Owner account signs in and sees its intended experience |  |  |
| 4 | Enter a wrong password | Sign-in is rejected with a clear error |  |  |
| 5 | Turn off signal at sign-in | Offline state is handled clearly; no false sign-in success |  |  |
| 6 | Open Today | Today view loads and presents the worker's tasks |  |  |
| 7 | Download a project | Project downloads and is available on the device |  |  |
| 8 | Open the downloaded project | Project opens successfully |  |  |
| 9 | Go offline, record data with a photo | Record and photo are saved locally without signal |  |  |
| 10 | Restart the phone | App and unsynced record remain available |  |  |
| 11 | Restore signal and sync | Offline record and photo sync successfully |  |  |
| 12 | Open the plugin | Plugin opens without showing a prompt |  |  |
| 13 | Check hidden tools | Tools intended to be hidden are not exposed |  |  |
| 14 | Open About | About identifies AgriTwin and shows expected app information |  |  |
| 15 | Sign out while data is unsent | User is warned and unsent data is preserved |  |  |
| 16 | Install alongside QField (sync QField first) | Both apps coexist; QField data is synced before AgriTwin is tested |  |  |

## Phase 2 field feature checks

Record field evidence when a pilot build is available. Leave each result blank until observed on a device.

| # | Check | Expected | Pass/Fail | Notes |
|---:|---|---|---|---|
| 17 | Save an offline form with a photo | Record and photo remain on device and sync after connection returns |  |  |
| 18 | Restart with queued forms and positions | Queued forms, photos and position points remain available |  |  |
| 19 | Check GPS accuracy gate | Recording becomes ready only with accuracy at or below 25 m and within 50 m |  |  |
| 20 | Walk beyond and back within readiness thresholds | Readiness remains through GPS loss/poor fixes and leaves only beyond 150 m with a qualifying fix |  |  |
| 21 | Check plant radius and 2 m close hysteresis | Gate opens at plant radius and remains open through radius + 2 m |  |  |
| 22 | Use Record anyway with a reason | Trimmed reason of at least 3 characters enables the outside record |  |  |
| 23 | Save a plant record and choose next plant | Saved state is shown and the nearest unchecked plant is offered next |  |  |
| 24 | Correct a sent-back record | Existing supervisor review reason appears and the worker can correct their own record |  |  |
| 25 | Finish a division | Division is submitted and completion notification is received |  |  |
| 26 | Reach the 20,000-point position queue cap | Oldest points are dropped only after capacity is exceeded |  |  |
| 27 | Sync queued positions | Uploads are sent in batches of at most 500 and retained on failure |  |  |
| 28 | View the current visit path | Cleaned path is solid and recent unprocessed points appear as a dashed tail |  |  |
| 29 | Sign out with unsent work | User is warned and unsent work remains available for sync |  |  |
| 30 | Use built-in app with existing project-plugin workers | Both worker paths can operate on the same pilot farm |  |  |
