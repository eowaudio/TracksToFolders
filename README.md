#TracksToFolders

A REAPER DAW LUA script that moves imported media files into project folders based on filename.  Includes accessibility options for font size and color.  May be docked or run in a floating window. 

TRACKS TO FOLDERS (eowLABS)
========================================================================
Version:       v1.0.1
Release date:  2026.12.26
Developer:     eowLABS / Electric Owl Works LLC
Platform:      Cockos REAPER (Lua ReaScript)
License:       Proprietary freeware (see LICENSE.txt)
Website:       https://electricowlworks.com
Support:       labs@electricowlworks.com


OVERVIEW
------------------------------------------------------------------------
Tracks to Folders is a track-organization utility for REAPER. It helps
recording engineers, producers and mixers organize imported multitrack
sessions by automatically assigning tracks to destination folders based on
their names.

The script operates on a uniquely named source folder rather than sorting
the entire project. It provides a preview and requires explicit confirmation
before moving tracks. It is a Lua ReaScript, not an audio FX plug-in.


FEATURES
------------------------------------------------------------------------
- Source-folder-scoped organization of direct, non-folder child tracks.
- Ordered assignment rules using wildcards or Lua patterns.
- Case-insensitive matching of ASCII literal letters.
- First matching assignment rule takes priority.
- Moved tracks inserted directly below the destination folder header,
  preserving the moved tracks' original order.
- Optional creation of missing destination folders.
- Option to retain or safely remove an empty source header.
- Assignment preview and results, explicit Apply Moves confirmation, and
  a grouped REAPER Undo action.
- Global, reusable assignment presets.
- Dockable interface with persistent placement and optional automatic startup.
- Adjustable font size, customizable display colors, optional branded header
  and collapsible sections.
- Persistent first-launch software license acceptance.


REQUIREMENTS
------------------------------------------------------------------------
- REAPER: A current REAPER 7.x installation is recommended.
  https://www.reaper.fm/
- ReaImGui: Required. The script supports the ReaImGui 0.9 and 0.10 font APIs.
- ReaPack: Recommended to install and maintain ReaImGui.
  https://reapack.com/
- js_ReaScriptAPI: Optional, for enhanced restoration of the active REAPER
  Docker tab during automatic startup.

SWS is not required. No separate Lua or Python installation is required.
No separate logo files are required; the title images are embedded.


INSTALLATION
------------------------------------------------------------------------
1. Install ReaPack if needed. Use REAPER's resource path and place the
   appropriate ReaPack extension in UserPlugins, then restart REAPER.

2. In REAPER, open Extensions > ReaPack > Browse Packages.
   Search for ReaImGui in the default ReaTeam Extensions repository, mark it
   for installation and apply the changes. Restart REAPER if prompted.

3. Download TracksToFolders_eowLabs_v1.0.1.lua.
   In REAPER, choose Options > Show REAPER resource path in explorer/finder.
   Place the Lua file in its Scripts folder, or a subfolder such as eowLabs.

4. Open Actions > Show action list and select the Main section.
   Choose New action > Load ReaScript (or ReaScript: Load on older layouts),
   select the downloaded Lua file, then run the registered action.

5. On first launch, review the Software License, Terms of Use and Disclaimer.
   Click Accept & Continue to use the software. Decline or close the prompt
   to exit without modifying the project. Acceptance is stored locally in
   REAPER and requested again if the agreement changes.


QUICK START
------------------------------------------------------------------------
1. Save a backup of the project and stop playback or recording.
2. Place the imported tracks to be organized directly under a uniquely named
   REAPER source folder (for example, IMPORT).
3. Enter the exact source folder name in the script.
4. Load a global preset or add assignment rules. For example:

   Matching mode     Track name pattern      Destination
   -------------     ------------------      -----------
   Wildcard          Kick*                   Drums
   Wildcard          *Snare*                 Drums
   Wildcard          Gtr*                    Guitars
   Lua pattern       ^Vox                    Vocals

   Rules are evaluated from top to bottom. The first matching rule wins.

