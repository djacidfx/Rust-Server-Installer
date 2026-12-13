# Server tags, wipe timer and honest server listings

[Home](Home) · [Wipes](Wipes-and-Scheduling) · [Branding](Server-Branding-and-Discovery)

## Server browser tags

Facepunch documents `server.tags` as a comma-separated list. Examples include `weekly`, `biweekly`, `monthly`, `pve`, `roleplay`, and `vanilla`. **Do not combine mutually exclusive tags** such as weekly and monthly; tags should describe the server you actually operate.

Example server console configuration (verify against your build):

```text
server.tags weekly,pve
```

Some tags may be set automatically by other variables. Consult the [official tag list](https://wiki.facepunch.com/rust/server-browser-tags).

## Wipe timer is not a wipe scheduler

**Critical distinction:** The in-game wipe timer is a *display and game-event schedule*, not a guarantee that your server's world files will be deleted on time. You still need an actual maintenance procedure or a tested automation to stop, back up, wipe, and restart the server.

Facepunch documents `wipetimer.wipeTimezone`, `wipetimer.wipeDayofWeek`, `wipetimer.wipeHourofDay`, and override variables. Verify the resulting schedule with the `PrintWipe` command in the server console.

## Avoid surprises

1. Choose a map/blueprint wipe policy and publish it.
2. Set accurate browser tags.
3. Configure the timer and time zone; run `PrintWipe`.
4. Independently configure the **actual** wipe operation if desired.
5. Test the destructive automation on a disposable identity.
6. Ensure backups complete before deletion, and protect against missed/duplicate jobs.

Official references: [Server tags](https://wiki.facepunch.com/rust/server-browser-tags) · [Wipe timer](https://wiki.facepunch.com/rust/server-wipe-timer).
