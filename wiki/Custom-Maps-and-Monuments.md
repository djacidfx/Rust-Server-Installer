# Custom maps and monuments

[Home](Home) · [Configuration](Server-Configuration) · [Modded setup](Modded-Server-Setup)

Custom maps can make a server distinctive. They can also make every new player stare at a download error. Plan accordingly.

## Where maps come from

Map creators and marketplaces may offer free or paid maps; [Lone.Design](https://lone.design/) and [Codefling](https://codefling.com/) are discovery options. Verify licensing, compatibility, version, dependencies, and whether redistribution to clients is permitted. A map is not automatically a plugin.

## The supported download model

Facepunch's [custom-map hosting guide](https://wiki.facepunch.com/rust/Hosting_a_custom_map) documents `+server.levelurl` with a **direct-download URL**. New players download the map from that URL; the hosting endpoint must remain accessible. A share page that requires clicking “Download” is not equivalent to a direct map URL.

**Illustrative startup argument:**

```text
+server.levelurl "https://maps.example.invalid/your-map.map"
```

Replace the placeholder with a real, accessible direct URL. For custom maps, Facepunch advises removing procedural `+server.seed` and `+server.worldsize` arguments. Do not paste this into an existing launcher without inspecting its current map settings.

## Installation checklist

1. Check the map's target Rust build, required extensions, and allowed hosting method.
2. Back up your current world and record the existing map settings.
3. Host the map at a stable direct-download URL with sufficient bandwidth.
4. Test that requesting the URL downloads the map file directly.
5. Gracefully stop the server.
6. Configure `server.levelurl` and remove conflicting procedural map parameters.
7. Install only the extensions the map publisher requires, using official compatible releases.
8. Start the server, watch download and world-load logs, then test from a **fresh client**.
9. Confirm monuments, NPCs, puzzles, and spawn points behave as intended.
10. Keep the old map, URL, configuration, and backup for rollback.

## Troubleshooting

**Server cannot download:** Redirect to an HTML landing page, blocked access, expired link, TLS problem, or unavailable host. **Clients fail:** File inaccessible to clients, changed map content at the same URL, or mismatch. **Broken monuments/NPCs:** Missing extension, unsupported map version, or conflicting plugin.

Do not rely on a local `file:///` URL for a public server: Facepunch warns that clients cannot obtain that locally hosted map.

[Official Facepunch map guide](https://wiki.facepunch.com/rust/Hosting_a_custom_map).