5. Choose whether to create missing destination folders and retain the
   empty source header.
6. Click Preview Assignments and review the results.
7. Click Organize Tracks..., confirm the source folder name, and review the
   refreshed preview. Click Apply Moves only when the assignments are correct.
8. Verify the resulting hierarchy and audio routing. Use REAPER Undo if
   necessary to revert the organization operation.

Only eligible tracks within the named source folder are moved. Unmatched
tracks and nested source folders remain in place. A retained empty source
header becomes an ordinary track, as REAPER folders require child tracks.

IMPORTANT: Moving tracks into different parent folders may change their
signal paths, including folder FX, volume, sends and routing. Always back
up your project and check the finished routing.


UPDATING
------------------------------------------------------------------------
Close the previous script instance before loading a new version. Existing
global assignment presets and saved display and Docker preferences are shared
between versions. If Launch at REAPER startup is enabled, disable and
re-enable it in the new version to update the registered startup action.
Update toolbar buttons or shortcuts that reference the older action.


DOCUMENTATION
------------------------------------------------------------------------
TracksToFolders_eowLabs_v1.0.1_User_Manual.pdf

The ten-page manual covers installation, usage, assignment patterns,
presets, display preferences, docking and startup, troubleshooting,
safeguards, support and the complete software license.


LICENSE AND DISCLAIMER
------------------------------------------------------------------------
This software is distributed free of charge for personal, educational,
professional and commercial use, subject to the complete Software License,
Terms of Use and Disclaimer in LICENSE.txt. It is proprietary freeware,
not an open-source license grant.

Use is at your own risk. The software is provided AS IS and AS AVAILABLE,
without warranties; limitations of liability apply to the extent permitted
by law. Modification, redistribution, resale and incorporation into other
distributed software products are subject to the restrictions in the license.
Public repository access is also subject to GitHub's applicable terms.

The full license is included in LICENSE.txt, in the Lua script and in the
user manual. The in-script agreement must be accepted before first use.
The license text controls in the event of any inconsistency with this summary.

eowLABS software is independently developed and is not affiliated with,
sponsored by or endorsed by Cockos Incorporated.


BUG REPORTS AND FEEDBACK
------------------------------------------------------------------------
Please send reports to: labs@electricowlworks.com

Helpful information includes:
- Script version, REAPER version and ReaImGui version.
- Operating system and version.
- Source and destination folder names, assignment rules and matching modes.
- Steps to reproduce the issue.
- Expected and actual results.
- Relevant ReaScript console output or screenshots.

Share only project information that you are comfortable disclosing.


ABOUT EOWLABS
------------------------------------------------------------------------
Charles H. Root, III (also known as Chaz Root) is an audio engineer,
producer, multi-instrumentalist and Chief Engineer of Electric Owl Works.
His studio work spans recording, mixing and mastering, with an emphasis on
creative collaboration and practical engineering workflows. He has discussed
his recording approach and residential studio work on the Working Class
Audio and Recording Studio Rockstars podcasts.

Electric Owl Works LLC is a residential recording studio in rural South
Wales, NY 30 minutes south of Buffalo. The studio supports artists around
the world through recording, mixing, and mastering, including work recorded
on location. eowLABS tools are designed to address recurring production and
engineering workflow efficiencies.

Electric Owl Works LLC
South Wales, New York, USA
https://electricowlworks.com
labs@electricowlworks.com

## Support eowLABS Development

eowLABS tools are provided free of charge.

If you find these tools useful and would like to support
their continued development, voluntary contributions
are greatly appreciated.

[![Buy Me a Coffee](https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png)](https://www.buymeacoffee.com/YOUR_USERNAME)

Copyright © 2026 Electric Owl Works LLC. All rights reserved.
