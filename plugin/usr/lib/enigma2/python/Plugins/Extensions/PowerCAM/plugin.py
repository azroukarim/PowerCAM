# -*- coding: utf-8 -*-
# PowerCAM plugin for Enigma2
# Universal Python 2 / Python 3 port of the original PowerCAM 1.x plugin.
# The UI scales itself to the desktop resolution of any Enigma2 receiver.

import os
import re
import subprocess

from Plugins.Plugin import PluginDescriptor
from Screens.Screen import Screen
from Components.Label import Label
from Components.ActionMap import ActionMap
from enigma import getDesktop

EXPIRE_FILE = "/tmp/expire_date.txt"


def _read_expire_info(path=EXPIRE_FILE):
    """Read the PowerCAM status file written by the binary at startup.

    Example: PowerCAM_Server_Expire_in:04-11-2028-Your_MAC_ID_is:001DEC176994-...
    Returns (expire_date, mac), or empty strings when the file is unavailable.
    """
    try:
        with open(path, "r") as f:
            data = f.read()
    except Exception:
        return "", ""
    expire_date = ""
    match = re.search(r"Expire_in\s*:\s*([0-9]{2,4}[-/.][0-9]{1,2}[-/.][0-9]{2,4})", data)
    if match:
        expire_date = match.group(1).strip()
    mac = ""
    match = re.search(r"MAC_ID_is\s*:\s*([0-9A-Fa-f:]{6,17})", data)
    if match:
        mac = match.group(1).replace(":", "").lower()
    return expire_date, mac


def _parse_expire_date(value):
    try:
        parts = re.split(r"[-/.]", value.strip())
        if len(parts) != 3:
            return None
        if len(parts[0]) == 4:
            year, month, day = int(parts[0]), int(parts[1]), int(parts[2])
        else:
            day, month, year = int(parts[0]), int(parts[1]), int(parts[2])
            if year < 100:
                year += 2000
        import datetime
        return datetime.date(year, month, day)
    except Exception:
        return None


def _expiry_text(expire_date):
    if not expire_date:
        return "Subscription Expires: Unknown"
    text = "Subscription Expires: %s" % expire_date
    expiry = _parse_expire_date(expire_date)
    if expiry is not None:
        try:
            import datetime
            days = (expiry - datetime.date.today()).days
            if days > 0:
                text += " (%d days left)" % days
            elif days == 0:
                text += " (expires today)"
            else:
                text += " (expired %d days ago)" % (-days)
        except Exception:
            pass
    return text


def _get_desktop_size():
    try:
        from enigma import getDesktop
        size = getDesktop(0).size()
        width = int(size.width())
        height = int(size.height())
        if width >= 320 and height >= 240:
            return width, height
    except Exception:
        pass
    # Safe fallback for unusual/old skins or test environments.
    return 1280, 720


def _build_skin():
    desktop_w, desktop_h = _get_desktop_size()

    # Scale the window and font to the box's actual UI resolution so the
    # plugin looks right on 576p, 720p, 1080p and 2160p desktops alike.
    win_w = max(320, int(desktop_w * 0.76))
    win_h = max(240, int(desktop_h * 0.70))
    margin_x = max(10, int(desktop_w * 0.022))
    margin_y = max(8, int(desktop_h * 0.03))
    text_w = max(200, win_w - (2 * margin_x))
    header_h = max(44, int(desktop_h * 0.085))
    gap = max(4, int(desktop_h * 0.012))
    body_y = margin_y + header_h + gap
    body_h = max(120, win_h - margin_y - body_y)

    # Draw the title with our own Label instead of the screen "title" attribute.
    # Some skins (e.g. OpenATV/Metrix) render the attribute with
    # a style that clips the text, while an explicit widget looks the same
    # on every image.
    return """
        <screen position="center,center" size="%d,%d">
            <widget name="header" position="%d,%d" size="%d,%d" font="Regular;%d" halign="center" valign="center" zPosition="1"/>
            <widget name="mac" position="%d,%d" size="%d,%d" font="Regular;%d" halign="center" valign="center" zPosition="1"/>
            <widget name="info_btn" position="%d,%d" size="%d,%d" font="Regular;%d" halign="center" valign="center" zPosition="1"/>
            <widget name="reinstall_btn" position="%d,%d" size="%d,%d" font="Regular;%d" halign="center" valign="center" zPosition="1"/>
            <widget name="uninstall_btn" position="%d,%d" size="%d,%d" font="Regular;%d" halign="center" valign="center" zPosition="1"/>
        </screen>""" % (
        win_w, win_h,
        margin_x, margin_y, text_w, header_h, header_font,
        margin_x, body_y, text_w, body_h, font_size,
        margin_x, body_y + body_h + gap, 100, font_size,
        margin_x, body_y + (body_h + gap) * 2, 120, font_size,
        margin_x, body_y + (body_h + gap) * 3, 140, font_size,
    )


