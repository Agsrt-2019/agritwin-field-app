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
