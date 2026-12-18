Debian Linux for the Jio JMSC200A - release @VERSION@
=====================================================

Unofficial, Debian-based. Not affiliated with Jio, Amlogic, Realtek or Debian.

FLASH AT YOUR OWN RISK. Installing changes the software on the box's internal
storage and can leave it unable to start. The author is not responsible for
any damage or loss; there is no warranty (LICENSE.txt, sections 11 and 12).
Use only a box you own and can afford to lose. Installing ERASES Android's
user data (apps, logins, files in Android).

Debian 13 (trixie) ARM64 is included in images/rescue.img. The installer
unpacks it automatically. No Debian ISO or separate OS download is needed.
Do not flash individual images. Save Android files separately before starting:
the verified partition backup excludes Android user data.

What you need
-------------
- A Jio JMSC200A that is already unlocked and rooted (not covered here),
  with a detectable active Android slot. The installer selects the opposite
  boot partition automatically. Only active _b has been tested on hardware.
- A Windows 10/11 or Linux PC, a USB cable (or the box on your network),
  about 10 GB free disk space on the PC.
- Windows can download adb if missing. On Debian/Ubuntu: sudo apt install adb
- An Ethernet cable from the box to your router (recommended).
- 30-60 minutes. Do not unplug the box while it installs.

How to install
--------------
1. Unpack this whole zip into a folder with a short path, e.g. C:\jmsc200a
2. On the box (Android): Settings > Device Preferences > About: tap "Build"
   7 times. Then Developer options: turn on USB debugging. Connect the USB cable.
3. Windows: double-click install.bat
   Linux:   ./install.sh
4. Choose "1) Install Linux" and follow the instructions. The installer:
   - checks the downloaded files and the box (nothing is changed),
   - verifies a partition backup in "backups" (keep it!),
   - asks for your Linux user name and password,
   - asks you to type I ACCEPT THE RISK,
   - installs and waits until Linux has started (5-20 minutes).
5. Log in: ssh <user>@jmsc200a.local  (or the IP address shown on the TV),
   or with a USB keyboard on the TV. Wi-Fi: sudo nmtui

Back to Android: run the installer again and choose "3) Return to stock Android".
Problems: open docs/RECOVERY.md in this folder, or use option 4 (diagnostics).

Documentation and source code:
  https://github.com/themayankraut/linux-amlogic-sc2-images
Kernel source: https://github.com/themayankraut/linux-amlogic-sc2
