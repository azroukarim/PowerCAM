# PowerCAM Universal for Enigma2

A resolution-aware **PowerCAM 1.x** Enigma2 plugin distributed as compiled Python 3 bytecode (`plugin.pyc`) for deterministic loading on the target image.

The official PowerCAM packages only ship a Python 2 compiled `plugin.pyc`. This repository provides a Python 3 `plugin.pyc` and an installer that installs the compiled plugin directly, without leaving a conflicting `plugin.py` beside it.

## Features

- Uses the repository's tested Python 3 `plugin.pyc`.
- Removes stale source/bytecode files before installation.
- Auto-detects the receiver architecture:
  - `arm` — ARMv7 32-bit (Vu+ Duo 4K SE, Solo 4K, Uno 4K, Zero 4K, etc.)
  - `arm64` — AArch64 / ARM64
  - `mipsel` — MIPS little-endian
  - `mipseloe2` — MIPSEL OE 2.0 / DreamOS
  - `sh4` — STMicroelectronics SH4
- Downloads the matching official PowerCAM binary package (`files.powercam.me`) automatically.
- Installs a hardened init/cam script instead of the vendor copy: starts PowerCAM immediately in its own session (`setsid`), clears `LD_PRELOAD`/`HDS_CAM_ZAVOR` (HD Satelit `hds-cam-tranzitie`), closes stdio and ignores duplicate starts. This fixes PowerCAM being killed at boot by `HdsModuleAcces` on HD Satelit 0.8.x.
- Self-scaling UI: window and font sizes adapt to the box's real desktop resolution (576p, 720p, 1080p, 2160p), with a skin-independent visible header.
- Shows the receiver's STB ID (MAC address), PowerCAM subscription expiry date (with days left) and the link to `https://powercam.me`.
- Preserves existing `/etc/tuxbox/powercam` configuration and existing bouquets.
- Idempotent installer: never duplicates the Sky DE iCAM bouquet entry.

## Installation

### From the repository (cloned)

```sh
sh install.sh
```

### One-line install

```sh
wget -qO- "https://raw.githubusercontent.com/azroukarim/PowerCAM/main/install.sh?cb=$(date +%s)" | sh
```

### Offline universal bundle (all architectures)

