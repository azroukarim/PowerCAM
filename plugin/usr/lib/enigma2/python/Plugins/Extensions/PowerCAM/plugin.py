# -*- coding: utf-8 -*-
# PowerCAM plugin for Enigma2
# Universal Python 2 / Python 3 port of the original PowerCAM 1.x plugin.
# The UI scales itself to the desktop resolution of any Enigma2 receiver.

import os
import re
import subprocess

from Plugins.Plugin import PluginDescriptor
from Screens.Screen import Screen
from Screens.MessageBox import MessageBox
from Screens.Console import Console
from Screens.Standby import TryQuitMainloop
from Components.Label import Label
from Components.ActionMap import ActionMap


EXPIRE_FILE = "/tmp/expire_date.txt"
OP_OK_FLAG = "/tmp/powercam_op_ok"
REPO_RAW = "https://raw.githubusercontent.com/azroukarim/PowerCAM/restore-v1.0.1"
INFO_TEXT = "Visit https://powercam.me to renew your PowerCAM Server"


def _read_expire_info(path=EXPIRE_FILE):
    """Read the PowerCAM status file written by the binary at startup.

    Example:
        PowerCAM_Server_Expire_in:04-11-2028-Your_MAC_ID_is:001DEC176994-...
    Returns (expire_date, mac), or empty strings when unavailable.
    """
    try:
        with open(path, "r") as f:
            data = f.read()
    except Exception:
        return "", ""

    expire_date = ""
    match = re.search(
        r"Expire_in\s*:\s*([0-9]{2,4}[-/.][0-9]{1,2}[-/.][0-9]{2,4})", data
    )
    if match:
        expire_date = match.group(1).strip()

    mac = ""
    match = re.search(r"MAC_ID_is\s*:\s*([0-9A-Fa-f:]{6,17})", data)
    if match:
        mac = match.group(1).replace(":", "").upper()

    return expire_date, mac


def _build_remote_script_cmd(script_name, tmp_name):
    return (
        'rm -f "%s"; '
        'URL="%s/%s?t=$(date +%%s)"; '
        'TMP="/tmp/%s"; '
        'rm -f "$TMP"; '
        'if command -v wget >/dev/null 2>&1; then '
        'wget -q -T 30 -O "$TMP" "$URL" || wget --no-check-certificate -q -T 30 -O "$TMP" "$URL"; '
        'elif command -v curl >/dev/null 2>&1; then '
        'curl -fsSL --connect-timeout 30 -o "$TMP" "$URL"; '
        'fi && [ -s "$TMP" ] && POWERCAM_REPO_RAW="%s" sh "$TMP" --no-restart; '
        'RC=$?; rm -f "$TMP"; '
        'if [ "$RC" = "0" ]; then touch "%s"; echo ""; echo "Done. Close this window to restart Enigma2."; fi; '
        'exit $RC'
    ) % (OP_OK_FLAG, REPO_RAW, script_name, tmp_name, REPO_RAW, OP_OK_FLAG)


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

    # Scale the window, fonts and buttons to the box's actual UI resolution
    # so the plugin looks balanced on 576p, 720p, 1080p and 2160p desktops.
    win_w = max(420, int(desktop_w * 0.66))
    win_h = max(280, int(desktop_h * 0.56))
    margin_x = max(16, int(win_w * 0.045))
    margin_y = max(12, int(win_h * 0.055))
    inner_w = max(240, win_w - (2 * margin_x))

    header_h = max(40, int(win_h * 0.14))
    header_font = max(20, int(desktop_h * 0.044))
    sep_h = max(2, int(desktop_h * 0.0025))

    btn_h = max(36, int(win_h * 0.145))
    btn_font = max(15, int(desktop_h * 0.028))
    btn_gap = max(12, int(inner_w * 0.035))
    btn_w = max(90, int((inner_w - (2 * btn_gap)) / 3))
    btn_y = win_h - margin_y - btn_h

    btn_x_green = margin_x
    btn_x_blue = margin_x + btn_w + btn_gap
    btn_x_info = margin_x + (2 * (btn_w + btn_gap))

    sep_top_y = margin_y + header_h + max(4, int(win_h * 0.015))
    sep_bot_y = btn_y - max(10, int(win_h * 0.035))

    body_y = sep_top_y + sep_h + max(8, int(win_h * 0.03))
    body_h = max(80, sep_bot_y - body_y - max(8, int(win_h * 0.03)))
    body_font = max(16, int(desktop_h * 0.036))

    return """
        <screen position="center,center" size="%d,%d" title="" flags="wfNoBorder" backgroundColor="#161b26">
            <widget name="header" position="%d,%d" size="%d,%d" font="Regular;%d" foregroundColor="#ffffff" transparent="1" halign="center" valign="center" zPosition="2"/>
            <eLabel position="%d,%d" size="%d,%d" backgroundColor="#2d3748" zPosition="1"/>
            <widget name="mac" position="%d,%d" size="%d,%d" font="Regular;%d" foregroundColor="#f1f5f9" transparent="1" halign="center" valign="center" zPosition="2"/>
            <eLabel position="%d,%d" size="%d,%d" backgroundColor="#2d3748" zPosition="1"/>
            <widget name="btn_green" position="%d,%d" size="%d,%d" font="Regular;%d" foregroundColor="#ffffff" backgroundColor="#1e8449" halign="center" valign="center" zPosition="2"/>
            <widget name="btn_blue" position="%d,%d" size="%d,%d" font="Regular;%d" foregroundColor="#ffffff" backgroundColor="#1a65c1" halign="center" valign="center" zPosition="2"/>
            <widget name="btn_info" position="%d,%d" size="%d,%d" font="Regular;%d" foregroundColor="#111827" backgroundColor="#eab308" halign="center" valign="center" zPosition="2"/>
        </screen>""" % (
        win_w, win_h,
        margin_x, margin_y, inner_w, header_h, header_font,
        margin_x, sep_top_y, inner_w, sep_h,
        margin_x, body_y, inner_w, body_h, body_font,
        margin_x, sep_bot_y, inner_w, sep_h,
        btn_x_green, btn_y, btn_w, btn_h, btn_font,
        btn_x_blue, btn_y, btn_w, btn_h, btn_font,
        btn_x_info, btn_y, btn_w, btn_h, btn_font,
    )


