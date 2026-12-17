# Wi-Fi and Bluetooth firmware

> **DRAFT.**

The JMSC200A's Wi-Fi/Bluetooth chip, a Realtek RTL8822ES, runs firmware supplied by Realtek. The
Linux driver loads these files:

| File | For |
|---|---|
| `/lib/firmware/rtw88/rtw8822e_fw.bin` | Wi-Fi |
| `/lib/firmware/rtw88/rtw8822e_wow_fw.bin` | Wi-Fi (wake-on-WLAN) |
| `/lib/firmware/rtl_bt/rtl8822es_fw.bin` | Bluetooth |
| `/lib/firmware/rtl_bt/rtl8822es_config.bin` | Bluetooth (UART settings) |

These files are **not yet in linux-firmware**, and their licence does not clearly allow this
project to redistribute them. They are therefore **not included** in the images or the release
downloads.

## Current state

Realtek has been asked to add the RTL8822E firmware to linux-firmware. Once that happens, the
images will include it through Debian's normal firmware package and this page will be removed.

## Until then

- Use Ethernet. Everything except Wi-Fi and Bluetooth works without these files.

Your box's own Android system already contains this firmware: the Bluetooth files as files in its
vendor partition, the Wi-Fi firmware inside Realtek's Android Wi-Fi driver. During stage 1 the
installer takes them from **your own unit** and installs them on that unit only *(to build)*:

- the files are read from Android, checked (size, header, version) and copied into the Linux
  system; they are never uploaded or shared, and not stored in the backup on your PC;
- if a file is missing or does not pass the check, the installation continues without it and
  tells you so; Wi-Fi/Bluetooth then stay off and everything else works (use Ethernet);
- the files stay in place across updates. Once Realtek's firmware is in Debian's firmware package,
  that package takes over.

Do not share these files with others or post them online: they are Realtek's and come with your
box.