Download `PowerCAM-universal.tar.gz` from the [latest release](https://github.com/azroukarim/PowerCAM/releases/latest), copy it to the receiver and run:

```sh
tar -xzf PowerCAM-universal.tar.gz
cd PowerCAM
sh install.sh
```

The bundle contains the official binary archives for all supported targets, so no binary download is needed.

### Options

```text
--arch TARGET     Force target: arm | arm64 | mipsel | mipseloe2 | sh4
--offline FILE    Use a local official powercam_v2-icam-*_py3.tar.gz archive
--no-restart      Do not restart Enigma2 after installation
--no-bouquet      Do not install/register the Sky DE iCAM bouquet
-h, --help        Show help
```

Example for a MIPS OE 2.0 box:

```sh
sh install.sh --arch mipseloe2
```

Example fully offline (copy the repo and the official archive to the box):

```sh
sh install.sh --offline /tmp/powercam_v2-icam-arm_py3.tar.gz --no-bouquet
```

The installer restarts Enigma2 automatically (`init 4` / `init 3`). Open **Plugin Menu** afterwards and PowerCAM will be listed as **PowerCAM — Power ZAP Server**.

## Uninstallation

### One-line uninstall

```sh
wget -qO- https://raw.githubusercontent.com/azroukarim/PowerCAM/main/uninstall.sh | sh
```

### From the repository (cloned)

```sh
sh uninstall.sh
```

### Uninstall options

```text
--purge           Also remove /etc/tuxbox/powercam configuration files
--keep-bouquet    Keep the Sky DE iCAM bouquet and its bouquets.tv entry
--no-restart      Do not restart Enigma2 after uninstallation
--dry-run         Show what would be removed without deleting anything
-h, --help        Show help
```

By default the uninstaller stops PowerCAM, removes the plugin menu entry, emulator binary, hash/version files and init/cam scripts, and removes the Sky DE iCAM bouquet. Your `/etc/tuxbox/powercam` configuration (`oscam.server`, etc.) and shared `libcrypto` libraries in `/usr/lib` are preserved. Use `--purge` to also delete the configuration directory.

Example dry run:

```sh
sh uninstall.sh --dry-run
```

Example full removal including configuration (use with care):

```sh
sh uninstall.sh --purge
```

## What the installer does

1. Detects CPU architecture and Python major version.
2. Downloads the official binary package for the detected target (or reuses `vendor/` / `--offline`).
3. Installs the architecture-specific `powercam` binary, `powercam_hash`, `powercam_ver.conf` and matching `libcrypto.so.*` into `/usr/lib`.
4. Installs the repository's hardened init/cam script to:
   - `/etc/init.d/softcam.PowerCAM`
   - `/usr/camscript/Ncam_PowerCAM.sh`
   - `/usr/script/PowerCAM_cam.sh`

   The vendor copies (blocking ping loop, OSD `wget` notifications, inherited `LD_PRELOAD`) are replaced.
5. Installs the Sky DE iCAM bouquet only if missing, and registers it in `/etc/enigma2/bouquets.tv` only once.
6. Installs the plugin source (`plugin.py`) and compiles it to `plugin.pyc` for Python 3.
   The source is kept in the repository for maintenance; the compiled bytecode is
   what Enigma2 actually loads at runtime. Stale bytecode files are removed.
7. Restarts Enigma2.

A temporary backup of the previous plugin and binary is stored under `/tmp/powercam-backup-*`.

## Repository layout

```text
PowerCAM/
├── install.sh
├── uninstall.sh
├── files/
│   └── softcam.PowerCAM  # hardened init/cam script (installed to all 3 paths)
└── plugin/
    └── usr/lib/enigma2/python/Plugins/Extensions/PowerCAM/
        ├── __init__.py
        ├── plugin.py       # universal Python 2/3 UI, adaptive resolution (source)
        ├── plugin.pyc      # compiled bytecode (installed by install.sh)
        ├── keymap.xml
        └── powercam.png
```

## Notes

- The PowerCAM binary itself is closed-source and remains the property of its authors (PowerCAM / X0X). It is downloaded from the official server (`files.powercam.me`); only the universal plugin UI and installer live in this repository.
- A PowerCAM subscription/renewal is still handled by `https://powercam.me`.
- Tested on a Vu+ Duo 4K SE running OpenATV 8.1 (Python 3.14) and HD Satelit 0.8.2 (Python 3.14, `HdsModuleAcces`).
- On HD Satelit 0.8.x, `hds-cam-tranzitie` launches init scripts with `LD_PRELOAD=libhdsrezolvare.so.0`. The hardened script unsets it so the PowerCAM binary can detach normally, and uses `setsid` so the daemon survives the module guard's process-group cleanup.
- Use at your own risk.

## التثبيت بالعربية

### التثبيت بأمر واحد

```sh
wget -qO- "https://raw.githubusercontent.com/azroukarim/PowerCAM/main/install.sh?cb=$(date +%s)" | sh
```

أو من داخل مجلد المستودع بعد فك الضغط:

```sh
tar -xzf PowerCAM-universal.tar.gz
cd PowerCAM
sh install.sh
```

- يدعم المعالج تلقائياً: `arm` و `arm64` و `mipsel` و `mipseloe2` و `sh4`.
- يثبّت البلوجين بصيغة `plugin.pyc` المترجمة لـ Python 3، ولا يعتمد على `plugin.py` أثناء التشغيل.
- يعرض في نافذة البلوجين: معرّف الجهاز (STB ID)، تاريخ انتهاء اشتراك PowerCAM مع عدد الأيام المتبقية، ورابط التجديد `https://powercam.me`.
- يثبّت سكربت تشغيل محسّناً بدل نسخة PowerCAM الرسمية: يشغّل PowerCAM فوراً في جلسة مستقلة (`setsid`)، ويلغي `LD_PRELOAD` و`HDS_CAM_ZAVOR` الخاصين بـ HD Satelit، فلا يتوقف عند الإقلاع ولا يقتله `HdsModuleAcces`.
- لتحديد المعالج يدوياً: `sh install.sh --arch arm`
- لتخطي قائمة Sky DE: `sh install.sh --no-bouquet`
- لتثبيت دون إعادة تشغيل: `sh install.sh --no-restart`

بعد انتهاء التثبيت أعد تشغيل الجهاز أو انتظر إعادة تشغيل Enigma2، ثم ستجد **PowerCAM** في قائمة البلوجينات.

### الحذف وإزالة التثبيت

```sh
wget -qO- https://raw.githubusercontent.com/azroukarim/PowerCAM/main/uninstall.sh | sh
```

أو من داخل مجلد المستودع:

```sh
sh uninstall.sh
```

- يحذف البلوجين والمحاكي وسكربتات التشغيل وقائمة Sky DE iCAM.
- يحافظ على إعداداتك في `/etc/tuxbox/powercam` (مثل `oscam.server`) ومكتبات `libcrypto` المشتركة.
- لحذف الإعدادات أيضاً: `sh uninstall.sh --purge`
- لمعاينة ما سيتم حذفه دون تغيير شيء: `sh uninstall.sh --dry-run`
- للإبقاء على القائمة: `sh uninstall.sh --keep-bouquet`
- دون إعادة تشغيل: `sh uninstall.sh --no-restart`