class ActivEScreenMain(Screen):
    def __init__(self, session):
        self.skin = _build_skin()
        Screen.__init__(self, session)

        self["header"] = Label("PowerCAM")
        self["mac"] = Label()
        self["btn_green"] = Label("Reinstall")
        self["btn_blue"] = Label("Uninstall")
        self["btn_info"] = Label("INFO")

        self._refresh_info()

        self["actions"] = ActionMap(["PowerCAMAction"], {
            "green": self.green,
            "blue": self.blue,
            "yellow": self.info,
            "info": self.info,
            "red": self.cancel,
            "ok": self.cancel,
            "cancel": self.cancel,
        }, -1)

    def _refresh_info(self):
        expire_date, file_mac = _read_expire_info()
        mac_address = file_mac or self.get_mac_address()
        expiry_value = expire_date if expire_date else "Unknown"
        self["mac"].setText(
            "Your STB ID: %s\n\nSubscription Expires: %s\n\nDeveloped by karimSATPRO"
            % (mac_address, expiry_value)
        )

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
            mac_address = mac_address.replace(":", "").upper()
        return mac_address or "Unknown"

    def green(self):
        self.session.openWithCallback(
            self._confirm_reinstall,
            MessageBox,
            "Do you want to reinstall PowerCAM?",
            MessageBox.TYPE_YESNO,
        )

    def _confirm_reinstall(self, answer):
        if answer:
            cmd = _build_remote_script_cmd("install.sh", "powercam_install.sh")
            self.session.openWithCallback(
                self._after_operation,
                Console,
                title="Reinstalling PowerCAM...",
                cmdlist=[cmd],
            )

    def blue(self):
        self.session.openWithCallback(
            self._confirm_uninstall,
            MessageBox,
            "Do you want to uninstall PowerCAM?",
            MessageBox.TYPE_YESNO,
        )

    def _confirm_uninstall(self, answer):
        if answer:
            cmd = _build_remote_script_cmd("uninstall.sh", "powercam_uninstall.sh")
            self.session.openWithCallback(
                self._after_operation,
                Console,
                title="Uninstalling PowerCAM...",
                cmdlist=[cmd],
            )

    def _after_operation(self, *args):
        if os.path.exists(OP_OK_FLAG):
            try:
                os.remove(OP_OK_FLAG)
            except Exception:
                pass
            self.session.open(TryQuitMainloop, 3)

    def info(self):
        self.session.open(
            MessageBox,
            INFO_TEXT,
            MessageBox.TYPE_INFO,
        )

    def cancel(self):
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
