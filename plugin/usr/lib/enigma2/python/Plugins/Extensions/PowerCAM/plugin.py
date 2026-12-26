# -*- coding: utf-8 -*-
# PowerCAM plugin for Enigma2
# Universal Python 2 / Python 3 port of the original PowerCAM 1.x plugin.
# The UI scales itself to the desktop resolution of any Enigma2 receiver.

import os
import subprocess

from Plugins.Plugin import PluginDescriptor
from Screens.Screen import Screen
from Components.Label import Label
from Components.ActionMap import ActionMap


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
    text_h = max(140, win_h - (2 * margin_y))
    font_size = max(16, int(desktop_h * 0.048))

    return """
        <screen position="center,center" size="%d,%d" title="PowerCAM">
            <widget name="mac" position="%d,%d" size="%d,%d" font="Regular;%d" zPosition="1" halign="center" valign="center"/>
        </screen>""" % (win_w, win_h, margin_x, margin_y, text_w, text_h, font_size)


class ActivEScreenMain(Screen):
    def __init__(self, session):
        self.skin = _build_skin()
        Screen.__init__(self, session)

        self["mac"] = Label()
        mac_address = self.get_mac_address()
        self["mac"].setText(
            "Your STB ID: %s\n\nVisit https://powercam.me to renew your PowerCAM Server" % mac_address
        )
        self["actions"] = ActionMap(["PowerCAMAction"], {
            "green": self.green,
            "ok": self.ok,
            "red": self.red,
            "blue": self.blue,
            "cancel": self.cancel,
        }, -1)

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

    def cancel(self):
        self.close()

    def red(self):
        self.close()

    def blue(self):
        self.close()

    def green(self):
        self.close()

    def ok(self):
        self.close()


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