class ActivEScreenMain(Screen):
    def __init__(self, session):
        self.skin = _build_skin()
        Screen.__init__(self, session)

        self["header"] = Label("PowerCAM")
        mac_address = self.get_mac_address()
        expire_date, file_mac = _read_expire_info()
        if file_mac:
            mac_address = file_mac
        self["mac"] = Label(
            "Your STB ID: %s\n\nSubscription: %s\n\nDeveloped by karimSATPRO"
            % (mac_address, _expiry_text(expire_date))
        )

        # Buttons
        self["info_btn"] = Label("Info")
        self["reinstall_btn"] = Label("Reinstall")
        self["uninstall_btn"] = Label("Uninstall")

        self["actions"] = ActionMap(["PowerCAMAction"], {
            "green": self.green,
            "ok": self.ok,
            "red": self.red,
            "blue": self.blue,
            "cancel": self.cancel,
        }, -1)

    def green(self):
        # Reinstall plugin
        import subprocess
        subprocess.run(["python3", "-m", "pip", "install", "--force-reinstall", "-q",
                        "https://raw.githubusercontent.com/azroukarim/PowerCAM/main/plugin/usr/lib/enigma2/python/Plugins/Extensions/PowerCAM/plugin.py"],
                       capture_output=True)
        self["mac"].setText(
            "Reinstalling PowerCAM...\n\nYour STB ID: %s\n\nDeveloped by karimSATPRO"
            % self.get_mac_address()
        )

    def red(self):
        # Uninstall plugin
        import subprocess
        subprocess.run(["python3", "-m", "pip", "uninstall", "-y", "powercam"],
                       capture_output=True)
        self["mac"].setText(
            "PowerCAM uninstalled.\n\nYour STB ID: %s\n\nDeveloped by karimSATPRO"
            % self.get_mac_address()
        )

    def blue(self):
        # Show info with date
        expire_date, file_mac = _read_expire_info()
        mac_addr = file_mac if file_mac else self.get_mac_address()
        self["mac"].setText(
            "Your STB ID: %s\n\n%s\n\nDeveloped by karimSATPRO"
            % (mac_addr, _expiry_text(expire_date))
        )

    def cancel(self):
        self.close()

    def ok(self):
        self.close()

    def green_action(self):
        self.green()

    def red_action(self):
        self.red()

    def blue_action(self):
        self.blue()

    def get_mac_address(self):
        mac_address = ""

        # Preferred interfaces first, then any other non-loopback interface.
        interfaces = []
        for name in ("eth0", "eth1", "wlan0"):
            interfaces.append(name)
        try:
            for name in sorted(os.listdir("/sys/class/net")):
                if name != "lo" and name not in interfaces:
                    interfaces.append(name)
        except Exception:
            pass

        for name in interfaces:
            try:
                with open("/sys/class/net/%s/address" % name, "r") as f:
                    value = f.read().strip()
                if value and value != "00:00:00:00:00:00":
                    mac_address = value
                    break
            except Exception:
                continue

        if not mac_address:
            try:
                output = subprocess.check_output(["ifconfig", "-a"])
                if not isinstance(output, str):
                    output = output.decode("utf-8", "ignore")
                current = ""
                for line in output.split("\n"):
                    if line and not line[0].isspace():
                        current = line.split()[0].rstrip(":")
                    if "HWaddr" in line:
                        mac_address = line.split("HWaddr")[1].strip().split()[0]
                    elif "ether" in line:
                        mac_address = line.split("ether")[1].strip().split()[0]
                    if mac_address and mac_address != "00:00:00:00:00:00":
                        # Prefer eth0/eth1/wlan0 if it appears later in ifconfig -a.
                        if current in ("eth0", "eth1", "wlan0"):
                            break
                        mac_address = ""
            except Exception:
                pass

        if mac_address:
            mac_address = mac_address.replace(":", "").lower()
        return mac_address or "Unknown"


def main(session, **kwargs):
    session.open(ActivEScreenMain)


def Plugins(path, **kwargs):
    return [PluginDescriptor(
        name="PowerCAM",
        description="Power ZAP Server",
        where=PluginDescriptor.WHERE_PLUGINMENU,
        icon="powercam.png",
        fnc=main,
    )]